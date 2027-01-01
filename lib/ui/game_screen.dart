import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../game/engine.dart';
import '../game/territories.dart';
import 'common.dart';

class GameScreen extends StatefulWidget {
  const GameScreen({
    super.key,
    required this.engine,
    this.statsRecorded = false,
  });

  final GameEngine engine;
  final bool statsRecorded;

  @override
  State<GameScreen> createState() => _GameScreenState();
}

class _GameScreenState extends State<GameScreen>
    with SingleTickerProviderStateMixin {
  GameEngine get engine => widget.engine;

  String? _selectedId;
  bool _aiRunning = false;
  bool _statsRecorded = false;
  bool _vibration = true;
  int _aiSpeed = 1;

  // Attack animation state: a curved arrow flies from the attacking
  // island to the target with soldier dots, then a pulse on arrival.
  late final AnimationController _attackController;
  String? _animFromId;
  String? _animToId;
  bool _animCaptured = false;
  String? _animLabel;

  @override
  void initState() {
    super.initState();
    _statsRecorded = widget.statsRecorded;
    _attackController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 950),
    );
    GameStorage.loadSettings().then((settings) {
      if (!mounted) return;
      setState(() {
        _vibration = settings.vibration;
        _aiSpeed = settings.aiSpeed;
      });
      _maybeRunAi();
    });
    _save();
    // If the app was closed right after a capture, resume the pending
    // bonus dialog so the game can never get stuck.
    if (engine.hasPendingCapture && engine.currentPlayer.isHuman) {
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        if (!mounted) return;
        final toId = engine.pendingBonusTerritoryId;
        if (toId != null) await _showBonusDialog(toId);
        _refresh();
        if (engine.phase == GamePhase.finished) await _onGameFinished();
      });
    }
  }

  @override
  void dispose() {
    _attackController.dispose();
    super.dispose();
  }

  Duration get _aiDelay => switch (_aiSpeed) {
    0 => const Duration(milliseconds: 900),
    2 => const Duration(milliseconds: 220),
    _ => const Duration(milliseconds: 450),
  };

  Duration get _aiAnimDuration => switch (_aiSpeed) {
    0 => const Duration(milliseconds: 1100),
    2 => const Duration(milliseconds: 450),
    _ => const Duration(milliseconds: 750),
  };

  Future<void> _save() =>
      GameStorage.saveGame(engine, statsRecorded: _statsRecorded);

  void _refresh() {
    if (mounted) setState(() {});
    _save();
  }

  /// Plays the attack arrow animation from [fromId] to [toId].
  Future<void> _playAttackAnimation({
    required String fromId,
    required String toId,
    required bool captured,
    required String label,
    Duration? duration,
  }) async {
    if (!mounted) return;
    setState(() {
      _animFromId = fromId;
      _animToId = toId;
      _animCaptured = captured;
      _animLabel = label;
    });
    _attackController.duration = duration ?? const Duration(milliseconds: 950);
    await _attackController.forward(from: 0);
    await Future<void>.delayed(const Duration(milliseconds: 260));
    if (!mounted) return;
    setState(() {
      _animFromId = null;
      _animToId = null;
      _animLabel = null;
    });
  }

  // --- AI loop ---------------------------------------------------------------

  Future<void> _maybeRunAi() async {
    if (_aiRunning) return;
    if (engine.phase == GamePhase.finished) {
      await _onGameFinished();
      return;
    }
    if (engine.currentPlayer.isHuman) return;
    _aiRunning = true;
    while (mounted &&
        !engine.currentPlayer.isHuman &&
        engine.phase != GamePhase.finished) {
      await Future<void>.delayed(_aiDelay);
      if (!mounted) break;
      engine.aiReinforce();
      _refresh();
      await Future<void>.delayed(_aiDelay);
      var attacks = 0;
      while (mounted) {
        final result = engine.aiAttackOnce(attacks);
        if (result == null) break;
        attacks++;
        _refresh();
        await _playAttackAnimation(
          fromId: result.fromId,
          toId: result.toId,
          captured: result.captured,
          label:
              '${engine.defOf(result.fromId).nameAr} ⚔️ '
              '${engine.defOf(result.toId).nameAr} '
              '(${result.attackingTroops} ضد ${result.defendingTroops})',
          duration: _aiAnimDuration,
        );
        if (!mounted) break;
        await Future<void>.delayed(_aiDelay ~/ 2);
      }
      if (!mounted) break;
      if (engine.phase != GamePhase.finished) {
        engine.aiFortifyAndEnd();
      }
      _selectedId = null;
      _refresh();
    }
    _aiRunning = false;
    if (engine.phase == GamePhase.finished) await _onGameFinished();
  }

  Future<void> _onGameFinished() async {
    if (!_statsRecorded) {
      _statsRecorded = true;
      // Persist the flag first so a crash cannot double-count the result.
      await _save();
      await GameStorage.recordFinishedGame(
        won: engine.winnerId == 0,
        captures: engine.humanCaptures,
      );
      await _save();
    }
    if (!mounted) return;
    final won = engine.winnerId == 0;
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (context) => PopScope(
        canPop: false,
        child: AlertDialog(
          title: Text(won ? '🏆 فزت!' : 'انتهت اللعبة'),
          content: Text(
            won
                ? 'سيطرت على جزر السعودية كلها في ${engine.turnNumber} جولة، '
                      'واحتللت ${engine.humanCaptures} إقليمًا.'
                : engine.humanEliminated
                ? 'خسرت كل أقاليمك بعد ${engine.turnNumber} جولة. '
                      'احتللت ${engine.humanCaptures} إقليمًا في هذه اللعبة.'
                : 'فاز ${engine.players[engine.winnerId ?? 0].name}.',
          ),
          actions: [
            FilledButton(
              onPressed: () {
                Navigator.of(context).pop();
                Navigator.of(context).pop();
              },
              child: const Text('العودة للقائمة'),
            ),
          ],
        ),
      ),
    );
  }

  // --- Human interaction -----------------------------------------------------

  void _onTerritoryTap(String territoryId) {
    if (!engine.isHumanTurn || engine.hasPendingCapture) return;
    if (_animFromId != null) return;
    if (_vibration) HapticFeedback.selectionClick();
    final state = engine.territories[territoryId]!;
    final isOwn = state.ownerId == 0;

    switch (engine.phase) {
      case GamePhase.reinforce:
        if (isOwn) setState(() => _selectedId = territoryId);
      case GamePhase.attack:
        if (isOwn) {
          setState(
            () => _selectedId = state.troops >= 2 ? territoryId : _selectedId,
          );
        } else if (_selectedId != null &&
            engine.canAttack(_selectedId!, territoryId)) {
          _showAttackDialog(_selectedId!, territoryId);
        } else {
          setState(() => _selectedId = territoryId);
        }
      case GamePhase.fortify:
        if (!isOwn) return;
        if (_selectedId == null ||
            engine.territories[_selectedId!]!.ownerId != 0 ||
            _selectedId == territoryId) {
          setState(() => _selectedId = territoryId);
        } else if (engine.canFortify(_selectedId!, territoryId)) {
          _showFortifyDialog(_selectedId!, territoryId);
        } else {
          setState(() => _selectedId = territoryId);
        }
      case GamePhase.finished:
        break;
    }
  }

  Future<void> _showAttackDialog(String fromId, String toId) async {
    final half = engine.halfAttackCount(fromId);
    final full = engine.fullAttackCount(fromId);
    final defenders = engine.territories[toId]!.troops;
    var send = full;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) {
          final willCapture = send > defenders;
          return AlertDialog(
            title: Text(
              'هجوم: ${engine.defOf(fromId).nameAr} ← '
              '${engine.defOf(toId).nameAr}',
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'جنودك في ${engine.defOf(fromId).nameAr}: '
                  '${engine.territories[fromId]!.troops} • '
                  'المدافعون: $defenders',
                ),
                Text(
                  'مكافأة احتلال ${engine.defOf(toId).nameAr}: '
                  '+${engine.defOf(toId).captureBonus}',
                  style: const TextStyle(color: kGold),
                ),
                const SizedBox(height: 16),
                const Text('بكم جندي تهاجم؟ الأعلى عددًا يفوز مباشرة.'),
                const SizedBox(height: 8),
                SegmentedButton<int>(
                  segments: [
                    ButtonSegment(value: half, label: Text('النصف ($half)')),
                    ButtonSegment(value: full, label: Text('الكامل ($full)')),
                  ],
                  selected: {send == half && half != full ? half : full},
                  onSelectionChanged: (s) =>
                      setDialogState(() => send = s.first),
                ),
                if (full > 2) ...[
                  Slider(
                    value: send.toDouble(),
                    min: 1,
                    max: full.toDouble(),
                    divisions: full - 1,
                    label: '$send',
                    onChanged: (v) => setDialogState(() => send = v.round()),
                  ),
                ],
                Text(
                  willCapture
                      ? '✅ $send ضد $defenders: ستحتل الإقليم ويبقى فيه '
                            '${send - defenders} جنود.'
                      : '🛡️ $send ضد $defenders: سيُصدّ الهجوم وتخسر '
                            'المهاجمين.',
                  style: TextStyle(
                    color: willCapture
                        ? Colors.greenAccent
                        : Colors.orangeAccent,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(false),
                child: const Text('إلغاء'),
              ),
              FilledButton(
                onPressed: () => Navigator.of(context).pop(true),
                child: const Text('هاجم ⚔️'),
              ),
            ],
          );
        },
      ),
    );
    if (confirmed != true || !mounted) return;

    // Animate the attack arrow first, then apply the deterministic result.
    final willCapture = send > defenders;
    if (_vibration) HapticFeedback.mediumImpact();
    await _playAttackAnimation(
      fromId: fromId,
      toId: toId,
      captured: willCapture,
      label:
          '${engine.defOf(fromId).nameAr} ⚔️ ${engine.defOf(toId).nameAr} '
          '($send ضد $defenders)',
    );
    if (!mounted) return;

    final result = engine.attack(fromId, toId, send);
    if (result == null) return;
    _refresh();
    if (result.captured) {
      await _showBonusDialog(toId);
      _selectedId = toId;
    }
    _refresh();
    if (engine.phase == GamePhase.finished) await _onGameFinished();
  }

  Future<void> _showBonusDialog(String territoryId) async {
    final bonus = engine.defOf(territoryId).captureBonus;
    final cards = GameEngine.cardsForBonus(bonus);
    final choice = await showDialog<BonusChoice>(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        title: Text('🎉 احتللت ${engine.defOf(territoryId).nameAr}!'),
        content: const Text(
          'اختر مكافأة الاحتلال (تُمنح كل مرة تحتل فيها هذا الإقليم):',
        ),
        actions: [
          OutlinedButton(
            onPressed: () => Navigator.of(context).pop(BonusChoice.cards),
            child: Text('🎴 $cards بطاقة تعزيز'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(BonusChoice.troops),
            child: Text('🪖 +$bonus جنود هنا'),
          ),
        ],
      ),
    );
    engine.chooseCaptureBonus(choice ?? BonusChoice.troops);
    _refresh();
  }

  Future<void> _showFortifyDialog(String fromId, String toId) async {
    final max = engine.territories[fromId]!.troops - 1;
    var count = max;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(
            'نقل: ${engine.defOf(fromId).nameAr} ← '
            '${engine.defOf(toId).nameAr}',
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('انقل $count جنديًا'),
              Slider(
                value: count.toDouble(),
                min: 1,
                max: max.toDouble(),
                divisions: math.max(1, max - 1),
                label: '$count',
                onChanged: (v) => setDialogState(() => count = v.round()),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('انقل'),
            ),
          ],
        ),
      ),
    );
    if (confirmed == true) {
      engine.fortify(fromId, toId, count);
      _selectedId = toId;
      _refresh();
    }
  }

  // --- Build -----------------------------------------------------------------

  String get _phaseInstruction {
    if (engine.phase == GamePhase.finished) return 'انتهت اللعبة';
    if (!engine.currentPlayer.isHuman) {
      return 'دور ${engine.currentPlayer.name} (ذكاء اصطناعي)…';
    }
    return switch (engine.phase) {
      GamePhase.reinforce =>
        'عندك ${engine.reinforcementsRemaining} جنود تعزيز — اختر جزيرة لك وضعهم فيها'
            '${engine.players[0].cards > 0 ? ' • بطاقاتك: ${engine.players[0].cards} 🎴' : ''}',
      GamePhase.attack =>
        'اختر جزيرة لك فيها جنديان فأكثر، ثم جزيرة عدو مرتبطة بها',
      GamePhase.fortify => 'انقل قوات بين جزرك المتصلة، أو أنهِ دورك',
      GamePhase.finished => 'انتهت اللعبة',
    };
  }

  Set<String> get _highlightedTargets {
    final selected = _selectedId;
    if (selected == null || !engine.isHumanTurn) return const {};
    return switch (engine.phase) {
      GamePhase.attack =>
        TerritoryGeometry.instance.adjacency[selected]!
            .where((id) => engine.canAttack(selected, id))
            .toSet(),
      GamePhase.fortify =>
        territoryDefs
            .map((d) => d.id)
            .where((id) => engine.canFortify(selected, id))
            .toSet(),
      _ => const {},
    };
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('Lord-land • الجولة ${engine.turnNumber}'),
        actions: [
          IconButton(
            icon: const Icon(Icons.help_outline),
            tooltip: 'طريقة اللعب',
            onPressed: () => showHowToPlay(context),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            _PlayerStrip(engine: engine),
            _PhaseChips(phase: engine.phase),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              child: Text(
                _animLabel ?? _phaseInstruction,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: _animLabel != null ? kGold : kSand,
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            Expanded(
              child: AnimatedBuilder(
                animation: _attackController,
                builder: (context, _) => _MapView(
                  engine: engine,
                  selectedId: _selectedId,
                  highlighted: _highlightedTargets,
                  animFromId: _animFromId,
                  animToId: _animToId,
                  animProgress: _attackController.value,
                  animCaptured: _animCaptured,
                  onTapTerritory: _onTerritoryTap,
                ),
              ),
            ),
            _BottomPanel(
              engine: engine,
              selectedId: _selectedId,
              onPlace: (count) {
                if (_selectedId != null &&
                    engine.placeReinforcement(_selectedId!, count)) {
                  _refresh();
                }
              },
              onSpendCards: () {
                if (engine.spendCards(engine.players[0].cards)) _refresh();
              },
              onFinishReinforcing: () {
                engine.finishReinforcing();
                _refresh();
              },
              onFinishAttacking: () {
                engine.finishAttacking();
                _selectedId = null;
                _refresh();
              },
              onEndTurn: () {
                engine.endTurn();
                _selectedId = null;
                _refresh();
                _maybeRunAi();
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _PhaseChips extends StatelessWidget {
  const _PhaseChips({required this.phase});
  final GamePhase phase;

  @override
  Widget build(BuildContext context) {
    const phases = [
      (GamePhase.reinforce, '١ التعزيز'),
      (GamePhase.attack, '٢ الهجوم ⚔️'),
      (GamePhase.fortify, '٣ التحصين'),
    ];
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          for (final (value, label) in phases) ...[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
              decoration: BoxDecoration(
                color: phase == value ? kGold : kNavyLight,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: phase == value ? kGold : Colors.white24,
                ),
              ),
              child: Text(
                label,
                style: TextStyle(
                  color: phase == value ? const Color(0xFF1A1405) : kSand,
                  fontWeight: FontWeight.bold,
                  fontSize: 13,
                ),
              ),
            ),
            const SizedBox(width: 6),
          ],
        ],
      ),
    );
  }
}

class _PlayerStrip extends StatelessWidget {
  const _PlayerStrip({required this.engine});
  final GameEngine engine;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 46,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        itemCount: engine.players.length,
        separatorBuilder: (_, __) => const SizedBox(width: 6),
        itemBuilder: (context, index) {
          final player = engine.players[index];
          final count = engine.territoriesOf(player.id).length;
          final isCurrent =
              index == engine.currentPlayerIndex &&
              engine.phase != GamePhase.finished;
          return Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: playerColors[player.colorIndex].withValues(
                alpha: count == 0 ? 0.25 : 0.92,
              ),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: isCurrent ? kGold : Colors.transparent,
                width: 2.5,
              ),
              boxShadow: isCurrent
                  ? const [BoxShadow(color: Color(0x66C9A227), blurRadius: 8)]
                  : null,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '${player.name} • $count',
                  style: TextStyle(
                    color: player.colorIndex == 2 || player.colorIndex == 7
                        ? Colors.black87
                        : Colors.white,
                    fontWeight: FontWeight.bold,
                    decoration: count == 0 ? TextDecoration.lineThrough : null,
                  ),
                ),
                if (player.isHuman && player.cards > 0)
                  Text(
                    ' 🎴${player.cards}',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _BottomPanel extends StatelessWidget {
  const _BottomPanel({
    required this.engine,
    required this.selectedId,
    required this.onPlace,
    required this.onSpendCards,
    required this.onFinishReinforcing,
    required this.onFinishAttacking,
    required this.onEndTurn,
  });

  final GameEngine engine;
  final String? selectedId;
  final void Function(int count) onPlace;
  final VoidCallback onSpendCards;
  final VoidCallback onFinishReinforcing;
  final VoidCallback onFinishAttacking;
  final VoidCallback onEndTurn;

  @override
  Widget build(BuildContext context) {
    final selected = selectedId;
    final humanTurn = engine.isHumanTurn;
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [Color(0xFF1B3355), kNavyLight],
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
        ),
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (selected != null) ...[
            Text(
              '${engine.defOf(selected).nameAr} • '
              'المالك: ${engine.players[engine.territories[selected]!.ownerId].name} • '
              'الجنود: ${engine.territories[selected]!.troops} • '
              'مكافأة الاحتلال: +${engine.defOf(selected).captureBonus}',
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: kSand,
                fontSize: 14,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 6),
          ],
          if (engine.log.isNotEmpty)
            Text(
              engine.log.first,
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: Colors.white60, fontSize: 13),
            ),
          const SizedBox(height: 8),
          if (humanTurn && engine.phase == GamePhase.reinforce)
            Row(
              children: [
                Expanded(
                  child: FilledButton(
                    onPressed:
                        selected != null &&
                            engine.territories[selected]!.ownerId == 0
                        ? () => onPlace(1)
                        : null,
                    child: const Text('ضع جنديًا'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: FilledButton(
                    onPressed:
                        selected != null &&
                            engine.territories[selected]!.ownerId == 0
                        ? () => onPlace(engine.reinforcementsRemaining)
                        : null,
                    child: Text('ضع الكل (${engine.reinforcementsRemaining})'),
                  ),
                ),
              ],
            ),
          if (humanTurn &&
              engine.phase == GamePhase.reinforce &&
              engine.players[0].cards > 0) ...[
            const SizedBox(height: 8),
            OutlinedButton(
              onPressed: onSpendCards,
              child: Text(
                'اصرف بطاقاتي (${engine.players[0].cards} 🎴 = '
                '+${engine.players[0].cards * GameEngine.troopsPerCard} جنود)',
              ),
            ),
          ],
          if (humanTurn && engine.phase == GamePhase.reinforce) ...[
            const SizedBox(height: 8),
            if (engine.reinforcementsRemaining == 0)
              FilledButton(
                onPressed: onFinishReinforcing,
                child: const Text('ابدأ الهجوم ⚔️'),
              )
            else
              TextButton(
                onPressed: onFinishReinforcing,
                child: const Text('تخطي التعزيز والهجوم مباشرة'),
              ),
          ],
          if (humanTurn && engine.phase == GamePhase.attack)
            FilledButton(
              onPressed: engine.hasPendingCapture ? null : onFinishAttacking,
              child: const Text('إنهاء الهجوم ← التحصين'),
            ),
          if (humanTurn && engine.phase == GamePhase.fortify)
            FilledButton(
              onPressed: onEndTurn,
              child: const Text('إنهاء الدور'),
            ),
          if (!humanTurn && engine.phase != GamePhase.finished)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 10),
              child: Center(child: CircularProgressIndicator(color: kGold)),
            ),
        ],
      ),
    );
  }
}

