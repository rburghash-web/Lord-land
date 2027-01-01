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

class _GameScreenState extends State<GameScreen> with TickerProviderStateMixin {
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

  // Fortify route animation: troops travel the owned path territory
  // by territory, for the human and AI alike, so a long move (say
  // Riyadh to Tabuk through owned land) is visibly legal.
  late final AnimationController _fortifyController;
  List<String>? _fortifyPath;

  final _mapKey = GlobalKey<_MapViewState>();

  @override
  void initState() {
    super.initState();
    _statsRecorded = widget.statsRecorded;
    _attackController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1000),
    );
    _fortifyController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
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
    _fortifyController.dispose();
    super.dispose();
  }

  // Attack pacing: about a second per attack — readable, but the
  // v3 slowdown made AI turns drag, so pauses between AI actions are
  // short and the in-game speed button can cut them further.
  Duration get _aiDelay => switch (_aiSpeed) {
    0 => const Duration(milliseconds: 650),
    2 => const Duration(milliseconds: 140),
    _ => const Duration(milliseconds: 300),
  };

  Duration get _aiAnimDuration => switch (_aiSpeed) {
    0 => const Duration(milliseconds: 1400),
    2 => const Duration(milliseconds: 600),
    _ => const Duration(milliseconds: 950),
  };

  Duration get _cameraDuration => switch (_aiSpeed) {
    0 => const Duration(milliseconds: 650),
    2 => const Duration(milliseconds: 300),
    _ => const Duration(milliseconds: 450),
  };

  Duration get _resultPause => switch (_aiSpeed) {
    0 => const Duration(milliseconds: 400),
    2 => const Duration(milliseconds: 150),
    _ => const Duration(milliseconds: 250),
  };

  String get _aiSpeedLabel => switch (_aiSpeed) {
    0 => 'بطيئة',
    2 => 'سريعة',
    _ => 'عادية',
  };

  void _cycleAiSpeed() {
    setState(() => _aiSpeed = (_aiSpeed + 1) % 3);
    GameStorage.saveSettings(vibration: _vibration, aiSpeed: _aiSpeed);
  }

  MapPoint _centroidOf(int playerId) {
    final owned = engine.territoriesOf(playerId);
    if (owned.isEmpty) return const MapPoint(mapWidth / 2, mapHeight / 2);
    var x = 0.0, y = 0.0;
    for (final id in owned) {
      final seed = engine.defOf(id).seed;
      x += seed.x;
      y += seed.y;
    }
    return MapPoint(x / owned.length, y / owned.length);
  }

  /// Smoothly moves the camera to frame [points] (attack theatre or a
  /// player's territory cluster when their turn starts).
  Future<void> _focusCamera(
    List<MapPoint> points, {
    double? zoom,
    Duration? duration,
  }) async {
    final mapState = _mapKey.currentState;
    if (mapState == null) return;
    await mapState.focusOn(
      points,
      zoom: zoom,
      duration: duration ?? _cameraDuration,
    );
  }

  Future<void> _save() =>
      GameStorage.saveGame(engine, statsRecorded: _statsRecorded);

  void _refresh() {
    if (mounted) setState(() {});
    _save();
  }

  /// Moves the camera to the attack theatre, then plays the slow
  /// attack arrow animation from [fromId] to [toId] with a pause on
  /// the result so the player can follow what happened.
  Future<void> _playAttackAnimation({
    required String fromId,
    required String toId,
    required bool captured,
    required String label,
    Duration? duration,
  }) async {
    if (!mounted) return;
    setState(() => _animLabel = label);
    await _focusCamera([engine.defOf(fromId).seed, engine.defOf(toId).seed]);
    if (!mounted) return;
    setState(() {
      _animFromId = fromId;
      _animToId = toId;
      _animCaptured = captured;
    });
    _attackController.duration = duration ?? const Duration(milliseconds: 1000);
    await _attackController.forward(from: 0);
    await Future<void>.delayed(_resultPause);
    if (!mounted) return;
    setState(() {
      _animFromId = null;
      _animToId = null;
      _animLabel = null;
    });
  }

  /// Camera follows the whole owned route while soldier dots travel
  /// it, so long fortifications read as movement through connected
  /// territory rather than teleporting.
  Future<void> _playFortifyAnimation(FortifyResult result) async {
    if (!mounted || result.path.length < 2) return;
    setState(
      () => _animLabel =
          'نقل ${result.count} جنود: '
          '${engine.defOf(result.fromId).nameAr} ← '
          '${engine.defOf(result.toId).nameAr} عبر مناطقه المترابطة',
    );
    await _focusCamera([for (final id in result.path) engine.defOf(id).seed]);
    if (!mounted) return;
    setState(() => _fortifyPath = result.path);
    final perLeg = 260 + 90 * result.path.length;
    _fortifyController.duration = Duration(
      milliseconds: perLeg.clamp(700, 1800),
    );
    await _fortifyController.forward(from: 0);
    await Future<void>.delayed(_resultPause);
    if (!mounted) return;
    setState(() {
      _fortifyPath = null;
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
      // Camera travels to this player's lands as their turn begins,
      // then follows each of their attacks (inside the animation).
      await _focusCamera([_centroidOf(engine.currentPlayer.id)], zoom: 1.45);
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
              '${engine.defOf(result.fromId).nameAr} ← '
              '${engine.defOf(result.toId).nameAr} '
              '(${result.attackingTroops} ضد ${result.defendingTroops})',
          duration: _aiAnimDuration,
        );
        if (!mounted) break;
        await Future<void>.delayed(_aiDelay ~/ 2);
      }
      if (!mounted) break;
      if (engine.phase != GamePhase.finished) {
        final fortifyMove = engine.aiFortify();
        _refresh();
        if (fortifyMove != null) {
          await _playFortifyAnimation(fortifyMove);
        }
        if (!mounted) break;
        engine.endTurn();
      }
      _selectedId = null;
      _refresh();
    }
    _aiRunning = false;
    if (engine.phase == GamePhase.finished) {
      await _onGameFinished();
    } else if (mounted && engine.currentPlayer.isHuman) {
      // Bring the camera back to the human's lands for their turn.
      await _focusCamera([_centroidOf(0)], zoom: 1.3);
    }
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
          title: Text(won ? 'فزت!' : 'انتهت اللعبة'),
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
          // Explain why: fortification needs a connected path of own
          // territories, even inside the same island.
          final fromName = engine.defOf(_selectedId!).nameAr;
          final toName = engine.defOf(territoryId).nameAr;
          final sourceTroops = engine.territories[_selectedId!]!.troops;
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                sourceTroops < 2
                    ? 'لا يوجد جنود فائضون في $fromName للنقل.'
                    : 'لا يوجد ترابط بين $fromName و$toName: التحصين يحتاج '
                          'مسارًا متصلًا عبر مناطقك، حتى داخل الجزيرة نفسها.',
              ),
              duration: const Duration(seconds: 3),
            ),
          );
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
                      ? '$send ضد $defenders: ستحتل الإقليم ويبقى فيه '
                            '${send - defenders} جنود.'
                      : '$send ضد $defenders: سيُصدّ الهجوم وتخسر '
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
                child: const Text('هاجم'),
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
          '${engine.defOf(fromId).nameAr} ← ${engine.defOf(toId).nameAr} '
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
        title: Text('احتللت ${engine.defOf(territoryId).nameAr}!'),
        content: const Text(
          'اختر مكافأة الاحتلال (تُمنح كل مرة تحتل فيها هذا الإقليم):',
        ),
        actions: [
          OutlinedButton(
            onPressed: () => Navigator.of(context).pop(BonusChoice.cards),
            child: Text('$cards بطاقة تعزيز'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(BonusChoice.troops),
            child: Text('+$bonus جنود هنا'),
          ),
        ],
      ),
    );
    engine.chooseCaptureBonus(choice ?? BonusChoice.troops);
    _refresh();
  }

  Future<void> _showFortifyDialog(String fromId, String toId) async {
    final max = engine.territories[fromId]!.troops - 1;
    final path = engine.fortifyPath(fromId, toId, 0) ?? [fromId, toId];
    final routeNames = path.map((id) => engine.defOf(id).nameAr).join(' ← ');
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
              Text(
                'المسار عبر مناطقك المترابطة:\n$routeNames',
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 10),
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
    if (confirmed == true && mounted) {
      final move = FortifyResult(
        fromId: fromId,
        toId: toId,
        count: count,
        path: path,
      );
      await _playFortifyAnimation(move);
      if (!mounted) return;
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
        'عندك ${engine.reinforcementsRemaining} جنود تعزيز — اختر منطقة لك وضعهم فيها'
            '${engine.players[0].cards > 0 ? ' • بطاقاتك: ${engine.players[0].cards}' : ''}',
      GamePhase.attack =>
        'اختر منطقة لك فيها جنديان فأكثر، ثم منطقة عدو مرتبطة بها',
      GamePhase.fortify =>
        _selectedId == null
            ? 'التحصين: اختر منطقة لك فيها جنود فائضون'
            : 'اختر أي منطقة مضيئة لك مهما بعدت — النقل يمر عبر '
                  'مناطقك المترابطة، مو شرط اتصال مباشر',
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
      GamePhase.fortify => engine.fortifyDestinations(selected),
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
            _TopHud(engine: engine),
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
            if (!engine.currentPlayer.isHuman &&
                engine.phase != GamePhase.finished)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: OutlinedButton.icon(
                  onPressed: _cycleAiSpeed,
                  icon: const Icon(Icons.speed, size: 18),
                  label: Text('سرعة الخصوم: $_aiSpeedLabel — اضغط للتغيير'),
                ),
              ),
            Expanded(
              child: AnimatedBuilder(
                animation: Listenable.merge([
                  _attackController,
                  _fortifyController,
                ]),
                builder: (context, _) => _MapView(
                  key: _mapKey,
                  engine: engine,
                  selectedId: _selectedId,
                  highlighted: _highlightedTargets,
                  animFromId: _animFromId,
                  animToId: _animToId,
                  animProgress: _attackController.value,
                  animCaptured: _animCaptured,
                  fortifyPath: _fortifyPath,
                  fortifyProgress: _fortifyController.value,
                  onTapTerritory: _onTerritoryTap,
                ),
              ),
            ),
            _BottomPlayerStrip(engine: engine),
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
      (GamePhase.attack, '٢ الهجوم'),
      (GamePhase.fortify, '٣ التحصين'),
    ];
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            for (final (value, label) in phases) ...[
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 5,
                ),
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
      ),
    );
  }
}

