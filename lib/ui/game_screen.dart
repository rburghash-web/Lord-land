import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui show Image, PictureRecorder, PointMode;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../game/engine.dart';
import '../game/territories.dart';
import 'common.dart';
import 'motion.dart';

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
  // Top status bar, in the reference video's formula: it names the
  // current event («فهد يهاجم العلا من ينبع») and persists until
  // the next event replaces it.
  String? _statusText;
  Color? _statusColor;

  // Fortify route animation: troops travel the owned path territory
  // by territory, for the human and AI alike, so a long move (say
  // Riyadh to Tabuk through owned land) is visibly legal.
  late final AnimationController _fortifyController;
  List<String>? _fortifyPath;
  int _fortifyCount = 0;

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
    // Complete-island bonuses are chosen at the start of the round;
    // if the app was closed mid-choice, resume the dialogs so the
    // game can never get stuck.
    if (engine.hasPendingIslandBonus && engine.currentPlayer.isHuman) {
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        if (!mounted) return;
        await _showIslandBonusDialogs();
        _refresh();
      });
    }
  }

  @override
  void dispose() {
    _attackController.dispose();
    _fortifyController.dispose();
    super.dispose();
  }

  // Event pacing like the reference video: roughly one second per
  // opponent event at normal speed (camera glide + red attack line
  // + short result hold), and the speed button compresses every
  // part of it, camera travel included.
  EventPacing get _pacing => eventPacing(_aiSpeed);

  Duration get _aiDelay => _pacing.betweenEvents;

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
    int? speed,
  }) async {
    final mapState = _mapKey.currentState;
    if (mapState == null) return;
    await mapState.focusOn(points, zoom: zoom, speed: speed ?? _aiSpeed);
  }

  void _setStatus(String text, {int? playerId}) {
    if (!mounted) return;
    setState(() {
      _statusText = text;
      _statusColor = playerId == null
          ? null
          : playerColors[engine.players[playerId].colorIndex];
    });
  }

  Future<void> _save() =>
      GameStorage.saveGame(engine, statsRecorded: _statsRecorded);

  void _refresh() {
    if (mounted) setState(() {});
    _save();
  }

  /// Video-style attack event: the status bar names it, the camera
  /// glides from wherever the last event ended to frame both troop
  /// circles, the thick red line shoots between them, then the
  /// result («احتل كذا» / «فشل هجومه») holds briefly on screen.
  Future<void> _playAttackAnimation({
    required String fromId,
    required String toId,
    required bool captured,
    required int playerId,
    required int attackingTroops,
    required int defendingTroops,
    int? speed,
  }) async {
    if (!mounted) return;
    final player = engine.players[playerId];
    _setStatus(
      attackStatus(
        playerName: player.name,
        isHuman: player.isHuman,
        fromName: engine.defOf(fromId).nameAr,
        toName: engine.defOf(toId).nameAr,
        attackingTroops: attackingTroops,
        defendingTroops: defendingTroops,
      ),
      playerId: playerId,
    );
    await _focusCamera([
      engine.defOf(fromId).seed,
      engine.defOf(toId).seed,
    ], speed: speed);
    if (!mounted) return;
    setState(() {
      _animFromId = fromId;
      _animToId = toId;
      _animCaptured = captured;
    });
    final pacing = eventPacing(speed ?? _aiSpeed);
    _attackController.duration = pacing.attackLine;
    var resultShown = false;
    void showResult() {
      if (resultShown || _attackController.value < 0.55) return;
      resultShown = true;
      _setStatus(
        captured
            ? captureStatus(
                playerName: player.name,
                isHuman: player.isHuman,
                toName: engine.defOf(toId).nameAr,
              )
            : repelledStatus(
                playerName: player.name,
                isHuman: player.isHuman,
                toName: engine.defOf(toId).nameAr,
              ),
        playerId: playerId,
      );
    }

    _attackController.addListener(showResult);
    await _attackController.forward(from: 0).orCancel.catchError((_) {});
    _attackController.removeListener(showResult);
    showResult();
    await Future<void>.delayed(pacing.resultHold);
    if (!mounted) return;
    setState(() {
      _animFromId = null;
      _animToId = null;
    });
  }

  /// Camera follows the whole owned route while the troop badge
  /// travels it, so long fortifications read as movement through
  /// connected territory rather than teleporting.
  Future<void> _playFortifyAnimation(
    FortifyResult result, {
    required int playerId,
    int? speed,
  }) async {
    if (!mounted || result.path.length < 2) return;
    final player = engine.players[playerId];
    _setStatus(
      moveStatus(
        playerName: player.name,
        isHuman: player.isHuman,
        count: result.count,
        fromName: engine.defOf(result.fromId).nameAr,
        toName: engine.defOf(result.toId).nameAr,
      ),
      playerId: playerId,
    );
    await _focusCamera([
      for (final id in result.path) engine.defOf(id).seed,
    ], speed: speed);
    if (!mounted) return;
    setState(() {
      _fortifyPath = result.path;
      _fortifyCount = result.count;
    });
    final pacing = eventPacing(speed ?? _aiSpeed);
    final legs = result.path.length - 1;
    _fortifyController.duration = Duration(
      milliseconds: (pacing.fortifyPerLeg.inMilliseconds * legs).clamp(
        420,
        1500,
      ),
    );
    await _fortifyController.forward(from: 0).orCancel.catchError((_) {});
    await Future<void>.delayed(pacing.resultHold ~/ 2);
    if (!mounted) return;
    setState(() {
      _fortifyPath = null;
      _fortifyCount = 0;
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
      final aiPlayer = engine.currentPlayer;
      _setStatus(
        turnStatus(
          playerName: aiPlayer.name,
          isHuman: false,
          phaseName: 'التعزيز',
        ),
        playerId: aiPlayer.id,
      );
      await _focusCamera([_centroidOf(aiPlayer.id)], zoom: 1.55);
      if (!mounted) break;
      _setStatus(
        reinforceStatus(playerName: aiPlayer.name, isHuman: false),
        playerId: aiPlayer.id,
      );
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
          playerId: aiPlayer.id,
          attackingTroops: result.attackingTroops,
          defendingTroops: result.defendingTroops,
        );
        if (!mounted) break;
        await Future<void>.delayed(_aiDelay ~/ 2);
      }
      if (!mounted) break;
      if (engine.phase != GamePhase.finished) {
        final fortifyMove = engine.aiFortify();
        _refresh();
        if (fortifyMove != null) {
          await _playFortifyAnimation(fortifyMove, playerId: aiPlayer.id);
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
      // Bring the camera back to the human's lands for their turn,
      // then let them choose each complete island's bonus.
      _setStatus(
        turnStatus(
          playerName: engine.players[0].name,
          isHuman: true,
          phaseName: 'التعزيز',
        ),
        playerId: 0,
      );
      await _focusCamera([_centroidOf(0)], zoom: 1.45, speed: 1);
      if (mounted && engine.hasPendingIslandBonus) {
        await _showIslandBonusDialogs();
        _refresh();
      }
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
    if (!engine.isHumanTurn || engine.hasPendingIslandBonus) return;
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

  bool _completesIsland(String toId) {
    final groupId = engine.defOf(toId).groupId;
    return territoryDefs
        .where((d) => d.groupId == groupId && d.id != toId)
        .every((d) => engine.territories[d.id]!.ownerId == 0);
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
                if (_completesIsland(toId))
                  Text(
                    'بهذا تكمل ${groupOf(engine.defOf(toId).groupId).nameAr} '
                    'كاملة: زيادتها '
                    '+${groupOf(engine.defOf(toId).groupId).reinforcementBonus} '
                    'كل جولة طول ما هي معك.',
                    style: const TextStyle(
                      color: kGold,
                      fontWeight: FontWeight.w700,
                    ),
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
      playerId: 0,
      attackingTroops: send,
      defendingTroops: defenders,
      speed: 1,
    );
    if (!mounted) return;

    final result = engine.attack(fromId, toId, send);
    if (result == null) return;
    _refresh();
    if (result.captured) _selectedId = toId;
    _refresh();
    if (engine.phase == GamePhase.finished) await _onGameFinished();
  }

  /// One choice per complete island at the start of the round:
  /// its bonus as troops to place now, or as cards for later.
  /// Capturing a single territory grants neither.
  Future<void> _showIslandBonusDialogs() async {
    while (mounted &&
        engine.currentPlayer.isHuman &&
        engine.pendingIslandBonusGroupIds.isNotEmpty) {
      final groupId = engine.pendingIslandBonusGroupIds.first;
      final group = groupOf(groupId);
      final bonus = group.reinforcementBonus;
      final cards = GameEngine.cardsForBonus(bonus);
      final choice = await showDialog<BonusChoice>(
        context: context,
        barrierDismissible: false,
        builder: (context) => AlertDialog(
          title: Text('${group.nameAr} كاملة معك!'),
          content: Text(
            'زيادتها +$bonus كل جولة طول ما الجزيرة كاملة معك. '
            'اختر زيادتك لهذه الجولة:',
          ),
          actions: [
            OutlinedButton(
              onPressed: () => Navigator.of(context).pop(BonusChoice.cards),
              child: Text('$cards بطاقة تعزيز'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(BonusChoice.troops),
              child: Text('+$bonus جنود تعزيز'),
            ),
          ],
        ),
      );
      if (!mounted) return;
      engine.chooseIslandBonus(groupId, choice ?? BonusChoice.troops);
      _refresh();
    }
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
      await _playFortifyAnimation(move, playerId: 0, speed: 1);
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
        'تعزيزك: ${engine.reinforcementBreakdownAr(0)} • المتبقي '
            '${engine.reinforcementsRemaining} — اختر منطقة لك وضعهم فيها'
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
            _StatusBar(
              text:
                  _statusText ??
                  turnStatus(
                    playerName: engine.currentPlayer.name,
                    isHuman: engine.currentPlayer.isHuman,
                    phaseName: switch (engine.phase) {
                      GamePhase.reinforce => 'التعزيز',
                      GamePhase.attack => 'الهجوم',
                      GamePhase.fortify => 'التحصين',
                      GamePhase.finished => 'انتهت اللعبة',
                    },
                  ),
              color: _statusColor,
            ),
            if (engine.currentPlayer.isHuman &&
                engine.phase != GamePhase.finished)
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 3,
                ),
                child: Text(
                  _phaseInstruction,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: kSand, fontSize: 13.5),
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
                  fortifyCount: _fortifyCount,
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
                _setStatus(
                  turnStatus(
                    playerName: engine.players[0].name,
                    isHuman: true,
                    phaseName: 'الهجوم',
                  ),
                  playerId: 0,
                );
                _refresh();
              },
              onFinishAttacking: () {
                engine.finishAttacking();
                _selectedId = null;
                _setStatus(
                  turnStatus(
                    playerName: engine.players[0].name,
                    isHuman: true,
                    phaseName: 'التحصين',
                  ),
                  playerId: 0,
                );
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

/// Top status bar naming the current event, like the reference
/// video's «Player X attacking A from B» strip. It sits above the
/// map and never covers it.
class _StatusBar extends StatelessWidget {
  const _StatusBar({required this.text, required this.color});

  final String text;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(10, 6, 10, 2),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
        color: const Color(0xFF0B1D33),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: (color ?? kGold).withValues(alpha: 0.75)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (color != null) ...[
            Container(
              width: 13,
              height: 13,
              decoration: BoxDecoration(
                color: color,
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white70, width: 1.2),
              ),
            ),
            const SizedBox(width: 8),
          ],
          Flexible(
            child: Text(
              text,
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 15.5,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ],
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
              '${groupOf(engine.defOf(selected).groupId).nameAr} '
              'زيادتها +${groupOf(engine.defOf(selected).groupId).reinforcementBonus} '
              'كل جولة إذا كملت',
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
              onPressed: onFinishAttacking,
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
    required this.fortifyCount,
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
  final int fortifyCount;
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
  CameraPose _camFrom = (pan: Offset.zero, zoom: 1);
  CameraPose _camTo = (pan: Offset.zero, zoom: 1);
  double _camTravelDistance = 0;
  Completer<void>? _cameraCompleter;

  static const double _mapWidth = mapWidth;
  static const double _mapHeight = mapHeight;

  // The realistic terrain (sea texture, shallows, relief, grain,
  // landmarks, foam) is far too heavy to repaint every frame on a
  // phone browser, so it is rendered once into a cached image in
  // map coordinates and simply blitted, scaled, each frame. Only
  // the dynamic layer (ownership, troops, highlights, attack and
  // fortify animation) is painted per frame. The margin lets the
  // sea texture extend past the map edges when zoomed out.
  static const double _cacheScale = 3; // image pixels per map unit
  static const double _cacheMargin = _MapPainter.cacheMargin;
  ui.Image? _staticImage;

  @override
  void initState() {
    super.initState();
    _cameraController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 750),
    )..addListener(_onCameraTick);
    _buildStaticCache();
  }

  Future<void> _buildStaticCache() async {
    final width = ((_mapWidth + _cacheMargin * 2) * _cacheScale).round();
    final height = ((_mapHeight + _cacheMargin * 2) * _cacheScale).round();
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    _MapPainter.staticLayer(
      scale: _cacheScale,
      origin: const Offset(
        _cacheMargin * _cacheScale,
        _cacheMargin * _cacheScale,
      ),
    ).paintStaticLayer(canvas, Size(width.toDouble(), height.toDouble()));
    final picture = recorder.endRecording();
    final image = await picture.toImage(width, height);
    picture.dispose();
    if (!mounted) {
      image.dispose();
      return;
    }
    setState(() => _staticImage = image);
  }

  @override
  void dispose() {
    _cameraController.dispose();
    _staticImage?.dispose();
    super.dispose();
  }

  void _onCameraTick() {
    final pose = cameraPoseAt(
      _cameraController.value,
      from: _camFrom,
      to: _camTo,
      travelDistance: _camTravelDistance,
    );
    setState(() {
      _zoom = pose.zoom;
      _pan = pose.pan;
    });
  }

  /// Manual touch always wins: stop the automatic camera where it
  /// is and release whoever was waiting for the glide to finish,
  /// so the turn loop can never hang on a cancelled animation.
  void stopCamera() {
    if (_cameraController.isAnimating) _cameraController.stop();
    final completer = _cameraCompleter;
    _cameraCompleter = null;
    if (completer != null && !completer.isCompleted) completer.complete();
  }

  Offset _clampPan(Offset pan, double zoom) {
    final scale = _baseScale * zoom;
    final maxX = math.max(0.0, (_mapWidth * scale - _viewport.width) / 2) + 36;
    final maxY =
        math.max(0.0, (_mapHeight * scale - _viewport.height) / 2) + 36;
    return Offset(pan.dx.clamp(-maxX, maxX), pan.dy.clamp(-maxY, maxY));
  }

  /// Glides the camera so [points] are framed, travelling from
  /// wherever the previous event left it — the map pans across the
  /// world to the next event with a zoom dip on long hops, exactly
  /// the reference video's movement. Duration grows with distance
  /// and shrinks with the opponent-speed setting.
  Future<void> focusOn(
    List<MapPoint> points, {
    double? zoom,
    int speed = 1,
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
    var targetZoom = zoom ?? 1.7;
    if (zoom == null) {
      // Frame both troop circles with comfortable padding, zoomed
      // in enough that the red line reads clearly.
      const pad = 42.0;
      final fitX = _viewport.width / ((maxX - minX + pad) * _baseScale);
      final fitY = _viewport.height / ((maxY - minY + pad) * _baseScale);
      targetZoom = math.min(fitX, fitY).clamp(1.05, 2.7);
    }
    targetZoom = targetZoom.clamp(0.8, 4.5);
    final scale = _baseScale * targetZoom;
    final targetPan = _clampPan(
      Offset((_mapWidth / 2 - mid.x) * scale, (_mapHeight / 2 - mid.y) * scale),
      targetZoom,
    );
    // Where the camera is looking now, in map units, so travel
    // distance (and therefore duration and zoom dip) is honest.
    final currentScale = _baseScale * _zoom;
    final currentMid = MapPoint(
      _mapWidth / 2 - _pan.dx / currentScale,
      _mapHeight / 2 - _pan.dy / currentScale,
    );
    final travel = math.sqrt(
      math.pow(mid.x - currentMid.x, 2) + math.pow(mid.y - currentMid.y, 2),
    );
    stopCamera();
    _camFrom = (pan: _pan, zoom: _zoom);
    _camTo = (pan: targetPan, zoom: targetZoom);
    _camTravelDistance = travel;
    _cameraController.duration = cameraTravelDuration(travel, speed);
    final completer = Completer<void>();
    _cameraCompleter = completer;
    _cameraController.forward(from: 0).whenCompleteOrCancel(() {
      if (identical(_cameraCompleter, completer)) _cameraCompleter = null;
      if (!completer.isCompleted) completer.complete();
    });
    await completer.future;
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
            Listener(
              behavior: HitTestBehavior.opaque,
              onPointerDown: (_) => stopCamera(),
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapUp: (details) {
                  final id = TerritoryGeometry.instance.territoryAt(
                    toMap(details.localPosition),
                  );
                  if (id != null) widget.onTapTerritory(id);
                },
                onScaleStart: (details) {
                  stopCamera();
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
                child: RepaintBoundary(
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
                      fortifyCount: widget.fortifyCount,
                      scale: scale,
                      origin: origin,
                      staticImage: _staticImage,
                    ),
                  ),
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
                    onPressed: () {
                      stopCamera();
                      setState(() => _zoom = (_zoom * 1.3).clamp(0.8, 4.5));
                    },
                  ),
                  IconButton.filledTonal(
                    icon: const Icon(Icons.remove),
                    onPressed: () {
                      stopCamera();
                      setState(() {
                        _zoom = (_zoom / 1.3).clamp(0.8, 4.5);
                        _pan = _clampPan(_pan, _zoom);
                      });
                    },
                  ),
                  IconButton.filledTonal(
                    icon: const Icon(Icons.center_focus_strong),
                    onPressed: () {
                      stopCamera();
                      setState(() {
                        _zoom = 1;
                        _pan = Offset.zero;
                      });
                    },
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
    this.fortifyCount = 0,
    required this.scale,
    required this.origin,
    this.staticImage,
  });

  /// Painter for the cached static terrain layer only (no engine).
  _MapPainter.staticLayer({required this.scale, required this.origin})
    : engine = null,
      selectedId = null,
      highlighted = const {},
      animFromId = null,
      animToId = null,
      animProgress = 0,
      animCaptured = false,
      fortifyPath = null,
      fortifyProgress = 0,
      fortifyCount = 0,
      staticImage = null;

  /// Map units of sea included around the map in the cached image.
  static const double cacheMargin = 110;

  final GameEngine? engine;
  final String? selectedId;
  final Set<String> highlighted;
  final String? animFromId;
  final String? animToId;
  final double animProgress;
  final bool animCaptured;
  final List<String>? fortifyPath;
  final double fortifyProgress;
  final int fortifyCount;
  final double scale;
  final Offset origin;

  /// Pre-rendered static terrain (sea texture, islands, relief,
  /// landmarks, foam, gate markers), or null while it is building.
  final ui.Image? staticImage;

  /// Screen-pixel unit at zoom 1 on a typical phone, so stroke
  /// floors and blur radii baked into the cached image keep the
  /// same on-screen size they had when painted directly.
  double get _u => scale / 1.13;

  Offset _toScreen(MapPoint p) =>
      Offset(origin.dx + p.x * scale, origin.dy + p.y * scale);

  /// Closed Catmull-Rom spline through [polygon]: turns the sampled
  /// coastline into a smooth, wavy cartoon shore.
  Path _smoothPathOf(List<MapPoint> polygon, {Offset shift = Offset.zero}) {
    final points = [for (final p in polygon) _toScreen(p) + shift];
    final path = Path()..moveTo(points.first.dx, points.first.dy);
    for (var i = 0; i < points.length; i++) {
      final p0 = points[(i - 1 + points.length) % points.length];
      final p1 = points[i];
      final p2 = points[(i + 1) % points.length];
      final p3 = points[(i + 2) % points.length];
      path.cubicTo(
        p1.dx + (p2.dx - p0.dx) / 6,
        p1.dy + (p2.dy - p0.dy) / 6,
        p2.dx - (p3.dx - p1.dx) / 6,
        p2.dy - (p3.dy - p1.dy) / 6,
        p2.dx,
        p2.dy,
      );
    }
    return path..close();
  }

  /// Territory polygon with softly rounded corners, cartoon style.
  Path _roundedPathOf(List<MapPoint> polygon) {
    final points = [for (final p in polygon) _toScreen(p)];
    final path = Path();
    for (var i = 0; i < points.length; i++) {
      final vertex = points[i];
      final prev = points[(i - 1 + points.length) % points.length];
      final next = points[(i + 1) % points.length];
      final inset = math.min(
        2.4 * scale,
        math.min((vertex - prev).distance, (next - vertex).distance) / 3,
      );
      final before =
          vertex + (prev - vertex) / (prev - vertex).distance * inset;
      final after = vertex + (next - vertex) / (next - vertex).distance * inset;
      if (i == 0) {
        path.moveTo(before.dx, before.dy);
      } else {
        path.lineTo(before.dx, before.dy);
      }
      path.quadraticBezierTo(vertex.dx, vertex.dy, after.dx, after.dy);
    }
    return path..close();
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty || scale <= 0) return;
    // Deep natural sea gradient under everything. The cached image
    // is transparent over open water, so this shows through and
    // also covers any viewport area beyond the cached margin.
    final sea = Paint()
      ..shader = const LinearGradient(
        colors: [Color(0xFF1B7FA6), Color(0xFF0E5F86), Color(0xFF083F63)],
        stops: [0, 0.55, 1],
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
      ).createShader(Offset.zero & size);
    canvas.drawRect(Offset.zero & size, sea);
    final image = staticImage;
    if (image != null) {
      // One scaled blit of the whole static terrain per frame,
      // however far the camera has panned or zoomed.
      canvas.drawImageRect(
        image,
        Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
        Rect.fromLTWH(
          origin.dx - cacheMargin * scale,
          origin.dy - cacheMargin * scale,
          (mapWidth + cacheMargin * 2) * scale,
          (mapHeight + cacheMargin * 2) * scale,
        ),
        Paint()..filterQuality = FilterQuality.medium,
      );
    } else {
      // Cache still building (first frames): paint directly.
      paintStaticLayer(canvas, size);
    }
    _paintDynamicLayer(canvas);
  }

  /// Everything that never changes during a game: sea texture and
  /// waves, sea routes, island shallows/shadows/beaches, territory
  /// terrain and relief, landmarks, coast foam and gate markers.
  /// Rendered once into [staticImage]; see _MapViewState.
  void paintStaticLayer(Canvas canvas, Size size) {
    final geometry = TerritoryGeometry.instance;
    _paintSeaTexture(canvas, size);
    _paintWaves(canvas, size);
    _paintSeaDecor(canvas);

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
          ..strokeWidth = math.max(1.4 * _u, 0.5 * scale)
          ..strokeCap = StrokeCap.round,
      );
    }

    // Landmasses: one connected blob per group in its fixed land
    // colour, divided internally into territories by dark borders.
    for (final group in islandGroups) {
      final outline = geometry.groupOutlines[group.id]!;
      final outlinePath = _smoothPathOf(outline);
      // Bathymetry: turquoise shallows fade into deep water around
      // the coast, with a soft submerged shadow to the south-east.
      for (final (width, color, alpha) in [
        (10.5, const Color(0xFF57C8C2), 0.16),
        (7.6, const Color(0xFF6FD3CB), 0.24),
        (5.0, const Color(0xFF9FE3D6), 0.34),
        (2.8, const Color(0xFFD9F2DF), 0.45),
      ]) {
        canvas.drawPath(
          outlinePath,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = math.max(4 * _u, width * scale)
            ..color = color.withValues(alpha: alpha),
        );
      }
      canvas.drawPath(
        _smoothPathOf(outline, shift: Offset(0.8 * scale, 1.8 * scale)),
        Paint()
          ..color = const Color(0xFF04283F).withValues(alpha: 0.42)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, 5 * _u),
      );
      // Wet sand and dry beach at the waterline.
      canvas.drawPath(
        outlinePath,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = math.max(5 * _u, 2.1 * scale)
          ..color = const Color(0xFFE4C98D),
      );
      canvas.drawPath(
        outlinePath,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = math.max(2.6 * _u, 1.05 * scale)
          ..color = const Color(0xFFF0DDA9),
      );
      // Natural island base showing between territory polygons.
      canvas.drawPath(
        outlinePath,
        Paint()
          ..shader = LinearGradient(
            colors: _biomePalette(group.id).take(2).toList(),
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ).createShader(outlinePath.getBounds()),
      );
      final members = territoryDefs
          .where((d) => d.groupId == group.id)
          .toList();
      for (var i = 0; i < members.length; i++) {
        final def = members[i];
        final path = _roundedPathOf(geometry.polygons[def.id]!);
        // Natural terrain tinted by the island biome, lit from the
        // north-west: pale high ground fading to shaded low ground.
        final palette = _biomePalette(group.id);
        final base = palette[i % palette.length];
        final hsl = HSLColor.fromColor(base);
        final varied = hsl
            .withLightness(
              (hsl.lightness + ((i * 37) % 5 - 2) * 0.028).clamp(0.16, 0.82),
            )
            .withSaturation((hsl.saturation * 0.92).clamp(0.0, 1.0))
            .toColor();
        final bounds = path.getBounds();
        canvas.drawPath(
          path,
          Paint()
            ..shader = LinearGradient(
              colors: [
                Color.lerp(varied, Colors.white, 0.26)!,
                varied,
                Color.lerp(varied, const Color(0xFF3B2B1D), 0.34)!,
              ],
              stops: const [0, 0.52, 1],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ).createShader(bounds),
        );
        _paintTerrainRelief(canvas, def, path);
        canvas.drawPath(
          path,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = math.max(1.0 * _u, 0.48 * scale)
            ..color = const Color(0xFF4A3826).withValues(alpha: 0.62),
        );
      }
      // Shaded landmarks distributed over the island's territories.
      for (final def in members) {
        _paintLandmark(canvas, def);
      }
      // Rocky/sandy coastline, then broken foam at the waterline.
      canvas.drawPath(
        outlinePath,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = math.max(1.7 * _u, 0.72 * scale)
          ..color = const Color(0xFF6B543A).withValues(alpha: 0.82),
      );
      _paintCoastFoam(canvas, group, outline);
    }

    // Port markers where each sea route leaves its coast, so the two
    // external entrances of every island are easy to spot.
    for (final (a, b) in seaRoutes) {
      _paintGateMarker(canvas, geometry, a, b);
      _paintGateMarker(canvas, geometry, b, a);
    }
  }

  /// Per-frame layer: ownership wash, names, troop circles,
  /// highlights, selection and the attack/fortify animation.
  /// Deliberately cheap: no blur, no texture, cached text.
  void _paintDynamicLayer(Canvas canvas) {
    final geometry = TerritoryGeometry.instance;
    const borderColor = Color(0xFF263238);
    final engine = this.engine!;

    // The human's territories get a wash of their own colour so
    // they stand out on the fixed-colour land.
    for (final def in territoryDefs) {
      final owner = engine.players[engine.territories[def.id]!.ownerId];
      if (!owner.isHuman) continue;
      _drawTerritory(
        canvas,
        def.id,
        Paint()..color = playerColors[owner.colorIndex].withValues(alpha: 0.17),
      );
      _drawTerritory(
        canvas,
        def.id,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = math.max(1.8, 0.8 * scale) / scale
          ..color = playerColors[owner.colorIndex].withValues(alpha: 0.95),
      );
    }

    // Landmass names in the sea just above each coast.
    for (final group in islandGroups) {
      final namePainter = _cachedText(
        group.nameAr,
        TextStyle(
          color: Colors.white.withValues(alpha: 0.92),
          fontSize: math.max(10, 2.7 * scale),
          fontWeight: FontWeight.w900,
          shadows: const [Shadow(color: Color(0xFF075E86), blurRadius: 3)],
        ),
        TextDirection.rtl,
      );
      final labelCenter = _toScreen(
        MapPoint(group.centerX, group.centerY - group.radiusY - 2.5),
      );
      namePainter.paint(
        canvas,
        labelCenter - Offset(namePainter.width / 2, namePainter.height / 2),
      );
    }

    // Per-round bonus badge on each island, as in the owner's
    // reference image; gold-ringed when someone owns it completely.
    for (final group in islandGroups) {
      final badgeCenter = _toScreen(
        MapPoint(group.centerX, group.centerY - group.radiusY * 0.52),
      );
      final badgeText = _cachedText(
        '+${group.reinforcementBonus}',
        TextStyle(
          color: Colors.white,
          fontSize: math.max(10, 2.6 * scale),
          fontWeight: FontWeight.w900,
        ),
        TextDirection.ltr,
      );
      final badgeRect = Rect.fromCenter(
        center: badgeCenter,
        width: badgeText.width + 16,
        height: badgeText.height + 7,
      );
      final completeOwner = territoryDefs
          .where((d) => d.groupId == group.id)
          .map((d) => engine.territories[d.id]!.ownerId)
          .toSet();
      final isComplete = completeOwner.length == 1;
      canvas.drawRRect(
        RRect.fromRectAndRadius(badgeRect, const Radius.circular(9)),
        Paint()..color = const Color(0xFF10263F).withValues(alpha: 0.88),
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(badgeRect, const Radius.circular(9)),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = isComplete ? 2.4 : 1.2
          ..color = isComplete
              ? playerColors[engine.players[completeOwner.first].colorIndex]
              : Colors.white.withValues(alpha: 0.55),
      );
      badgeText.paint(
        canvas,
        badgeCenter - Offset(badgeText.width / 2, badgeText.height / 2),
      );
    }

    // Valid targets glow.
    for (final id in highlighted) {
      _drawTerritory(
        canvas,
        id,
        Paint()..color = Colors.white.withValues(alpha: 0.22),
      );
      _drawTerritory(
        canvas,
        id,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3.2 / scale
          ..color = Colors.white,
      );
    }

    // Selected territory.
    if (selectedId != null) {
      _drawTerritory(
        canvas,
        selectedId!,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3.8 / scale
          ..color = kGold,
      );
    }

    // Territory names and owner-coloured troop circles.
    for (final def in territoryDefs) {
      final center = _toScreen(geometry.labelAnchors[def.id]!);
      final state = engine.territories[def.id]!;
      final owner = engine.players[state.ownerId];
      final ownerColor = playerColors[owner.colorIndex];

      final namePainter = _cachedText(
        def.nameAr,
        TextStyle(
          color: borderColor.withValues(alpha: 0.88),
          fontSize: math.max(7.5, 1.8 * scale),
          fontWeight: FontWeight.w800,
          shadows: const [
            Shadow(color: Color(0xE6FFF8E6), offset: Offset(0, 1)),
          ],
        ),
        TextDirection.rtl,
      );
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
      final troopPainter = _cachedText(
        '${state.troops}',
        TextStyle(
          color: ownerColor.computeLuminance() > 0.55
              ? Colors.black87
              : Colors.white,
          fontSize: radius * 1.02,
          fontWeight: FontWeight.bold,
        ),
        TextDirection.ltr,
      );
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

  /// Territory outlines in map coordinates, built once and drawn
  /// under a canvas transform in the dynamic layer instead of
  /// rebuilding rounded paths in screen coordinates every frame.
  static final Map<String, Path> _worldPathCache = {};

  void _drawTerritory(Canvas canvas, String id, Paint paint) {
    final path = _worldPathCache.putIfAbsent(id, () {
      final polygon = TerritoryGeometry.instance.polygons[id]!;
      final points = [for (final p in polygon) Offset(p.x, p.y)];
      final path = Path();
      for (var i = 0; i < points.length; i++) {
        final vertex = points[i];
        final prev = points[(i - 1 + points.length) % points.length];
        final next = points[(i + 1) % points.length];
        final inset = math.min(
          2.4,
          math.min((vertex - prev).distance, (next - vertex).distance) / 3,
        );
        final before =
            vertex + (prev - vertex) / (prev - vertex).distance * inset;
        final after =
            vertex + (next - vertex) / (next - vertex).distance * inset;
        if (i == 0) {
          path.moveTo(before.dx, before.dy);
        } else {
          path.lineTo(before.dx, before.dy);
        }
        path.quadraticBezierTo(vertex.dx, vertex.dy, after.dx, after.dy);
      }
      return path..close();
    });
    canvas.save();
    canvas.translate(origin.dx, origin.dy);
    canvas.scale(scale);
    canvas.drawPath(path, paint);
    canvas.restore();
  }

  /// Laid-out text cache: names and troop numbers are re-laid-out
  /// only when their size bucket changes, not every frame.
  static final Map<String, TextPainter> _textCache = {};

  TextPainter _cachedText(String text, TextStyle style, TextDirection dir) {
    final size = (style.fontSize! * 2).round() / 2;
    final key = '$text|$size|${style.color?.toARGB32()}|${style.fontWeight}';
    final cached = _textCache[key];
    if (cached != null) return cached;
    if (_textCache.length > 400) _textCache.clear();
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: style.copyWith(fontSize: size),
      ),
      textDirection: dir,
    )..layout();
    _textCache[key] = painter;
    return painter;
  }

  /// Decorative cartoon landmark for each territory, distributed so
  /// every island has its own character like the reference picture:
  /// castles, a lighthouse, a volcano, a waterfall, snowy mountains,
  /// palms, trees, houses, tents and rocks. Purely decorative and
  /// drawn small, offset from the seed, clipped to the territory, so
  /// names, troop circles and gate markers stay readable.
  static const Map<String, String> _landmarks = {
    // Tabuk island: castle, mountains, palms, lighthouse.
    'haql': 'castle', 'tabuk': 'mountain', 'duba': 'palm',
    'tayma': 'rock', 'wajh': 'lighthouse', 'umluj': 'palm',
    // North island: tents, rocks, houses.
    'qurayyat': 'tent', 'turayf': 'rock', 'arar': 'house',
    'sakaka': 'tree', 'domat': 'castle', 'rafha': 'tent',
    // Hail & Qassim: mountains, windmill, trees, houses.
    'hail': 'mountain', 'baqaa': 'rock', 'zulfi': 'tree',
    'buraydah': 'house', 'unaizah': 'tree', 'rass': 'windmill',
    'majmaah': 'house',
    // Madinah: volcano (Khaybar), palms, castle, lake.
    'ula': 'mountain', 'khaybar': 'volcano', 'yanbu': 'palm',
    'madinah': 'castle', 'hinakiyah': 'rock', 'badr': 'palm',
    // Makkah: palms, houses, mountains.
    'rabigh': 'palm', 'jeddah': 'lighthouse', 'makkah': 'castle',
    'taif': 'tree', 'lith': 'palm', 'qunfudhah': 'house',
    // Riyadh: castle capital, tents, rocks, trees.
    'dawadmi': 'rock', 'afif': 'tent', 'shaqra': 'house',
    'diriyah': 'castle', 'riyadh': 'castle', 'kharj': 'tree',
    'aflaj': 'palm', 'wadi_dawasir': 'tent',
    // Eastern: palms, lighthouse, houses, lake.
    'hafar': 'tent', 'khafji': 'palm', 'jubail': 'lighthouse',
    'dammam': 'house', 'ahsa': 'palm', 'salwa': 'rock',
    'yabrin': 'tent',
    // South: waterfall, green mountains, houses, dunes.
    'baha': 'waterfall', 'bisha': 'tree', 'abha': 'mountain',
    'khamis': 'house', 'jazan': 'palm', 'najran': 'castle',
    'sharurah': 'tent', 'empty_quarter': 'dune',
  };

  void _paintLandmark(Canvas canvas, TerritoryDef def) {
    final kind = _landmarks[def.id];
    if (kind == null) return;
    final geometry = TerritoryGeometry.instance;
    // Offset from the seed (name above, troop circle on it) toward a
    // corner of the territory, deterministic per territory.
    final seed = def.id.codeUnits.fold<int>(0, (a, b) => a + b);
    final angle = (seed % 8) * math.pi / 4 + 0.4;
    final centre =
        _toScreen(def.seed) +
        Offset(math.cos(angle), math.sin(angle)) * 8.2 * scale;
    final u = scale; // one map unit on screen
    canvas.save();
    canvas.clipPath(_roundedPathOf(geometry.polygons[def.id]!));
    final ink = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(0.9 * _u, 0.32 * u)
      ..color = const Color(0xFF3A2C1E).withValues(alpha: 0.38);
    Paint fill(Color c) => Paint()..color = c.withValues(alpha: 0.94);
    // Soft ground shadow so landmarks sit on the terrain.
    canvas.drawOval(
      Rect.fromCenter(
        center: centre + Offset(1.2 * u, 3.8 * u),
        width: 8.5 * u,
        height: 2.2 * u,
      ),
      Paint()
        ..color = const Color(0xFF2E2114).withValues(alpha: 0.22)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, 2 * _u),
    );
    void shape(Path path, Color color) {
      canvas.drawPath(path, fill(color));
      canvas.drawPath(path, ink);
    }

    switch (kind) {
      case 'mountain':
        shape(
          Path()
            ..moveTo(centre.dx - 4.6 * u, centre.dy + 3 * u)
            ..lineTo(centre.dx - 1.2 * u, centre.dy - 3.6 * u)
            ..lineTo(centre.dx + 0.8 * u, centre.dy - 0.6 * u)
            ..lineTo(centre.dx + 2.2 * u, centre.dy - 2.6 * u)
            ..lineTo(centre.dx + 4.6 * u, centre.dy + 3 * u)
            ..close(),
          const Color(0xFF7D7268),
        );
        shape(
          Path()
            ..moveTo(centre.dx - 2.3 * u, centre.dy - 1.7 * u)
            ..lineTo(centre.dx - 1.2 * u, centre.dy - 3.6 * u)
            ..lineTo(centre.dx - 0.1 * u, centre.dy - 1.7 * u)
            ..lineTo(centre.dx - 1.2 * u, centre.dy - 1.0 * u)
            ..close(),
          Colors.white,
        );
      case 'volcano':
        shape(
          Path()
            ..moveTo(centre.dx - 4.8 * u, centre.dy + 3.2 * u)
            ..lineTo(centre.dx - 1.4 * u, centre.dy - 2.8 * u)
            ..lineTo(centre.dx + 1.4 * u, centre.dy - 2.8 * u)
            ..lineTo(centre.dx + 4.8 * u, centre.dy + 3.2 * u)
            ..close(),
          const Color(0xFF7A5A3E),
        );
        canvas.drawOval(
          Rect.fromCenter(
            center: centre + Offset(0, -2.8 * u),
            width: 2.8 * u,
            height: 1.1 * u,
          ),
          fill(const Color(0xFFB4552D)),
        );
        canvas.drawCircle(
          centre + Offset(0.8 * u, -4.4 * u),
          0.9 * u,
          fill(Colors.white),
        );
      case 'castle':
        shape(
          Path()..addRect(
            Rect.fromCenter(
              center: centre + Offset(0, 0.6 * u),
              width: 5.6 * u,
              height: 4.6 * u,
            ),
          ),
          const Color(0xFFD9C7A7),
        );
        for (final dx in [-2.2, 0.0, 2.2]) {
          shape(
            Path()..addRect(
              Rect.fromCenter(
                center: centre + Offset(dx * u, -2.2 * u),
                width: 1.3 * u,
                height: 1.6 * u,
              ),
            ),
            const Color(0xFFD9C7A7),
          );
        }
        shape(
          Path()
            ..moveTo(centre.dx, centre.dy - 3 * u)
            ..lineTo(centre.dx, centre.dy - 5 * u)
            ..lineTo(centre.dx + 2.2 * u, centre.dy - 4.3 * u)
            ..lineTo(centre.dx, centre.dy - 3.6 * u)
            ..close(),
          const Color(0xFFB4552D),
        );
      case 'lighthouse':
        shape(
          Path()
            ..moveTo(centre.dx - 1.7 * u, centre.dy + 3.4 * u)
            ..lineTo(centre.dx - 1.0 * u, centre.dy - 2.6 * u)
            ..lineTo(centre.dx + 1.0 * u, centre.dy - 2.6 * u)
            ..lineTo(centre.dx + 1.7 * u, centre.dy + 3.4 * u)
            ..close(),
          Colors.white,
        );
        canvas.drawRect(
          Rect.fromCenter(
            center: centre + Offset(0, -0.4 * u),
            width: 2.6 * u,
            height: 1.2 * u,
          ),
          fill(const Color(0xFFB4552D)),
        );
        canvas.drawCircle(
          centre + Offset(0, -3.4 * u),
          1.1 * u,
          fill(const Color(0xFFF2C14E)),
        );
      case 'palm':
        canvas.drawPath(
          Path()
            ..moveTo(centre.dx, centre.dy + 3.4 * u)
            ..quadraticBezierTo(
              centre.dx + 0.8 * u,
              centre.dy,
              centre.dx + 0.4 * u,
              centre.dy - 2.4 * u,
            ),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = math.max(1.2 * _u, 0.55 * u)
            ..color = const Color(0xFF7A5A3E),
        );
        for (var i = 0; i < 5; i++) {
          final a = math.pi * (0.08 + i * 0.21);
          final tip =
              centre +
              Offset(
                0.4 * u + math.cos(a) * 3.6 * u * (i < 2 ? -1 : 1) * 0.8,
                -2.4 * u - math.sin(a) * 1.8 * u,
              );
          canvas.drawPath(
            Path()
              ..moveTo(centre.dx + 0.4 * u, centre.dy - 2.4 * u)
              ..quadraticBezierTo(
                (centre.dx + tip.dx) / 2,
                centre.dy - 4.2 * u,
                tip.dx,
                tip.dy,
              ),
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = math.max(1.1 * _u, 0.5 * u)
              ..strokeCap = StrokeCap.round
              ..color = const Color(0xFF3E7A3A),
          );
        }
      case 'tree':
        canvas.drawRect(
          Rect.fromCenter(
            center: centre + Offset(0, 2.2 * u),
            width: 1.1 * u,
            height: 2.4 * u,
          ),
          fill(const Color(0xFF7A5A3E)),
        );
        for (final (dx, dy, r) in [
          (0.0, -1.6, 2.6),
          (-1.9, 0.2, 1.9),
          (1.9, 0.2, 1.9),
        ]) {
          canvas.drawCircle(
            centre + Offset(dx * u, dy * u),
            r * u,
            fill(const Color(0xFF4C7A3C)),
          );
          canvas.drawCircle(centre + Offset(dx * u, dy * u), r * u, ink);
        }
      case 'house':
        shape(
          Path()..addRect(
            Rect.fromCenter(
              center: centre + Offset(0, 1.2 * u),
              width: 5 * u,
              height: 3.6 * u,
            ),
          ),
          const Color(0xFFF3E2C7),
        );
        shape(
          Path()
            ..moveTo(centre.dx - 3.2 * u, centre.dy - 0.6 * u)
            ..lineTo(centre.dx, centre.dy - 3.4 * u)
            ..lineTo(centre.dx + 3.2 * u, centre.dy - 0.6 * u)
            ..close(),
          const Color(0xFF9E5540),
        );
      case 'tent':
        shape(
          Path()
            ..moveTo(centre.dx - 4 * u, centre.dy + 3 * u)
            ..lineTo(centre.dx, centre.dy - 3.2 * u)
            ..lineTo(centre.dx + 4 * u, centre.dy + 3 * u)
            ..close(),
          const Color(0xFFE9C46A),
        );
        shape(
          Path()
            ..moveTo(centre.dx - 1.3 * u, centre.dy + 3 * u)
            ..lineTo(centre.dx, centre.dy - 0.4 * u)
            ..lineTo(centre.dx + 1.3 * u, centre.dy + 3 * u)
            ..close(),
          const Color(0xFF7A5A3E),
        );
      case 'waterfall':
        shape(
          Path()
            ..moveTo(centre.dx - 4.4 * u, centre.dy + 3.2 * u)
            ..lineTo(centre.dx - 4.4 * u, centre.dy - 3 * u)
            ..lineTo(centre.dx - 0.6 * u, centre.dy - 3 * u)
            ..lineTo(centre.dx - 0.6 * u, centre.dy + 3.2 * u)
            ..close(),
          const Color(0xFF7D7268),
        );
        canvas.drawRect(
          Rect.fromCenter(
            center: centre + Offset(0.6 * u, 0.2 * u),
            width: 2.2 * u,
            height: 6 * u,
          ),
          fill(const Color(0xFF9FD4E8)),
        );
        canvas.drawOval(
          Rect.fromCenter(
            center: centre + Offset(1.8 * u, 3.2 * u),
            width: 5.6 * u,
            height: 1.8 * u,
          ),
          fill(const Color(0xFF4E9DB8)),
        );
      case 'windmill':
        shape(
          Path()
            ..moveTo(centre.dx - 1.8 * u, centre.dy + 3.4 * u)
            ..lineTo(centre.dx - 0.8 * u, centre.dy - 1.6 * u)
            ..lineTo(centre.dx + 0.8 * u, centre.dy - 1.6 * u)
            ..lineTo(centre.dx + 1.8 * u, centre.dy + 3.4 * u)
            ..close(),
          const Color(0xFFF3E2C7),
        );
        for (var i = 0; i < 4; i++) {
          final a = i * math.pi / 2 + 0.5;
          canvas.drawLine(
            centre + Offset(0, -2.2 * u),
            centre +
                Offset(math.cos(a) * 3.2 * u, -2.2 * u + math.sin(a) * 3.2 * u),
            Paint()
              ..strokeWidth = math.max(1.2 * _u, 0.6 * u)
              ..strokeCap = StrokeCap.round
              ..color = const Color(0xFF7A5A3E),
          );
        }
      case 'dune':
        for (final dy in [0.6, 2.2]) {
          canvas.drawPath(
            Path()
              ..moveTo(centre.dx - 4.6 * u, centre.dy + dy * u)
              ..quadraticBezierTo(
                centre.dx,
                centre.dy + (dy - 2.4) * u,
                centre.dx + 4.6 * u,
                centre.dy + dy * u,
              ),
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = math.max(1.3 * _u, 0.6 * u)
              ..strokeCap = StrokeCap.round
              ..color = const Color(0xFFB98A4A),
          );
        }
      default: // rock
        shape(
          Path()
            ..moveTo(centre.dx - 4 * u, centre.dy + 2.8 * u)
            ..lineTo(centre.dx - 2.4 * u, centre.dy - 1.4 * u)
            ..lineTo(centre.dx + 0.6 * u, centre.dy - 3 * u)
            ..lineTo(centre.dx + 3.6 * u, centre.dy - 0.6 * u)
            ..lineTo(centre.dx + 4.2 * u, centre.dy + 2.8 * u)
            ..close(),
          const Color(0xFF8A8178),
        );
    }
    canvas.restore();
  }

  /// Ships and rocks scattered in the sea between islands, like the
  /// reference picture. Fixed map positions in open water.
  void _paintSeaDecor(Canvas canvas) {
    for (final (x, y, flip) in [
      (98.0, 74.0, false),
      (228.0, 70.0, true),
      (92.0, 176.0, false),
      (276.0, 196.0, true),
      (108.0, 272.0, false),
    ]) {
      _paintShip(canvas, _toScreen(MapPoint(x, y)), flip: flip);
    }
    for (final (x, y) in [(330.0, 22.0), (16.0, 282.0), (322.0, 282.0)]) {
      final c = _toScreen(MapPoint(x, y));
      final u = scale;
      final rock = Path()
        ..moveTo(c.dx - 4.5 * u, c.dy + 2 * u)
        ..lineTo(c.dx - 2 * u, c.dy - 2.4 * u)
        ..lineTo(c.dx + 1.6 * u, c.dy - 3.2 * u)
        ..lineTo(c.dx + 4.5 * u, c.dy + 2 * u)
        ..close();
      canvas.drawPath(rock, Paint()..color = const Color(0xFF6E7A80));
      canvas.drawPath(
        rock,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = math.max(0.9 * _u, 0.32 * u)
          ..color = const Color(0xFF263238).withValues(alpha: 0.7),
      );
    }
  }

  void _paintShip(Canvas canvas, Offset c, {required bool flip}) {
    final u = scale;
    final dir = flip ? -1.0 : 1.0;
    // Hull.
    final hull = Path()
      ..moveTo(c.dx - 5 * u, c.dy + 1.6 * u)
      ..lineTo(c.dx + 5 * u, c.dy + 1.6 * u)
      ..lineTo(c.dx + 3.4 * u, c.dy + 4 * u)
      ..lineTo(c.dx - 3.4 * u, c.dy + 4 * u)
      ..close();
    canvas.drawPath(hull, Paint()..color = const Color(0xFF7A5A3E));
    canvas.drawPath(
      hull,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(0.9 * _u, 0.32 * u)
        ..color = const Color(0xFF263238).withValues(alpha: 0.75),
    );
    // Mast and sail.
    canvas.drawLine(
      c + Offset(0, 1.6 * u),
      c + Offset(0, -5.4 * u),
      Paint()
        ..strokeWidth = math.max(1.1 * _u, 0.45 * u)
        ..color = const Color(0xFF6B4226),
    );
    final sail = Path()
      ..moveTo(c.dx, c.dy - 5.2 * u)
      ..quadraticBezierTo(
        c.dx + dir * 4.4 * u,
        c.dy - 2 * u,
        c.dx,
        c.dy + 1.2 * u,
      )
      ..close();
    canvas.drawPath(sail, Paint()..color = const Color(0xFFF4EFE2));
    canvas.drawPath(
      Path()
        ..moveTo(c.dx, c.dy - 5.2 * u)
        ..quadraticBezierTo(
          c.dx + dir * 2.2 * u,
          c.dy - 2 * u,
          c.dx,
          c.dy + 1.2 * u,
        )
        ..close(),
      Paint()..color = const Color(0xFFD8D2C0).withValues(alpha: 0.8),
    );
    canvas.drawPath(
      sail,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(0.9 * _u, 0.32 * u)
        ..color = const Color(0xFF263238).withValues(alpha: 0.6),
    );
    // Little flag.
    final flag = Path()
      ..moveTo(c.dx, c.dy - 5.4 * u)
      ..lineTo(c.dx + dir * 2.4 * u, c.dy - 4.8 * u)
      ..lineTo(c.dx, c.dy - 4.2 * u)
      ..close();
    canvas.drawPath(flag, Paint()..color = const Color(0xFFB4552D));
  }

  /// Natural biome palette per island: [light, mid, dark, accent].
  /// Tabuk is sand and olive scrub, Madinah dark volcanic rock with
  /// oases, the east pale salt flats and palm green, the south green
  /// highlands fading to desert, and so on.
  List<Color> _biomePalette(String groupId) => switch (groupId) {
    'tabuk' => const [
      Color(0xFFDCC084),
      Color(0xFFB7A05F),
      Color(0xFF8C7A4C),
      Color(0xFF77854F),
    ],
    'north' => const [
      Color(0xFFCFC08A),
      Color(0xFFADA468),
      Color(0xFF8B8552),
      Color(0xFFA98F5F),
    ],
    'hail_qassim' => const [
      Color(0xFFD8B878),
      Color(0xFFB98F57),
      Color(0xFF8F6B42),
      Color(0xFF7D8B4F),
    ],
    'madinah' => const [
      Color(0xFFB49B78),
      Color(0xFF8A7358),
      Color(0xFF5F5148),
      Color(0xFF6E7F4C),
    ],
    'makkah' => const [
      Color(0xFFD9B57E),
      Color(0xFFB48755),
      Color(0xFF7E5C3D),
      Color(0xFF8A7A4E),
    ],
    'riyadh' => const [
      Color(0xFFE0C08A),
      Color(0xFFC49A63),
      Color(0xFF9A7448),
      Color(0xFFA88A58),
    ],
    'eastern' => const [
      Color(0xFFE3D3A0),
      Color(0xFFC2B47E),
      Color(0xFF8FA065),
      Color(0xFF5F7F4B),
    ],
    _ => const [
      // south: green highlands to desert
      Color(0xFFA9B06B),
      Color(0xFF7E8F4E),
      Color(0xFF5C6E3E),
      Color(0xFFC2A166),
    ],
  };

  int _seedOf(String id) =>
      id.codeUnits.fold<int>(17, (a, b) => (a * 31 + b) & 0x7fffffff);

  /// Relief and texture inside one territory: soft light/shade
  /// patches, ridge lines lit from the north-west, fine grain, and
  /// vegetation or dune detail according to the island biome.
  /// Deterministic per territory so the map never shimmers.
  void _paintTerrainRelief(Canvas canvas, TerritoryDef def, Path path) {
    final bounds = path.getBounds();
    if (bounds.width < 8 || bounds.height < 8) return;
    final rng = math.Random(_seedOf(def.id));
    canvas.save();
    canvas.clipPath(path);

    // Broad elevation patches.
    for (var i = 0; i < 9; i++) {
      final centre = Offset(
        bounds.left + rng.nextDouble() * bounds.width,
        bounds.top + rng.nextDouble() * bounds.height,
      );
      final radius = bounds.width * (0.16 + rng.nextDouble() * 0.30);
      final light = i.isEven;
      canvas.drawOval(
        Rect.fromCenter(
          center: centre,
          width: radius * 2,
          height: radius * (0.55 + rng.nextDouble() * 0.5),
        ),
        Paint()
          ..color = (light ? const Color(0xFFFFF3D6) : const Color(0xFF3E2E1E))
              .withValues(alpha: light ? 0.15 : 0.14)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, 4 * _u),
      );
    }

    // Ridge lines: a shaded south-east stroke with a lit north-west
    // edge gives the ground a raised, sunlit feel.
    for (var i = 0; i < 4; i++) {
      final y = bounds.top + bounds.height * (0.18 + 0.2 * i);
      final ridge = Path()..moveTo(bounds.left - 4, y + rng.nextDouble() * 6);
      for (var x = 0.0; x <= 1.0; x += 0.2) {
        ridge.lineTo(
          bounds.left + bounds.width * x,
          y + math.sin(x * 9 + i * 2.1) * bounds.height * 0.045,
        );
      }
      canvas.drawPath(
        ridge,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = math.max(1.0 * _u, 0.5 * scale)
          ..color = const Color(0xFF4A3520).withValues(alpha: 0.24),
      );
      canvas.save();
      canvas.translate(-0.7 * scale, -0.9 * scale);
      canvas.drawPath(
        ridge,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = math.max(0.8 * _u, 0.38 * scale)
          ..color = const Color(0xFFFFF6DC).withValues(alpha: 0.28),
      );
      canvas.restore();
    }

    // Fine grain: one batched point cloud, dark and light.
    final dark = <Offset>[];
    final light = <Offset>[];
    for (var i = 0; i < 110; i++) {
      final point = Offset(
        bounds.left + rng.nextDouble() * bounds.width,
        bounds.top + rng.nextDouble() * bounds.height,
      );
      (i.isEven ? dark : light).add(point);
    }
    canvas.drawPoints(
      ui.PointMode.points,
      dark,
      Paint()
        ..strokeWidth = math.max(1.0 * _u, 0.42 * scale)
        ..strokeCap = StrokeCap.round
        ..color = const Color(0xFF3E2E1E).withValues(alpha: 0.16),
    );
    canvas.drawPoints(
      ui.PointMode.points,
      light,
      Paint()
        ..strokeWidth = math.max(1.0 * _u, 0.42 * scale)
        ..strokeCap = StrokeCap.round
        ..color = const Color(0xFFFFF8E2).withValues(alpha: 0.18),
    );

    // Biome detail: scrub/vegetation clusters on greener islands,
    // dune crest arcs on the sandy ones.
    final green = switch (def.groupId) {
      'south' => 26,
      'eastern' => 20,
      'madinah' || 'tabuk' => 13,
      'hail_qassim' || 'north' => 10,
      _ => 6,
    };
    for (var i = 0; i < green; i++) {
      final centre = Offset(
        bounds.left + rng.nextDouble() * bounds.width,
        bounds.top + rng.nextDouble() * bounds.height,
      );
      final r = (0.55 + rng.nextDouble() * 0.8) * scale;
      canvas.drawCircle(
        centre + Offset(r * 0.5, r * 0.7),
        r,
        Paint()..color = const Color(0xFF2E4423).withValues(alpha: 0.20),
      );
      canvas.drawCircle(
        centre,
        r,
        Paint()..color = const Color(0xFF4C6B35).withValues(alpha: 0.30),
      );
      canvas.drawCircle(
        centre + Offset(-r * 0.35, -r * 0.4),
        r * 0.55,
        Paint()..color = const Color(0xFF7C9A52).withValues(alpha: 0.30),
      );
    }
    if (def.groupId == 'riyadh' ||
        def.groupId == 'makkah' ||
        def.groupId == 'tabuk' ||
        def.id == 'empty_quarter') {
      for (var i = 0; i < 3; i++) {
        final y = bounds.top + bounds.height * (0.3 + 0.22 * i);
        canvas.drawPath(
          Path()
            ..moveTo(bounds.left + bounds.width * 0.08, y)
            ..quadraticBezierTo(
              bounds.center.dx,
              y - bounds.height * 0.16,
              bounds.right - bounds.width * 0.08,
              y,
            ),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = math.max(1.0 * _u, 0.5 * scale)
            ..color = const Color(0xFF8A6535).withValues(alpha: 0.22),
        );
      }
    }
    canvas.restore();
  }

  /// Broken foam where waves meet the shore: short white dashes just
  /// outside the coastline, denser and brighter on the windward side.
  void _paintCoastFoam(
    Canvas canvas,
    IslandGroup group,
    List<MapPoint> outline,
  ) {
    final centre = _toScreen(MapPoint(group.centerX, group.centerY));
    final rng = math.Random(_seedOf(group.id));
    final points = [for (final p in outline) _toScreen(p)];
    for (var i = 0; i < points.length; i++) {
      final a = points[i];
      final b = points[(i + 1) % points.length];
      final segments = math.max(2, ((b - a).distance / (7 * scale)).round());
      for (var j = 0; j < segments; j++) {
        if (rng.nextDouble() < 0.25) continue; // broken, not a ring
        final t0 = j / segments;
        final t1 = math.min(1.0, t0 + 0.55 / segments);
        Offset outward(Offset p) {
          final dir = p - centre;
          final len = dir.distance == 0 ? 1.0 : dir.distance;
          return p + dir / len * (1.15 + rng.nextDouble() * 0.8) * scale;
        }

        canvas.drawLine(
          outward(Offset.lerp(a, b, t0)!),
          outward(Offset.lerp(a, b, t1)!),
          Paint()
            ..strokeWidth = math.max(1.0 * _u, 0.55 * scale)
            ..strokeCap = StrokeCap.round
            ..color = Colors.white.withValues(
              alpha: 0.45 + rng.nextDouble() * 0.4,
            ),
        );
      }
    }
  }

  /// Broad current bands and fine grain over the deep sea.
  void _paintSeaTexture(Canvas canvas, Size size) {
    final rng = math.Random(1234);
    for (var i = 0; i < 42; i++) {
      final centre = Offset(
        rng.nextDouble() * size.width,
        rng.nextDouble() * size.height,
      );
      final w = size.width * (0.10 + rng.nextDouble() * 0.22);
      canvas.drawOval(
        Rect.fromCenter(center: centre, width: w, height: w * 0.16),
        Paint()
          ..color =
              (i.isEven ? const Color(0xFF7FD4D8) : const Color(0xFF04283F))
                  .withValues(alpha: i.isEven ? 0.045 : 0.07)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, 9 * _u),
      );
    }
    final specks = <Offset>[
      for (var i = 0; i < 420; i++)
        Offset(rng.nextDouble() * size.width, rng.nextDouble() * size.height),
    ];
    canvas.drawPoints(
      ui.PointMode.points,
      specks,
      Paint()
        ..strokeWidth = 1.1 * _u
        ..strokeCap = StrokeCap.round
        ..color = Colors.white.withValues(alpha: 0.07),
    );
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
    canvas.drawCircle(gate, 6.4 * _u, Paint()..color = const Color(0xFFF2C14E));
    canvas.drawCircle(
      gate,
      6.4 * _u,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2 * _u
        ..color = const Color(0xFF14586E),
    );
    canvas.drawCircle(gate, 3.4 * _u, Paint()..color = Colors.white);
    canvas.drawCircle(gate, 1.7 * _u, Paint()..color = const Color(0xFF14586E));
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
    // The travelling troop count rides at the head of the march.
    if (fortifyCount > 0 && progress > 0.02) {
      final head = pointAt(progress);
      final badge = _cachedText(
        '$fortifyCount',
        const TextStyle(
          color: Color(0xFF1A1405),
          fontSize: 13,
          fontWeight: FontWeight.w900,
        ),
        TextDirection.ltr,
      );
      final center = head + const Offset(0, -17);
      final rect = Rect.fromCenter(
        center: center,
        width: badge.width + 13,
        height: badge.height + 5,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect, const Radius.circular(9)),
        Paint()..color = kGold,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect, const Radius.circular(9)),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6
          ..color = const Color(0xFF263238),
      );
      badge.paint(canvas, center - Offset(badge.width / 2, badge.height / 2));
    }
  }

  void _paintWaves(Canvas canvas, Size size) {
    // White cartoon wavelets scattered over the whole sea in map
    // coordinates (drawn under the islands, so they only show on
    // water), like the reference picture.
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(1.1 * _u, 0.42 * scale)
      ..strokeCap = StrokeCap.round
      ..color = Colors.white.withValues(alpha: 0.16);
    final random = math.Random(42);
    for (var i = 0; i < 110; i++) {
      final point = _toScreen(
        MapPoint(
          random.nextDouble() * mapWidth,
          random.nextDouble() * mapHeight,
        ),
      );
      final w = (3.5 + random.nextDouble() * 4.5) * scale;
      final path = Path()
        ..moveTo(point.dx, point.dy)
        ..quadraticBezierTo(
          point.dx + w / 4,
          point.dy - 1.1 * scale,
          point.dx + w / 2,
          point.dy,
        )
        ..quadraticBezierTo(
          point.dx + 3 * w / 4,
          point.dy - 1.1 * scale,
          point.dx + w,
          point.dy,
        );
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

  /// Attack event in the reference video's style: a thick straight
  /// red line shoots from the attacker's troop circle to the
  /// defender's, red rings grip both circles, soldier dots run the
  /// line, and a capture flash pulses over the taken territory
  /// (a fading grey ring when the attack is repelled).
  void _paintAttack(Canvas canvas, TerritoryGeometry geometry) {
    final from = _toScreen(geometry.labelAnchors[animFromId!]!);
    final to = _toScreen(geometry.labelAnchors[animToId!]!);
    final progress = animProgress.clamp(0.0, 1.0);
    final line = attackLineAt(progress, from: from, to: to);
    const red = Color(0xFFE0231C);
    final circleRadius = math.max(8.5, 2.35 * scale);

    // Capture flash over the territory once the line lands.
    if (line.pulse > 0 && animCaptured) {
      _drawTerritory(
        canvas,
        animToId!,
        Paint()
          ..color = red.withValues(
            alpha: 0.34 * math.sin(math.pi * line.pulse.clamp(0.0, 1.0)),
          ),
      );
    }

    // The thick red line itself, with a soft shadow under it.
    canvas.drawLine(
      line.start + const Offset(0, 2),
      line.end + const Offset(0, 2),
      Paint()
        ..strokeWidth = 7
        ..strokeCap = StrokeCap.round
        ..color = Colors.black.withValues(alpha: 0.28),
    );
    canvas.drawLine(
      line.start,
      line.end,
      Paint()
        ..strokeWidth = 6.5
        ..strokeCap = StrokeCap.round
        ..color = red,
    );

    // Soldier dots running the line behind its tip.
    for (var i = 0; i < 3; i++) {
      final t = (progress / 0.42) - i * 0.16;
      if (t <= 0 || t > 1) continue;
      final point = Offset.lerp(from, to, t)!;
      canvas.drawCircle(point, 4.6 - i * 0.7, Paint()..color = Colors.white);
      canvas.drawCircle(
        point,
        4.6 - i * 0.7,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6
          ..color = red,
      );
    }

    // Red rings gripping both troop circles, as in the video.
    for (final center in [from, to]) {
      canvas.drawCircle(
        center,
        circleRadius + 4.5,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 4.2
          ..color = red,
      );
    }

    // Impact pulse on the defender once the line has landed.
    if (line.pulse > 0) {
      final pulse = line.pulse;
      canvas.drawCircle(
        to,
        circleRadius + 6 + pulse * 34,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 4 * (1 - pulse) + 0.6
          ..color = (animCaptured ? red : Colors.blueGrey).withValues(
            alpha: (1 - pulse) * 0.95,
          ),
      );
      canvas.drawCircle(
        to,
        circleRadius + pulse * 15,
        Paint()
          ..color = (animCaptured ? red : Colors.blueGrey).withValues(
            alpha: (1 - pulse) * 0.30,
          ),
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
          '١) التعزيز: تحصل على ٣ جنود أساسية فقط كل جولة، مهما كان '
          'عدد مناطقك، وتوزعهم عليها.\n'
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
          'زيادة الجزيرة الكاملة:\n'
          'احتلال منطقة وحدة ما يعطيك أي زيادة ولا بطايق. الزيادة '
          'تجي فقط إذا احتللت جزيرة كاملة، وتجيك كل جولة طول ما '
          'الجزيرة كاملة معك، حسب شارتها على الخريطة: تبوك +12، '
          'الشمال +10، الشرقية +18، المدينة +8، حائل والقصيم +13، '
          'الرياض +16، مكة +11، الجنوب +9. في بداية جولتك تختار '
          'زيادة كل جزيرة كاملة: جنود تعزيز توزعهم، أو بطاقات '
          '(عددها = الزيادة ÷ 3 مقربًا لأعلى، وكل بطاقة تصرفها في '
          'التعزيز تعطيك +3 جنود). إذا فقدت منطقة من الجزيرة '
          'تنقطع زيادتها لين تكملها من جديد.\n\n'
          'الخصوم يفكرون كالبشر: يختار كل خصم هدفًا لدوره — إكمال '
          'جزيرة، أو كسر جزيرة كاملة خصوصًا جزيرة المتصدر، أو '
          'الدفاع عن مدخلي جزيرته — ثم يوزع تعزيزه وبطايقه وهجماته '
          'وتحصينه لخدمة الهدف، ويعرف متى يتوقف بدل تبديد جيشه. '
          'السهل يخطئ ويترك فرصًا، والمتوسط مخطط جيد، والصعب '
          'يقرأ اللوحة أعمق ويستهدف المتصدر ويوقّت بطايقه، دون '
          'غش أو جنود إضافية.\n\n'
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