/// Interactive island map with pinch zoom and pan.
class _MapView extends StatefulWidget {
  const _MapView({
    required this.engine,
    required this.selectedId,
    required this.highlighted,
    required this.animFromId,
    required this.animToId,
    required this.animProgress,
    required this.animCaptured,
    required this.onTapTerritory,
  });

  final GameEngine engine;
  final String? selectedId;
  final Set<String> highlighted;
  final String? animFromId;
  final String? animToId;
  final double animProgress;
  final bool animCaptured;
  final void Function(String territoryId) onTapTerritory;

  @override
  State<_MapView> createState() => _MapViewState();
}

class _MapViewState extends State<_MapView> {
  double _zoom = 1;
  Offset _pan = Offset.zero;
  double _startZoom = 1;
  Offset _startPan = Offset.zero;
  Offset _startFocal = Offset.zero;

  static const double _mapWidth = 124;
  static const double _mapHeight = 116;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final baseScale = math.min(
          constraints.maxWidth / _mapWidth,
          constraints.maxHeight / _mapHeight,
        );
        final scale = baseScale * _zoom;
        final origin = Offset(
          (constraints.maxWidth - _mapWidth * scale) / 2 + _pan.dx,
          (constraints.maxHeight - _mapHeight * scale) / 2 + _pan.dy,
        );

