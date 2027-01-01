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

class _GameScreenState extends State<GameScreen> {
  GameEngine get engine => widget.engine;

  String? _selectedId;
  bool _aiRunning = false;
  bool _statsRecorded = false;
  bool _vibration = true;
  int _aiSpeed = 1;

  @override
  void initState() {
    super.initState();
    _statsRecorded = widget.statsRecorded;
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
    // bonus/move dialogs so the game can never get stuck.
    if (engine.hasPendingCapture && engine.currentPlayer.isHuman) {
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        if (!mounted) return;
        final toId = engine.pendingMoveToId;
        final fromId = engine.pendingMoveFromId;
        if (engine.pendingBonusTerritoryId != null && toId != null) {
          await _showBonusDialog(toId);
        }
        if (mounted && fromId != null && toId != null) {
          await _showMoveInDialog(fromId, toId);
        }
        _refresh();
        if (engine.phase == GamePhase.finished) await _onGameFinished();
      });
    }
  }

  Duration get _aiDelay => switch (_aiSpeed) {
    0 => const Duration(milliseconds: 1100),
    2 => const Duration(milliseconds: 280),
    _ => const Duration(milliseconds: 600),
  };

  Future<void> _save() =>
      GameStorage.saveGame(engine, statsRecorded: _statsRecorded);

  void _refresh() {
    if (mounted) setState(() {});
    _save();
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
      while (mounted && engine.aiAttackOnce(attacks)) {
        attacks++;
        _refresh();
        await Future<void>.delayed(_aiDelay);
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
                ? 'سيطرت على السعودية كلها في ${engine.turnNumber} جولة، '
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
    var dice = engine.maxAttackDice(fromId);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(
            'هجوم: ${engine.defOf(fromId).nameAr} ← ${engine.defOf(toId).nameAr}',
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'قواتك: ${engine.territories[fromId]!.troops} • '
                'قوات العدو: ${engine.territories[toId]!.troops}',
              ),
              Text(
                'مكافأة احتلال ${engine.defOf(toId).nameAr}: '
                '+${engine.defOf(toId).captureBonus}',
                style: const TextStyle(color: kGold),
              ),
              const SizedBox(height: 16),
              const Text('كم نرد تهاجم به؟'),
              const SizedBox(height: 8),
              SegmentedButton<int>(
                segments: [
                  for (var i = 1; i <= engine.maxAttackDice(fromId); i++)
                    ButtonSegment(value: i, label: Text('$i')),
                ],
                selected: {dice},
                onSelectionChanged: (s) => setDialogState(() => dice = s.first),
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
        ),
      ),
    );
    if (confirmed != true || !mounted) return;

    final result = engine.attack(fromId, toId, dice);
    if (result == null) return;
    if (_vibration) HapticFeedback.mediumImpact();
    _refresh();

    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(result.captured ? '🎉 احتللت الإقليم!' : 'نتيجة الهجوم'),
        content: Text(
          'نردك: ${result.attackerDice.join('، ')}\n'
          'نرد العدو: ${result.defenderDice.join('، ')}\n'
          'خسائرك: ${result.attackerLosses} • خسائر العدو: ${result.defenderLosses}',
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('حسنًا'),
          ),
        ],
      ),
    );
    if (!mounted) return;

    if (result.captured) {
      await _showBonusDialog(toId);
      if (!mounted) return;
      await _showMoveInDialog(fromId, toId);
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
        title: Text('مكافأة احتلال ${engine.defOf(territoryId).nameAr}'),
        content: Text('اختر مكافأتك (تُمنح كل مرة تحتل فيها هذا الإقليم):'),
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

  Future<void> _showMoveInDialog(String fromId, String toId) async {
    final min = engine.pendingMoveMin;
    final max = engine.pendingMoveMax;
    var count = math.min(max, math.max(min, (max * 2) ~/ 3));
    if (max <= min) {
      engine.moveAfterCapture(min.clamp(1, math.max(1, max)));
      return;
    }
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text('نقل القوات إلى ${engine.defOf(toId).nameAr}'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('انقل $count جنديًا (من $min إلى $max)'),
              Slider(
                value: count.toDouble(),
                min: min.toDouble(),
                max: max.toDouble(),
                divisions: max - min,
                label: '$count',
                onChanged: (v) => setDialogState(() => count = v.round()),
              ),
            ],
          ),
          actions: [
            FilledButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('انقل'),
            ),
          ],
        ),
      ),
    );
    engine.moveAfterCapture(count);
  }

  Future<void> _showFortifyDialog(String fromId, String toId) async {
    final max = engine.territories[fromId]!.troops - 1;
    var count = max;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(
            'نقل: ${engine.defOf(fromId).nameAr} ← ${engine.defOf(toId).nameAr}',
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
        'مرحلة التعزيز: عندك ${engine.reinforcementsRemaining} جنود — اختر إقليمًا لك وضعهم فيه'
            '${engine.players[0].cards > 0 ? ' • بطاقاتك: ${engine.players[0].cards} 🎴' : ''}',
      GamePhase.attack =>
        'مرحلة الهجوم: اختر إقليمًا لك فيه جنديان فأكثر، ثم إقليم عدو مجاور',
      GamePhase.fortify =>
        'مرحلة التحصين: انقل قوات بين أقاليمك المتصلة، أو أنهِ دورك',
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
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              child: Text(
                _phaseInstruction,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: kSand,
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            Expanded(
              child: _MapView(
                engine: engine,
                selectedId: _selectedId,
                highlighted: _highlightedTargets,
                onTapTerritory: _onTerritoryTap,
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
                alpha: count == 0 ? 0.25 : 0.9,
              ),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: isCurrent ? kGold : Colors.transparent,
                width: 2.5,
              ),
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
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
      decoration: const BoxDecoration(
        color: kNavyLight,
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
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
              style: const TextStyle(color: kSand, fontSize: 14),
            ),
            const SizedBox(height: 8),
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

/// Interactive schematic map of Saudi Arabia with pinch zoom and pan.
class _MapView extends StatefulWidget {
  const _MapView({
    required this.engine,
    required this.selectedId,
    required this.highlighted,
    required this.onTapTerritory,
  });

  final GameEngine engine;
  final String? selectedId;
  final Set<String> highlighted;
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

  static const double _mapWidth = 104;
  static const double _mapHeight = 94;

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
    required this.scale,
    required this.origin,
  });

  final GameEngine engine;
  final String? selectedId;
  final Set<String> highlighted;
  final double scale;
  final Offset origin;

  Offset _toScreen(MapPoint p) =>
      Offset(origin.dx + p.x * scale, origin.dy + p.y * scale);

  Path _pathOf(List<MapPoint> polygon) {
    final path = Path();
    for (var i = 0; i < polygon.length; i++) {
      final point = _toScreen(polygon[i]);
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

    // Sea / backdrop.
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = const Color(0xFF0A2438),
    );

    // Territory fills.
    for (final def in territoryDefs) {
      final owner = engine.players[engine.territories[def.id]!.ownerId];
      final path = _pathOf(geometry.polygons[def.id]!);
      canvas.drawPath(
        path,
        Paint()..color = playerColors[owner.colorIndex].withValues(alpha: 0.82),
      );
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.1
          ..color = const Color(0xFF0E1B2E),
      );
    }

    // Country outline.
    canvas.drawPath(
      _pathOf(saudiOutline),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4
        ..color = kGold,
    );

    // Valid targets.
    for (final id in highlighted) {
      canvas.drawPath(
        _pathOf(geometry.polygons[id]!),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..color = Colors.white,
      );
    }

    // Selected territory.
    if (selectedId != null) {
      canvas.drawPath(
        _pathOf(geometry.polygons[selectedId!]!),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3.4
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
            color: Colors.black.withValues(alpha: 0.75),
            fontSize: math.max(8, 2.1 * scale),
            fontWeight: FontWeight.w700,
          ),
        ),
        textDirection: TextDirection.rtl,
      )..layout();
      namePainter.paint(
        canvas,
        center - Offset(namePainter.width / 2, namePainter.height + 7),
      );

      final radius = math.max(8.0, 1.9 * scale);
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
            fontSize: radius * 1.05,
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
          'هدفك: السيطرة على أقاليم السعودية الـ36 كلها.\n\n'
          'كل دور ثلاث مراحل:\n'
          '١) التعزيز: تحصل على جنود بعدد أقاليمك (٣ على الأقل) وتوزعهم على أقاليمك.\n'
          '٢) الهجوم: اهجم من إقليم لك على إقليم عدو مجاور. تهاجم بـ1–3 نرد، والمدافع بـ1–2، والتعادل لصالح المدافع.\n'
          '٣) التحصين: انقل قوات بين أقاليمك المتصلة ببعضها.\n\n'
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