/// Top HUD: the human player's totals at a glance — troops,
/// territories, cards, and how many players are still in the game.
class _TopHud extends StatelessWidget {
  const _TopHud({required this.engine});
  final GameEngine engine;

  @override
  Widget build(BuildContext context) {
    final human = engine.players[0];
    final items = <(IconData, String, String)>[
      (Icons.shield, 'جنودي', '${engine.totalTroopsOf(0)}'),
      (Icons.map, 'مناطقي', '${engine.territoriesOf(0).length}'),
      (Icons.style, 'بطاقاتي', '${human.cards}'),
      (
        Icons.groups,
        'المتبقون',
        '${engine.alivePlayerCount}/${engine.players.length}',
      ),
    ];
    return Container(
      margin: const EdgeInsets.fromLTRB(10, 8, 10, 2),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF1B3355), kNavyLight],
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
        ),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: kGold.withValues(alpha: 0.55)),
      ),
      child: Row(
        children: [
          Container(
            width: 16,
            height: 16,
            decoration: BoxDecoration(
              color: playerColors[human.colorIndex],
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white70, width: 1.4),
            ),
          ),
          const SizedBox(width: 6),
          for (final (icon, label, value) in items)
            Expanded(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(icon, size: 17, color: kGold),
                    const SizedBox(width: 4),
                    Text(
                      '$label: $value',
                      style: const TextStyle(
                        color: kSand,
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Bottom player strip: every player still in the game (and those who
/// are out, faded), with their colour, card count, troops and
/// territories. The current player's chip is highlighted.
class _BottomPlayerStrip extends StatelessWidget {
  const _BottomPlayerStrip({required this.engine});
  final GameEngine engine;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 56,
      color: kNavy,
      child: Row(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.groups, size: 18, color: kGold),
                const SizedBox(width: 4),
                Text(
                  '${engine.alivePlayerCount}',
                  style: const TextStyle(
                    color: kSand,
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 7),
              itemCount: engine.players.length,
              separatorBuilder: (_, __) => const SizedBox(width: 6),
              itemBuilder: (context, index) {
                final player = engine.players[index];
                final territoryCount = engine.territoriesOf(player.id).length;
                final alive = territoryCount > 0;
                final isCurrent =
                    index == engine.currentPlayerIndex &&
                    engine.phase != GamePhase.finished;
                final color = playerColors[player.colorIndex];
                return Opacity(
                  opacity: alive ? 1 : 0.38,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: kNavyLight,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: isCurrent ? kGold : color.withValues(alpha: 0.7),
                        width: isCurrent ? 2.6 : 1.6,
                      ),
                      boxShadow: isCurrent
                          ? const [
                              BoxShadow(
                                color: Color(0x66C9A227),
                                blurRadius: 8,
                              ),
                            ]
                          : null,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 14,
                          height: 14,
                          decoration: BoxDecoration(
                            color: color,
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: Colors.white70,
                              width: 1.2,
                            ),
                          ),
                        ),
                        const SizedBox(width: 5),
                        if (isCurrent)
                          const Icon(Icons.play_arrow, size: 15, color: kGold),
                        Text(
                          player.name,
                          style: TextStyle(
                            color: kSand,
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                            decoration: alive
                                ? null
                                : TextDecoration.lineThrough,
                          ),
                        ),
                        const SizedBox(width: 7),
                        const Icon(Icons.style, size: 14, color: kGold),
                        Text(
                          '${player.cards}',
                          style: const TextStyle(
                            color: kSand,
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(width: 6),
                        const Icon(Icons.shield, size: 14, color: kGold),
                        Text(
                          '${engine.totalTroopsOf(player.id)}',
                          style: const TextStyle(
                            color: kSand,
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(width: 6),
                        const Icon(Icons.map, size: 14, color: kGold),
                        Text(
                          '$territoryCount',
                          style: const TextStyle(
                            color: kSand,
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ],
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
                'اصرف بطاقاتي (${engine.players[0].cards} بطاقة = '
                '+${engine.players[0].cards * GameEngine.troopsPerCard} جنود)',
              ),
            ),
          ],
          if (humanTurn && engine.phase == GamePhase.reinforce) ...[
            const SizedBox(height: 8),
            if (engine.reinforcementsRemaining == 0)
              FilledButton(
                onPressed: onFinishReinforcing,
                child: const Text('ابدأ الهجوم'),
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

/// Interactive landmass map with pinch zoom, pan and an animated
/// camera that follows attacks and AI turns.
class _MapView extends StatefulWidget {
  const _MapView({
    super.key,
    required this.engine,
    required this.selectedId,
    required this.highlighted,
    required this.animFromId,
    required this.animToId,
    required this.animProgress,
    required this.animCaptured,
    required this.fortifyPath,
    required this.fortifyProgress,
    required this.onTapTerritory,
  });

  final GameEngine engine;
  final String? selectedId;
  final Set<String> highlighted;
  final String? animFromId;
  final String? animToId;
  final double animProgress;
  final bool animCaptured;
  final List<String>? fortifyPath;
  final double fortifyProgress;
  final void Function(String territoryId) onTapTerritory;

  @override
  State<_MapView> createState() => _MapViewState();
}

class _MapViewState extends State<_MapView>
    with SingleTickerProviderStateMixin {
  double _zoom = 1;
  Offset _pan = Offset.zero;
  double _startZoom = 1;
  Offset _startPan = Offset.zero;
  Offset _startFocal = Offset.zero;

  // Last layout metrics, needed to compute camera targets.
  Size _viewport = Size.zero;
  double _baseScale = 1;

  late final AnimationController _cameraController;
  double _camFromZoom = 1;
  double _camToZoom = 1;
  Offset _camFromPan = Offset.zero;
  Offset _camToPan = Offset.zero;

  static const double _mapWidth = mapWidth;
  static const double _mapHeight = mapHeight;

  @override
  void initState() {
    super.initState();
    _cameraController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 750),
    )..addListener(_onCameraTick);
  }

  @override
  void dispose() {
    _cameraController.dispose();
    super.dispose();
  }

  void _onCameraTick() {
    final t = Curves.easeInOut.transform(_cameraController.value);
    setState(() {
      _zoom = _camFromZoom + (_camToZoom - _camFromZoom) * t;
      _pan = Offset.lerp(_camFromPan, _camToPan, t)!;
    });
  }

  Offset _clampPan(Offset pan, double zoom) {
    final scale = _baseScale * zoom;
    final maxX = math.max(0.0, (_mapWidth * scale - _viewport.width) / 2) + 36;
    final maxY =
        math.max(0.0, (_mapHeight * scale - _viewport.height) / 2) + 36;
    return Offset(pan.dx.clamp(-maxX, maxX), pan.dy.clamp(-maxY, maxY));
  }

  /// Smoothly pans/zooms so [points] are framed in the viewport.
  /// Used to follow each attack and each AI player's turn.
  Future<void> focusOn(
    List<MapPoint> points, {
    double? zoom,
    Duration duration = const Duration(milliseconds: 750),
  }) async {
    if (!mounted || points.isEmpty || _viewport == Size.zero) return;
    var minX = points.first.x, maxX = points.first.x;
    var minY = points.first.y, maxY = points.first.y;
    for (final point in points) {
      minX = math.min(minX, point.x);
      maxX = math.max(maxX, point.x);
      minY = math.min(minY, point.y);
      maxY = math.max(maxY, point.y);
    }
    final mid = MapPoint((minX + maxX) / 2, (minY + maxY) / 2);
    var targetZoom = zoom ?? 1.6;
    if (zoom == null) {
      // Fit both ends of the attack with comfortable padding.
      const pad = 54.0;
      final fitX = _viewport.width / ((maxX - minX + pad) * _baseScale);
      final fitY = _viewport.height / ((maxY - minY + pad) * _baseScale);
      targetZoom = math.min(fitX, fitY).clamp(0.85, 3.2);
    }
    targetZoom = targetZoom.clamp(0.8, 4.5);
    final scale = _baseScale * targetZoom;
    final targetPan = _clampPan(
      Offset((_mapWidth / 2 - mid.x) * scale, (_mapHeight / 2 - mid.y) * scale),
      targetZoom,
    );
    _camFromZoom = _zoom;
    _camToZoom = targetZoom;
    _camFromPan = _pan;
    _camToPan = targetPan;
    _cameraController.duration = duration;
    await _cameraController.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        _viewport = Size(constraints.maxWidth, constraints.maxHeight);
        final baseScale = math.min(
          constraints.maxWidth / _mapWidth,
          constraints.maxHeight / _mapHeight,
        );
        _baseScale = baseScale;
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
                // Manual control always wins over the camera animation.
                _cameraController.stop();
                _startZoom = _zoom;
                _startPan = _pan;
                _startFocal = details.localFocalPoint;
              },
              onScaleUpdate: (details) {
                setState(() {
                  _zoom = (_startZoom * details.scale).clamp(0.8, 4.5);
                  _pan = _clampPan(
                    _startPan + (details.localFocalPoint - _startFocal),
                    _zoom,
                  );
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
                  fortifyPath: widget.fortifyPath,
                  fortifyProgress: widget.fortifyProgress,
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
                        setState(() => _zoom = (_zoom * 1.3).clamp(0.8, 4.5)),
                  ),
                  IconButton.filledTonal(
                    icon: const Icon(Icons.remove),
                    onPressed: () => setState(() {
                      _zoom = (_zoom / 1.3).clamp(0.8, 4.5);
                      _pan = _clampPan(_pan, _zoom);
                    }),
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
    required this.fortifyPath,
    required this.fortifyProgress,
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
  final List<String>? fortifyPath;
  final double fortifyProgress;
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
    const borderColor = Color(0xFF263238);

    // Pale sea backdrop, like the reference map.
    final sea = Paint()
      ..shader = const LinearGradient(
        colors: [Color(0xFFCDEEF7), Color(0xFFA8DCEC), Color(0xFF8FCBDF)],
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
      ).createShader(Offset.zero & size);
    canvas.drawRect(Offset.zero & size, sea);
    _paintWaves(canvas, size);

    // Dashed sea crossings between landmasses (drawn under the land so
    // the dashes appear only over water).
    final drawn = <String>{};
    for (final (a, b) in seaRoutes) {
      if (!geometry.crossesSea(a, b)) continue;
      final key = ([a, b]..sort()).join('|');
      if (!drawn.add(key)) continue;
      _drawDashedCurve(
        canvas,
        _toScreen(geometry.labelAnchors[a]!),
        _toScreen(geometry.labelAnchors[b]!),
        Paint()
          ..color = const Color(0xFF14586E).withValues(alpha: 0.65)
          ..strokeWidth = math.max(1.4, 0.5 * scale)
          ..strokeCap = StrokeCap.round,
      );
    }

    // Landmasses: one connected blob per group in its fixed land
    // colour, divided internally into territories by dark borders.
    for (final group in islandGroups) {
      final outline = geometry.groupOutlines[group.id]!;
      final outlinePath = _pathOf(outline);
      // Soft shadow and a wide sandy coastal rim, so each island's
      // fractured coastline reads clearly against the sea.
      canvas.drawPath(
        _pathOf(outline, shift: Offset(0, 1.1 * scale)),
        Paint()..color = const Color(0xFF14586E).withValues(alpha: 0.32),
      );
      canvas.drawPath(
        outlinePath,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = math.max(5, 2.1 * scale)
          ..color = const Color(0xFFF6E3B4).withValues(alpha: 0.9),
      );
      // Sandy island base: the gaps between shrunk territory polygons
      // show this, separating neighbours clearly on the bigger map.
      canvas.drawPath(outlinePath, Paint()..color = const Color(0xFFF3DFAE));
      final landColor = Color(group.landColorValue);
      for (final def in territoryDefs.where((d) => d.groupId == group.id)) {
        final path = _pathOf(geometry.polygons[def.id]!);
        canvas.drawPath(path, Paint()..color = landColor);
        // The human's territories get a wash of their own colour so
        // they stand out on the fixed-colour land.
        final owner = engine.players[engine.territories[def.id]!.ownerId];
        if (owner.isHuman) {
          canvas.drawPath(
            path,
            Paint()
              ..color = playerColors[owner.colorIndex].withValues(alpha: 0.30),
          );
        }
        canvas.drawPath(
          path,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = math.max(1.3, 0.7 * scale)
            ..color = borderColor.withValues(alpha: 0.92),
        );
        if (owner.isHuman) {
          canvas.drawPath(
            path,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = math.max(1.8, 0.8 * scale)
              ..color = playerColors[owner.colorIndex].withValues(alpha: 0.95),
          );
        }
      }
      // Each island gets its own subtle surface pattern, clipped to
      // its coast, so islands differ at a glance beyond colour/shape.
      _paintIslandPattern(canvas, group, outlinePath);
      // Dark coastline around the whole landmass.
      canvas.drawPath(
        outlinePath,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = math.max(2.4, 1.15 * scale)
          ..color = borderColor,
      );

      // Landmass name in the sea just above the coast.
      final namePainter = TextPainter(
        text: TextSpan(
          text: group.nameAr,
          style: TextStyle(
            color: const Color(0xFF14586E).withValues(alpha: 0.62),
            fontSize: math.max(10, 2.7 * scale),
            fontWeight: FontWeight.w900,
          ),
        ),
        textDirection: TextDirection.rtl,
      )..layout();
      final labelCenter = _toScreen(
        MapPoint(group.centerX, group.centerY - group.radiusY - 2.5),
      );
      namePainter.paint(
        canvas,
        labelCenter - Offset(namePainter.width / 2, namePainter.height / 2),
      );
    }

    // Port markers where each sea route leaves its coast, so the two
    // external entrances of every island are easy to spot.
    for (final (a, b) in seaRoutes) {
      _paintGateMarker(canvas, geometry, a, b);
      _paintGateMarker(canvas, geometry, b, a);
    }

    // Valid targets glow.
    for (final id in highlighted) {
      final path = _pathOf(geometry.polygons[id]!);
      canvas.drawPath(
        path,
        Paint()..color = Colors.white.withValues(alpha: 0.22),
      );
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3.2
          ..color = Colors.white,
      );
    }

    // Selected territory.
    if (selectedId != null) {
      canvas.drawPath(
        _pathOf(geometry.polygons[selectedId!]!),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3.8
          ..color = kGold,
      );
    }

    // Territory names and owner-coloured troop circles.
    for (final def in territoryDefs) {
      final center = _toScreen(geometry.labelAnchors[def.id]!);
      final state = engine.territories[def.id]!;
      final owner = engine.players[state.ownerId];
      final ownerColor = playerColors[owner.colorIndex];

      final namePainter = TextPainter(
        text: TextSpan(
          text: def.nameAr,
          style: TextStyle(
            color: borderColor.withValues(alpha: 0.88),
            fontSize: math.max(7.5, 1.8 * scale),
            fontWeight: FontWeight.w800,
            shadows: const [Shadow(color: Color(0x99FFFFFF), blurRadius: 2)],
          ),
        ),
        textDirection: TextDirection.rtl,
      )..layout();
      namePainter.paint(
        canvas,
        center - Offset(namePainter.width / 2, namePainter.height + 7),
      );

      final radius = math.max(8.5, 2.35 * scale);
      canvas.drawCircle(
        center + const Offset(0, 1.5),
        radius,
        Paint()..color = Colors.black.withValues(alpha: 0.30),
      );
      canvas.drawCircle(center, radius, Paint()..color = ownerColor);
      canvas.drawCircle(
        center,
        radius,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.7
          ..color = borderColor,
      );
      final troopPainter = TextPainter(
        text: TextSpan(
          text: '${state.troops}',
          style: TextStyle(
            color: ownerColor.computeLuminance() > 0.55
                ? Colors.black87
                : Colors.white,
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

    // In the fortify phase, faint gold lines from the selected source
    // to every reachable destination prove distant owned territories
    // are valid targets, not only directly connected ones.
    if (engine.phase == GamePhase.fortify &&
        selectedId != null &&
        fortifyPath == null) {
      final from = _toScreen(geometry.labelAnchors[selectedId!]!);
      for (final id in highlighted) {
        canvas.drawLine(
          from,
          _toScreen(geometry.labelAnchors[id]!),
          Paint()
            ..color = kGold.withValues(alpha: 0.38)
            ..strokeWidth = 1.8
            ..strokeCap = StrokeCap.round,
        );
      }
    }
    if (fortifyPath != null && fortifyPath!.length >= 2) {
      _paintFortifyRoute(canvas, geometry);
    }

    // Attack animation on top of everything.
    if (animFromId != null && animToId != null) {
      _paintAttack(canvas, geometry);
    }
  }

  /// Subtle original surface pattern per island (dots, bands, hatch,
  /// arcs, diamonds, grid, waves, triangles), clipped to the coast.
  void _paintIslandPattern(Canvas canvas, IslandGroup group, Path outline) {
    final bounds = outline.getBounds();
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.1
      ..color = Colors.white.withValues(alpha: 0.20);
    canvas.save();
    canvas.clipPath(outline);
    const step = 17.0;
    switch (group.id) {
      case 'tabuk': // dots
        for (var x = bounds.left; x < bounds.right; x += step) {
          for (var y = bounds.top; y < bounds.bottom; y += step) {
            canvas.drawCircle(Offset(x, y), 1.7, Paint()..color = paint.color);
          }
        }
      case 'north': // horizontal bands
        for (var y = bounds.top; y < bounds.bottom; y += step) {
          canvas.drawLine(
            Offset(bounds.left, y),
            Offset(bounds.right, y),
            paint,
          );
        }
      case 'hail_qassim': // diagonal hatch
        for (var x = bounds.left - bounds.height; x < bounds.right; x += step) {
          canvas.drawLine(
            Offset(x, bounds.bottom),
            Offset(x + bounds.height, bounds.top),
            paint,
          );
        }
      case 'madinah': // arcs
        for (var x = bounds.left; x < bounds.right; x += step * 1.4) {
          for (var y = bounds.top; y < bounds.bottom; y += step) {
            canvas.drawArc(
              Rect.fromCircle(center: Offset(x, y), radius: 7),
              0,
              math.pi,
              false,
              paint,
            );
          }
        }
      case 'makkah': // diamonds
        for (var x = bounds.left; x < bounds.right; x += step * 1.3) {
          for (var y = bounds.top; y < bounds.bottom; y += step * 1.3) {
            final diamond = Path()
              ..moveTo(x, y - 6)
              ..lineTo(x + 6, y)
              ..lineTo(x, y + 6)
              ..lineTo(x - 6, y)
              ..close();
            canvas.drawPath(diamond, paint);
          }
        }
      case 'riyadh': // grid
        for (var x = bounds.left; x < bounds.right; x += step) {
          canvas.drawLine(
            Offset(x, bounds.top),
            Offset(x, bounds.bottom),
            paint,
          );
        }
        for (var y = bounds.top; y < bounds.bottom; y += step) {
          canvas.drawLine(
            Offset(bounds.left, y),
            Offset(bounds.right, y),
            paint,
          );
        }
      case 'eastern': // vertical waves
        for (var x = bounds.left; x < bounds.right; x += step) {
          final wave = Path()..moveTo(x, bounds.top);
          for (var y = bounds.top; y < bounds.bottom; y += 12) {
            wave.quadraticBezierTo(x + 5, y + 6, x, y + 12);
          }
          canvas.drawPath(wave, paint);
        }
      default: // south: triangles
        for (var x = bounds.left; x < bounds.right; x += step * 1.3) {
          for (var y = bounds.top; y < bounds.bottom; y += step * 1.3) {
            final triangle = Path()
              ..moveTo(x, y - 6)
              ..lineTo(x + 6, y + 5)
              ..lineTo(x - 6, y + 5)
              ..close();
            canvas.drawPath(triangle, paint);
          }
        }
    }
    canvas.restore();
  }

  /// Gold port marker on the coast of [fromId] where the dashed route
  /// to [toId] leaves the island: one of its only two entrances.
  void _paintGateMarker(
    Canvas canvas,
    TerritoryGeometry geometry,
    String fromId,
    String toId,
  ) {
    final from = _toScreen(geometry.labelAnchors[fromId]!);
    final to = _toScreen(geometry.labelAnchors[toId]!);
    final polygon = geometry.rawPolygons[fromId]!;
    // Walk from the territory centre toward the other island and mark
    // the last point still inside this territory: the gate on its coast.
    var gate = from;
    for (var i = 1; i <= 40; i++) {
      final t = i / 40;
      final point = Offset.lerp(from, to, t)!;
      final mapPoint = MapPoint(
        (point.dx - origin.dx) / scale,
        (point.dy - origin.dy) / scale,
      );
      if (_pointInPolygon(mapPoint, polygon)) {
        gate = point;
      } else {
        break;
      }
    }
    // Gold-ringed port marker: one of the island's only two entrances.
    canvas.drawCircle(gate, 6.4, Paint()..color = const Color(0xFFF2C14E));
    canvas.drawCircle(
      gate,
      6.4,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2
        ..color = const Color(0xFF14586E),
    );
    canvas.drawCircle(gate, 3.4, Paint()..color = Colors.white);
    canvas.drawCircle(gate, 1.7, Paint()..color = const Color(0xFF14586E));
  }

  bool _pointInPolygon(MapPoint point, List<MapPoint> polygon) {
    var inside = false;
    for (var i = 0, j = polygon.length - 1; i < polygon.length; j = i++) {
      final xi = polygon[i].x, yi = polygon[i].y;
      final xj = polygon[j].x, yj = polygon[j].y;
      final intersects =
          (yi > point.y) != (yj > point.y) &&
          point.x < (xj - xi) * (point.y - yi) / (yj - yi) + xi;
      if (intersects) inside = !inside;
    }
    return inside;
  }

  /// Gold route through every owned territory on the fortify path,
  /// with soldier dots travelling it leg by leg.
  void _paintFortifyRoute(Canvas canvas, TerritoryGeometry geometry) {
    final points = [
      for (final id in fortifyPath!) _toScreen(geometry.labelAnchors[id]!),
    ];
    final progress = fortifyProgress.clamp(0.0, 1.0);
    // Full route, faint, so the whole owned chain is visible.
    final full = Path()..moveTo(points.first.dx, points.first.dy);
    for (final point in points.skip(1)) {
      full.lineTo(point.dx, point.dy);
    }
    canvas.drawPath(
      full,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..color = kGold.withValues(alpha: 0.35),
    );
    // Travelled portion, bright.
    final legs = points.length - 1;
    final travelled = progress * legs;
    final bright = Path()..moveTo(points.first.dx, points.first.dy);
    for (var i = 0; i < legs; i++) {
      final legProgress = (travelled - i).clamp(0.0, 1.0);
      if (legProgress <= 0) break;
      final end = Offset.lerp(points[i], points[i + 1], legProgress)!;
      bright.lineTo(end.dx, end.dy);
    }
    canvas.drawPath(
      bright,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4.5
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..color = kGold,
    );
    // Waypoint rings on intermediate owned territories.
    for (final point in points) {
      canvas.drawCircle(
        point,
        6,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.4
          ..color = kGold,
      );
    }
    // Soldier dots along the route.
    Offset pointAt(double t) {
      final scaled = (t.clamp(0.0, 1.0) * legs);
      final leg = math.min(scaled.floor(), legs - 1);
      return Offset.lerp(points[leg], points[leg + 1], scaled - leg)!;
    }

    for (var i = 0; i < 3; i++) {
      final t = progress - i * 0.05;
      if (t <= 0) continue;
      final point = pointAt(t);
      canvas.drawCircle(point, 6 - i.toDouble(), Paint()..color = Colors.white);
      canvas.drawCircle(
        point,
        6 - i.toDouble(),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.8
          ..color = kGold,
      );
    }
  }

  void _paintWaves(Canvas canvas, Size size) {
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.1
      ..color = const Color(0xFF14586E).withValues(alpha: 0.10);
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
          'هدفك: السيطرة على مناطق السعودية الـ54 كلها. كل منطقة '
          'في العالم تبدأ بجندي واحد فقط، لك وللخصوم. الخريطة '
          'جزر كبرى مثل جزيرة تبوك وجزيرة الرياض، وكل جزيرة كتلة أرض '
          'وحدة بلون ثابت مقسمة من داخلها لمناطق بحدود داكنة، ولون '
          'مالك كل منطقة يبين في دائرة عدد الجنود فيها. لكل جزيرة '
          'مدخلان خارجيان فقط، عليهما علامة ميناء ذهبية وخط متقطع، '
          'وما أحد يقدر يهجم على جزيرة أو يعبر لها إلا من مدخليها '
          '(مدخلا جزيرة الرياض مثلًا: الرياض من يبرين، والأفلاج من '
          'شرورة). فإذا أخذت جزيرة كاملة، ركّز دفاعك على '
          'مدخليها.\n\n'
          'كل دور ثلاث مراحل:\n'
          '١) التعزيز: تحصل على جنود بعدد مناطقك (٣ على الأقل) وتوزعهم عليها.\n'
          '٢) الهجوم: اختر منطقة لك ثم منطقة عدو مرتبطة بها، وهاجم '
          'بنصف جنودك أو كاملهم (يبقى جندي واحد على الأقل عندك). '
          'الأعلى عددًا يفوز مباشرة بدون نرد: إذا جنودك أكثر تحتل '
          'المنطقة ويبقى فيها الفرق، وإذا أقل أو مساوين يُصدّ الهجوم '
          'وتخسر المهاجمين وينقص المدافعون بقدرهم (التعادل يبقي '
          'للمدافع جنديًا واحدًا). الكاميرا تنتقل مع كل هجوم ومع '
          'دور كل لاعب.\n'
          '٣) التحصين: انقل قوات من أي منطقة لك إلى أي منطقة لك '
          'مهما بعدت (من الرياض إلى تبوك مثلًا) إذا كان بينهما مسار '
          'متصل عبر مناطقك برًا أو ببوابات بحرية — مو شرط اتصال '
          'مباشر، والقاعدة نفسها لك وللخصوم، ويظهر لك المسار '
          'وحركة الجنود عليه. إذا ما فيه مسار مملوك ما يصير النقل. '
          'والعبور بين الجزر لا يكون إلا من مدخلي كل جزيرة.\n\n'
          'الشريط العلوي يبين جنودك ومناطقك وبطاقاتك وعدد اللاعبين '
          'المتبقين، والشريط السفلي يبين كل لاعب وبطاقاته وجنوده '
          'ومناطقه.\n\n'
          'مكافأة الاحتلال:\n'
          'كل منطقة لها مكافأة حسب أهميتها، مثل الرياض +10 والدرعية +3. '
          'عند احتلال المنطقة تختار: جنودًا يضافون فيها فورًا، أو بطاقات تعزيز '
          '(عددها = المكافأة ÷ 3 مقربًا لأعلى). كل بطاقة تصرفها في مرحلة '
          'التعزيز تعطيك +3 جنود تضعهم في أي منطقة لك. '
          'المكافأة تُمنح كل مرة تحتل فيها المنطقة، حتى لو فقدتها ورجعت أخذتها.\n\n'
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