        MapPoint toMap(Offset local) => MapPoint(
          (local.dx - origin.dx) / scale,
          (local.dy - origin.dy) / scale,
        );

        return Stack(
          children: [
            GestureDetector(
              onTapUp: (details) {
                final id = TerritoryGeometry.instance.territoryAt(
                  toMap(details.localPosition),
                );
                if (id != null) widget.onTapTerritory(id);
              },
              onScaleStart: (details) {
                _startZoom = _zoom;
                _startPan = _pan;
                _startFocal = details.localFocalPoint;
              },
              onScaleUpdate: (details) {
                setState(() {
                  _zoom = (_startZoom * details.scale).clamp(1.0, 3.5);
                  _pan = _startPan + (details.localFocalPoint - _startFocal);
                });
              },
              child: CustomPaint(
                size: Size(constraints.maxWidth, constraints.maxHeight),
                painter: _MapPainter(
                  engine: widget.engine,
                  selectedId: widget.selectedId,
                  highlighted: widget.highlighted,
                  animFromId: widget.animFromId,
                  animToId: widget.animToId,
                  animProgress: widget.animProgress,
                  animCaptured: widget.animCaptured,
                  scale: scale,
                  origin: origin,
                ),
              ),
            ),
            PositionedDirectional(
              end: 8,
              top: 8,
              child: Column(
                children: [
                  IconButton.filledTonal(
                    icon: const Icon(Icons.add),
                    onPressed: () =>
                        setState(() => _zoom = (_zoom * 1.3).clamp(1, 3.5)),
                  ),
                  IconButton.filledTonal(
                    icon: const Icon(Icons.remove),
                    onPressed: () =>
                        setState(() => _zoom = (_zoom / 1.3).clamp(1, 3.5)),
                  ),
                  IconButton.filledTonal(
                    icon: const Icon(Icons.center_focus_strong),
                    onPressed: () => setState(() {
                      _zoom = 1;
                      _pan = Offset.zero;
                    }),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

class _MapPainter extends CustomPainter {
  _MapPainter({
    required this.engine,
    required this.selectedId,
    required this.highlighted,
    required this.animFromId,
    required this.animToId,
    required this.animProgress,
    required this.animCaptured,
    required this.scale,
    required this.origin,
  });

  final GameEngine engine;
  final String? selectedId;
  final Set<String> highlighted;
  final String? animFromId;
  final String? animToId;
  final double animProgress;
  final bool animCaptured;
  final double scale;
  final Offset origin;

  Offset _toScreen(MapPoint p) =>
      Offset(origin.dx + p.x * scale, origin.dy + p.y * scale);

  Path _pathOf(List<MapPoint> polygon, {Offset shift = Offset.zero}) {
    final path = Path();
    for (var i = 0; i < polygon.length; i++) {
      final point = _toScreen(polygon[i]) + shift;
      if (i == 0) {
        path.moveTo(point.dx, point.dy);
      } else {
        path.lineTo(point.dx, point.dy);
      }
    }
    return path..close();
  }

  @override
  void paint(Canvas canvas, Size size) {
    final geometry = TerritoryGeometry.instance;

    // Ocean backdrop with a deep-to-shallow gradient.
    final ocean = Paint()
      ..shader = const LinearGradient(
        colors: [Color(0xFF0B2E4F), Color(0xFF0E4A6E), Color(0xFF0A2A44)],
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
      ).createShader(Offset.zero & size);
    canvas.drawRect(Offset.zero & size, ocean);
    _paintWaves(canvas, size);

    // Faint archipelago names behind the islands.
    for (final group in islandGroups) {
      final members = territoryDefs.where((d) => d.groupId == group.id);
      var cx = 0.0, cy = 0.0;
      for (final def in members) {
        cx += def.x;
        cy += def.y;
      }
      final center = _toScreen(
        MapPoint(cx / members.length, cy / members.length),
      );
      final painter = TextPainter(
        text: TextSpan(
          text: group.nameAr,
          style: TextStyle(
            color: Colors.white.withValues(alpha: 0.13),
            fontSize: math.max(11, 3.4 * scale),
            fontWeight: FontWeight.w900,
          ),
        ),
        textDirection: TextDirection.rtl,
      )..layout();
      painter.paint(
        canvas,
        center - Offset(painter.width / 2, painter.height / 2),
      );
    }

    // Connections: land bridges faint, sea routes dashed cyan.
    for (final (a, b) in landEdges) {
      canvas.drawLine(
        _toScreen(geometry.labelAnchors[a]!),
        _toScreen(geometry.labelAnchors[b]!),
        Paint()
          ..color = Colors.white.withValues(alpha: 0.16)
          ..strokeWidth = math.max(1, 0.35 * scale),
      );
    }
    for (final (a, b) in seaRoutes) {
      _drawDashedCurve(
        canvas,
        _toScreen(geometry.labelAnchors[a]!),
        _toScreen(geometry.labelAnchors[b]!),
        Paint()
          ..color = const Color(0xFF6FE3FF).withValues(alpha: 0.55)
          ..strokeWidth = math.max(1.2, 0.45 * scale)
          ..strokeCap = StrokeCap.round,
      );
    }

    // Islands: shadow, sandy rim, player-coloured land, soft highlight.
    for (final def in territoryDefs) {
      final owner = engine.players[engine.territories[def.id]!.ownerId];
      final polygon = geometry.polygons[def.id]!;
      final path = _pathOf(polygon);
      canvas.drawPath(
        _pathOf(polygon, shift: Offset(0, 0.7 * scale)),
        Paint()..color = Colors.black.withValues(alpha: 0.35),
      );
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = math.max(2.5, 1.1 * scale)
          ..color = const Color(0xFFE8D29A),
      );
      canvas.drawPath(
        path,
        Paint()..color = playerColors[owner.colorIndex].withValues(alpha: 0.92),
      );
      final center = _toScreen(def.seed);
      canvas.drawCircle(
        center + Offset(-def.radius * scale * 0.25, -def.radius * scale * 0.3),
        def.radius * scale * 0.55,
        Paint()..color = Colors.white.withValues(alpha: 0.14),
      );
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.1
          ..color = const Color(0xFF0E1B2E).withValues(alpha: 0.55),
      );
    }

    // Valid targets glow.
    for (final id in highlighted) {
      canvas.drawPath(
        _pathOf(geometry.polygons[id]!),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3.2
          ..color = Colors.white,
      );
    }

    // Selected island.
    if (selectedId != null) {
      canvas.drawPath(
        _pathOf(geometry.polygons[selectedId!]!),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3.6
          ..color = kGold,
      );
    }

    // Names and troop badges.
    for (final def in territoryDefs) {
      final center = _toScreen(geometry.labelAnchors[def.id]!);
      final troops = engine.territories[def.id]!.troops;

      final namePainter = TextPainter(
        text: TextSpan(
          text: def.nameAr,
          style: TextStyle(
            color: Colors.black.withValues(alpha: 0.78),
            fontSize: math.max(7.5, 1.85 * scale),
            fontWeight: FontWeight.w800,
          ),
        ),
        textDirection: TextDirection.rtl,
      )..layout();
      namePainter.paint(
        canvas,
        center - Offset(namePainter.width / 2, namePainter.height + 6),
      );

      final radius = math.max(7.5, 1.7 * scale);
      canvas.drawCircle(
        center + const Offset(0, 1.5),
        radius,
        Paint()..color = Colors.black.withValues(alpha: 0.35),
      );
      canvas.drawCircle(center, radius, Paint()..color = kNavy);
      canvas.drawCircle(
        center,
        radius,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.4
          ..color = kSand,
      );
      final troopPainter = TextPainter(
        text: TextSpan(
          text: '$troops',
          style: TextStyle(
            color: kSand,
            fontSize: radius * 1.02,
            fontWeight: FontWeight.bold,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      troopPainter.paint(
        canvas,
        center - Offset(troopPainter.width / 2, troopPainter.height / 2),
      );
    }

    // Attack animation on top of everything.
    if (animFromId != null && animToId != null) {
      _paintAttack(canvas, geometry);
    }
  }

  void _paintWaves(Canvas canvas, Size size) {
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.1
      ..color = Colors.white.withValues(alpha: 0.07);
    final random = math.Random(42);
    for (var i = 0; i < 90; i++) {
      final x = random.nextDouble() * size.width;
      final y = random.nextDouble() * size.height;
      final w = 8 + random.nextDouble() * 14;
      final path = Path()
        ..moveTo(x, y)
        ..quadraticBezierTo(x + w / 2, y - 3, x + w, y);
      canvas.drawPath(path, paint);
    }
  }

  /// Dashed arc for sea routes, bowed upward so long routes (like
  /// Jeddah to Riyadh) stay visible over the islands between them.
  void _drawDashedCurve(Canvas canvas, Offset a, Offset b, Paint paint) {
    final mid = Offset((a.dx + b.dx) / 2, (a.dy + b.dy) / 2);
    final lift = math.min(56.0, (b - a).distance * 0.22);
    final control = Offset(mid.dx, mid.dy - lift);
    Offset pointAt(double t) {
      final p1 = Offset.lerp(a, control, t)!;
      final p2 = Offset.lerp(control, b, t)!;
      return Offset.lerp(p1, p2, t)!;
    }

    const segments = 60;
    for (var i = 0; i < segments; i++) {
      if (i % 2 == 1) continue; // dash, gap, dash, gap...
      canvas.drawLine(
        pointAt(i / segments),
        pointAt((i + 1) / segments),
        paint,
      );
    }
  }

  /// Curved attack arrow with marching soldier dots and an impact pulse.
  void _paintAttack(Canvas canvas, TerritoryGeometry geometry) {
    final from = _toScreen(geometry.labelAnchors[animFromId!]!);
    final to = _toScreen(geometry.labelAnchors[animToId!]!);
    final mid = Offset((from.dx + to.dx) / 2, (from.dy + to.dy) / 2);
    final distance = (to - from).distance;
    final lift = math.min(70.0, distance * 0.28);
    final control = Offset(mid.dx, mid.dy - lift);

    Offset pointAt(double t) {
      final a = Offset.lerp(from, control, t)!;
      final b = Offset.lerp(control, to, t)!;
      return Offset.lerp(a, b, t)!;
    }

    final color = animCaptured ? kGold : Colors.deepOrangeAccent;
    final progress = animProgress.clamp(0.0, 1.0);

    // Trail of the arrow up to the current progress.
    final trail = Path()..moveTo(from.dx, from.dy);
    const steps = 40;
    for (var i = 1; i <= steps; i++) {
      final t = progress * i / steps;
      final p = pointAt(t);
      trail.lineTo(p.dx, p.dy);
    }
    canvas.drawPath(
      trail,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4.5
        ..strokeCap = StrokeCap.round
        ..color = color.withValues(alpha: 0.9),
    );
    canvas.drawPath(
      trail,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.8
        ..strokeCap = StrokeCap.round
        ..color = Colors.white,
    );

    // Arrowhead at the tip.
    if (progress > 0.03) {
      final tip = pointAt(progress);
      final before = pointAt(math.max(0, progress - 0.04));
      final angle = math.atan2(tip.dy - before.dy, tip.dx - before.dx);
      final head = Path()
        ..moveTo(tip.dx, tip.dy)
        ..lineTo(
          tip.dx - 14 * math.cos(angle - 0.45),
          tip.dy - 14 * math.sin(angle - 0.45),
        )
        ..lineTo(
          tip.dx - 14 * math.cos(angle + 0.45),
          tip.dy - 14 * math.sin(angle + 0.45),
        )
        ..close();
      canvas.drawPath(head, Paint()..color = color);
    }

    // Soldier dots marching along the curve behind the tip.
    for (var i = 0; i < 3; i++) {
      final t = progress - i * 0.09;
      if (t <= 0) continue;
      final p = pointAt(t);
      canvas.drawCircle(p, 5.5 - i * 0.8, Paint()..color = Colors.white);
      canvas.drawCircle(
        p,
        5.5 - i * 0.8,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6
          ..color = color,
      );
    }

    // Impact pulse on the target island.
    if (progress > 0.72) {
      final pulse = (progress - 0.72) / 0.28;
      canvas.drawCircle(
        to,
        10 + pulse * 30,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3.5 * (1 - pulse) + 0.5
          ..color = color.withValues(alpha: (1 - pulse) * 0.9),
      );
      canvas.drawCircle(
        to,
        8 + pulse * 16,
        Paint()..color = color.withValues(alpha: (1 - pulse) * 0.35),
      );
    }
  }

  @override
  bool shouldRepaint(_MapPainter oldDelegate) => true;
}

/// Shared "how to play" dialog, also used from the home screen.
void showHowToPlay(BuildContext context) {
  showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('طريقة اللعب'),
      content: const SingleChildScrollView(
        child: Text(
          'هدفك: السيطرة على جزر السعودية الـ54 كلها. الخريطة مقسمة '
          'لأرخبيلات مثل جزر تبوك وجزر الرياض، وكل جزيرة كبرى فيها '
          'أقاليمها، والخطوط المتقطعة طرق بحرية تربط الجزر البعيدة '
          '(تقدر توصل من جدة إلى الرياض مثلًا).\n\n'
          'كل دور ثلاث مراحل:\n'
          '١) التعزيز: تحصل على جنود بعدد أقاليمك (٣ على الأقل) وتوزعهم على جزرك.\n'
          '٢) الهجوم: اختر جزيرة لك ثم جزيرة عدو مرتبطة بها، وهاجم '
          'بنصف جنودك أو كاملهم (يبقى جندي واحد على الأقل عندك). '
          'الأعلى عددًا يفوز مباشرة بدون نرد: إذا جنودك أكثر تحتل '
          'الجزيرة ويبقى فيها الفرق، وإذا أقل أو مساوين يُصدّ الهجوم '
          'وتخسر المهاجمين وينقص المدافعون بقدرهم (التعادل يبقي '
          'للمدافع جنديًا واحدًا).\n'
          '٣) التحصين: انقل قوات بين جزرك المتصلة ببعضها.\n\n'
          '🎁 مكافأة الاحتلال:\n'
          'كل إقليم له مكافأة حسب أهميته، مثل الرياض +10 والدرعية +3. '
          'عند احتلال الإقليم تختار: جنودًا يضافون فيه فورًا، أو بطاقات تعزيز '
          '(عددها = المكافأة ÷ 3 مقربًا لأعلى). كل بطاقة تصرفها في مرحلة '
          'التعزيز تعطيك +3 جنود تضعهم في أي إقليم لك. '
          'المكافأة تُمنح كل مرة تحتل فيها الإقليم، حتى لو فقدته ورجعت أخذته.\n\n'
          'كبّر الخريطة بإصبعين أو بأزرار + و−، واسحبها للتحريك.',
        ),
      ),
      actions: [
        FilledButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('فهمت'),
        ),
      ],
    ),
  );
}
