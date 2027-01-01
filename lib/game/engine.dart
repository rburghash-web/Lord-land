import 'dart:math' as math;

import 'territories.dart';

enum Difficulty { easy, medium, hard }

extension DifficultyLabel on Difficulty {
  String get labelAr => switch (this) {
    Difficulty.easy => 'سهل',
    Difficulty.medium => 'متوسط',
    Difficulty.hard => 'صعب',
  };
}

enum GamePhase { reinforce, attack, fortify, finished }

enum BonusChoice { troops, cards }

class Player {
  Player({
    required this.id,
    required this.name,
    required this.colorIndex,
    required this.isHuman,
    this.cards = 0,
  });

  final int id;
  final String name;
  final int colorIndex;
  final bool isHuman;

  /// Reinforcement cards. Each card can be spent during the reinforce
  /// phase for +3 troops placed anywhere the player owns.
  int cards;

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'colorIndex': colorIndex,
    'isHuman': isHuman,
    'cards': cards,
  };

  factory Player.fromJson(Map<String, dynamic> json) => Player(
    id: json['id'] as int,
    name: json['name'] as String,
    colorIndex: json['colorIndex'] as int,
    isHuman: json['isHuman'] as bool,
    cards: json['cards'] as int? ?? 0,
  );
}

class TerritoryState {
  TerritoryState({required this.ownerId, required this.troops});
  int ownerId;
  int troops;

  Map<String, dynamic> toJson() => {'ownerId': ownerId, 'troops': troops};
  factory TerritoryState.fromJson(Map<String, dynamic> json) => TerritoryState(
    ownerId: json['ownerId'] as int,
    troops: json['troops'] as int,
  );
}

class AttackResult {
  const AttackResult({
    required this.fromId,
    required this.toId,
    required this.attackingTroops,
    required this.defendingTroops,
    required this.attackerLosses,
    required this.defenderLosses,
    required this.captured,
  });

  final String fromId;
  final String toId;

  /// Troops sent into the attack (half or all of the source, leaving at
  /// least one behind) and troops that were defending the target.
  final int attackingTroops;
  final int defendingTroops;
  final int attackerLosses;
  final int defenderLosses;
  final bool captured;

  /// Troops left standing in the captured territory (0 if not captured).
  int get remainingTroops => captured ? attackingTroops - defendingTroops : 0;
}

/// A completed fortification move, with the owned path it travelled
/// so the UI can draw/animate the route for human and AI alike.
class FortifyResult {
  const FortifyResult({
    required this.fromId,
    required this.toId,
    required this.count,
    required this.path,
  });
  final String fromId;
  final String toId;
  final int count;

  /// Territory ids from source to destination, inclusive, every one
  /// owned by the moving player.
  final List<String> path;
}

enum _AiObjectiveKind { complete, breakIsland, defend, expand }

/// One turn's strategic objective, chosen before reinforcing and
/// reused through attack and fortify so the AI plays a coherent turn.
class _AiPlan {
  const _AiPlan({
    required this.kind,
    required this.groupId,
    required this.descriptionAr,
    this.targetPlayerId,
  });

  final _AiObjectiveKind kind;
  final String groupId;
  final int? targetPlayerId;
  final String descriptionAr;
}

class _AiAttackCandidate {
  const _AiAttackCandidate({
    required this.fromId,
    required this.toId,
    required this.send,
    required this.score,
  });

  final String fromId;
  final String toId;
  final int send;
  final double score;
}

/// Pure game logic for Lord-land. No Flutter imports, so it is unit-testable.
class GameEngine {
  GameEngine._({
    required this.players,
    required this.territories,
    required this.difficulty,
    required math.Random random,
  }) : _random = random;

  final List<Player> players;
  final Map<String, TerritoryState> territories;
  final Difficulty difficulty;
  final math.Random _random;

  int currentPlayerIndex = 0;
  int turnNumber = 1;
  GamePhase phase = GamePhase.reinforce;
  int reinforcementsRemaining = 0;

  /// Complete islands whose per-round bonus is waiting for the
  /// troops-or-cards choice at the start of the reinforce phase.
  /// Only a whole island ever appears here: capturing a single
  /// territory grants no troops and no cards.
  final List<String> pendingIslandBonusGroupIds = [];

  /// Legacy pending-move fields kept for save-shape compatibility.
  String? pendingMoveFromId;
  String? pendingMoveToId;
  int pendingMoveMin = 1;

  /// Most recent fortification (human or AI), for route animation.
  FortifyResult? lastFortifyResult;

  int? winnerId;
  bool humanEliminated = false;
  int humanCaptures = 0;
  final List<String> log = [];

  static const List<String> _aiNames = [
    'فهد',
    'سارة',
    'خالد',
    'نورة',
    'عمر',
    'ريم',
    'سلطان',
    'هند',
    'طارق',
  ];

  /// Troops each card is worth when spent in the reinforce phase.
  static const int troopsPerCard = 3;

  /// Base reinforcements every player receives every round, however
  /// many territories they own. The only extra income is the bonus
  /// of each island owned completely (see [IslandGroup]).
  static const int baseReinforcements = 3;

  /// Cards granted when choosing cards instead of an island bonus.
  /// Delayed and flexible, so worth slightly more than the raw bonus:
  /// Tabuk (+12) -> 4 cards (12 troops later), Madinah (+8) -> 3 cards.
  static int cardsForBonus(int bonus) => (bonus / troopsPerCard).ceil();

  factory GameEngine.newGame({
    required int aiCount,
    required Difficulty difficulty,
    int humanColorIndex = 0,
    math.Random? random,
  }) {
    assert(aiCount >= 1 && aiCount <= 9);
    final rng = random ?? math.Random();
    final colorPool = List<int>.generate(10, (i) => i)..remove(humanColorIndex);
    final players = <Player>[
      Player(id: 0, name: 'أنت', colorIndex: humanColorIndex, isHuman: true),
      for (var i = 0; i < aiCount; i++)
        Player(
          id: i + 1,
          name: _aiNames[i],
          colorIndex: colorPool[i],
          isHuman: false,
        ),
    ];

    final ids = territoryDefs.map((d) => d.id).toList()..shuffle(rng);
    final territories = <String, TerritoryState>{};
    for (var i = 0; i < ids.length; i++) {
      territories[ids[i]] = TerritoryState(
        ownerId: i % players.length,
        troops: 1,
      );
    }

    // Owner-specified v5 start: every territory in the world begins
    // with exactly 1 troop, for the human and every AI. No extra
    // starting armies; the first turn's normal reinforcements are
    // what builds the first attacking force.

    final engine = GameEngine._(
      players: players,
      territories: territories,
      difficulty: difficulty,
      random: rng,
    );
    engine._addLog('بدأت اللعبة على جزر السعودية الكبرى. دورك أولًا!');
    engine._beginTurn();
    return engine;
  }

  Player get currentPlayer => players[currentPlayerIndex];
  bool get isHumanTurn => currentPlayer.isHuman && phase != GamePhase.finished;
  bool get hasPendingIslandBonus => pendingIslandBonusGroupIds.isNotEmpty;

  TerritoryDef defOf(String id) => territoryDefs.firstWhere((d) => d.id == id);

  List<String> territoriesOf(int playerId) => territories.entries
      .where((e) => e.value.ownerId == playerId)
      .map((e) => e.key)
      .toList();

  bool isAlive(int playerId) => territoriesOf(playerId).isNotEmpty;

  /// Total troops a player has across all their territories (top HUD).
  int totalTroopsOf(int playerId) => territories.values
      .where((t) => t.ownerId == playerId)
      .fold(0, (sum, t) => sum + t.troops);

  /// Players still in the game (bottom HUD).
  int get alivePlayerCount => players.where((p) => isAlive(p.id)).length;

  /// Islands [playerId] owns completely right now.
  List<IslandGroup> completeIslandsOf(int playerId) => [
    for (final group in islandGroups)
      if (territoryDefs
          .where((d) => d.groupId == group.id)
          .every((d) => territories[d.id]!.ownerId == playerId))
        group,
  ];

  bool ownsWholeIsland(int playerId, String groupId) =>
      completeIslandsOf(playerId).any((g) => g.id == groupId);

  /// Total per-round island bonus [playerId] is entitled to choose
  /// as troops or cards at the start of their turn.
  int islandBonusTotalFor(int playerId) =>
      completeIslandsOf(playerId)
          .fold(0, (sum, g) => sum + g.reinforcementBonus);

  /// Troops a player receives in a round if every island bonus is
  /// taken as troops: exactly 3 base, plus complete-island bonuses.
  /// Territory count alone never adds anything.
  int reinforcementsFor(int playerId) =>
      baseReinforcements + islandBonusTotalFor(playerId);

  /// Human-readable breakdown of this round's income, e.g.
  /// "٣ أساسية + تبوك +12" (digits as in the rest of the UI).
  String reinforcementBreakdownAr(int playerId) {
    final islands = completeIslandsOf(playerId);
    if (islands.isEmpty) return '$baseReinforcements أساسية فقط';
    final parts = [
      '$baseReinforcements أساسية',
      for (final g in islands) '${g.nameAr} +${g.reinforcementBonus}',
    ];
    return parts.join(' + ');
  }

  bool isBorder(String territoryId) {
    final owner = territories[territoryId]!.ownerId;
    return TerritoryGeometry.instance.adjacency[territoryId]!.any(
      (n) => territories[n]!.ownerId != owner,
    );
  }

  void _addLog(String message) {
    log.insert(0, message);
    if (log.length > 40) log.removeLast();
  }

  void _beginTurn() {
    phase = GamePhase.reinforce;
    // Exactly 3 base troops every round. Each island owned
    // completely adds its bonus, chosen as troops or cards before
    // placing anything; losing one territory of the island cuts
    // the bonus from the next round until it is whole again.
    reinforcementsRemaining = baseReinforcements;
    pendingIslandBonusGroupIds
      ..clear()
      ..addAll(completeIslandsOf(currentPlayer.id).map((g) => g.id));
    _addLog(
      'دور ${currentPlayer.name}: تعزيز '
      '${reinforcementBreakdownAr(currentPlayer.id)}.',
    );
  }

  /// Resolves one complete island's per-round bonus: troops added
  /// to this round's placement pool, or cards instead. This is the
  /// only source of cards in the game.
  bool chooseIslandBonus(String groupId, BonusChoice choice) {
    if (phase != GamePhase.reinforce) return false;
    if (!pendingIslandBonusGroupIds.remove(groupId)) return false;
    final group = groupOf(groupId);
    if (choice == BonusChoice.troops) {
      reinforcementsRemaining += group.reinforcementBonus;
      _addLog(
        '${currentPlayer.name} أخذ زيادة ${group.nameAr} كاملة: '
        '+${group.reinforcementBonus} جنود تعزيز.',
      );
    } else {
      final cards = cardsForBonus(group.reinforcementBonus);
      currentPlayer.cards += cards;
      _addLog(
        '${currentPlayer.name} أخذ زيادة ${group.nameAr} كاملة: '
        '$cards بطاقة تعزيز (كل بطاقة = $troopsPerCard جنود لاحقًا).',
      );
    }
    return true;
  }

  // --- Reinforce phase -----------------------------------------------------

  /// Spends [count] of the current player's cards for troops to place.
  bool spendCards(int count) {
    if (phase != GamePhase.reinforce || hasPendingIslandBonus || count <= 0) {
      return false;
    }
    if (currentPlayer.cards < count) return false;
    currentPlayer.cards -= count;
    reinforcementsRemaining += count * troopsPerCard;
    _addLog(
      '${currentPlayer.name} صرف $count بطاقة وحصل على '
      '${count * troopsPerCard} جنود تعزيز.',
    );
    return true;
  }

  bool placeReinforcement(String territoryId, int count) {
    if (phase != GamePhase.reinforce || hasPendingIslandBonus) return false;
    final state = territories[territoryId];
    if (state == null || state.ownerId != currentPlayer.id) return false;
    if (count <= 0 || count > reinforcementsRemaining) return false;
    state.troops += count;
    reinforcementsRemaining -= count;
    // Stay in the reinforce phase while the human still holds cards, so
    // they can spend them before attacking instead of losing the chance.
    if (reinforcementsRemaining == 0 &&
        !(currentPlayer.isHuman && currentPlayer.cards > 0)) {
      phase = GamePhase.attack;
    }
    return true;
  }

  /// Skips placing any remaining reinforcements (they are lost).
  void finishReinforcing() {
    if (phase == GamePhase.reinforce && !hasPendingIslandBonus) {
      reinforcementsRemaining = 0;
      phase = GamePhase.attack;
    }
  }

  // --- Attack phase --------------------------------------------------------

  bool canAttack(String fromId, String toId) {
    if (phase != GamePhase.attack) return false;
    final from = territories[fromId];
    final to = territories[toId];
    if (from == null || to == null) return false;
    return from.ownerId == currentPlayer.id &&
        to.ownerId != currentPlayer.id &&
        from.troops >= 2 &&
        TerritoryGeometry.instance.areAdjacent(fromId, toId);
  }

  /// Most troops that can be sent from [fromId]: all of them except the
  /// one that must stay behind.
  int fullAttackCount(String fromId) => territories[fromId]!.troops - 1;

  /// Half of the troops in [fromId] (at least 1, never the last one).
  int halfAttackCount(String fromId) {
    final troops = territories[fromId]!.troops;
    return (troops ~/ 2).clamp(1, math.max(1, troops - 1));
  }

  /// Deterministic combat, no dice: the higher number wins outright.
  ///
  /// The attacker sends [troopCount] troops (half or all of the source,
  /// leaving at least one behind). If they outnumber the defenders the
  /// territory is captured and the difference stays in it. Otherwise the
  /// attack fails: the attackers are lost and the defenders are reduced
  /// by the same number — except that a tie leaves the defender standing
  /// with 1 troop, so a territory is never left empty without capture.
  AttackResult? attack(String fromId, String toId, int troopCount) {
    if (!canAttack(fromId, toId)) return null;
    final from = territories[fromId]!;
    final to = territories[toId]!;
    final sent = troopCount.clamp(1, fullAttackCount(fromId));
    final defenders = to.troops;
    final captured = sent > defenders;

    from.troops -= sent;
    final int attackerLosses;
    final int defenderLosses;
    if (captured) {
      attackerLosses = defenders;
      defenderLosses = defenders;
      final previousOwner = to.ownerId;
      to.ownerId = currentPlayer.id;
      to.troops = sent - defenders;
      if (currentPlayer.isHuman) humanCaptures++;
      _addLog(
        '${currentPlayer.name} هاجم ${defOf(toId).nameAr} بـ$sent ضد '
        '$defenders واحتلها!',
      );
      if (!isAlive(previousOwner)) {
        _addLog('خرج ${players[previousOwner].name} من اللعبة.');
        if (players[previousOwner].isHuman) humanEliminated = true;
      }
    } else {
      attackerLosses = sent;
      // A tie (sent == defenders) still leaves 1 defender standing.
      defenderLosses = math.min(sent, defenders - 1);
      to.troops = defenders - defenderLosses;
      _addLog(
        '${currentPlayer.name} هاجم ${defOf(toId).nameAr} من '
        '${defOf(fromId).nameAr} بـ$sent ضد $defenders وصُدّ الهجوم.',
      );
    }
    if (captured) _checkGameEnd();
    return AttackResult(
      fromId: fromId,
      toId: toId,
      attackingTroops: sent,
      defendingTroops: defenders,
      attackerLosses: attackerLosses,
      defenderLosses: defenderLosses,
      captured: captured,
    );
  }

  void finishAttacking() {
    if (phase == GamePhase.attack) {
      phase = GamePhase.fortify;
    }
  }

  // --- Fortify phase -------------------------------------------------------

  /// True when [toId] is connected to [fromId] by a path that stays
  /// entirely within territories owned by [playerId] — land borders
  /// inside an island and dashed sea gates between islands both count
  /// as links, but every territory on the path must be theirs. Owning
  /// two territories on the same island is not enough on its own.
  bool isConnectedThroughOwn(String fromId, String toId, int playerId) =>
      fortifyPath(fromId, toId, playerId) != null;

  /// Shortest path from [fromId] to [toId] staying entirely within
  /// territories owned by [playerId] (land borders and dashed sea
  /// gates both count), or null when no owned path exists. This is
  /// the one fortification rule for the human and every AI: distance
  /// does not matter — Riyadh to Tabuk is allowed when the whole
  /// route is yours — and direct adjacency is never required.
  List<String>? fortifyPath(String fromId, String toId, int playerId) {
    if (territories[fromId]?.ownerId != playerId ||
        territories[toId]?.ownerId != playerId) {
      return null;
    }
    final previous = <String, String?>{fromId: null};
    final queue = <String>[fromId];
    var head = 0;
    while (head < queue.length) {
      final current = queue[head++];
      if (current == toId) break;
      for (final neighbor in TerritoryGeometry.instance.adjacency[current]!) {
        if (territories[neighbor]!.ownerId == playerId &&
            !previous.containsKey(neighbor)) {
          previous[neighbor] = current;
          queue.add(neighbor);
        }
      }
    }
    if (!previous.containsKey(toId)) return null;
    final path = <String>[];
    String? current = toId;
    while (current != null) {
      path.add(current);
      current = previous[current];
    }
    return path.reversed.toList();
  }

  /// Every territory troops may fortify into from [fromId] right now:
  /// own territories connected through own land/sea-gate paths.
  Set<String> fortifyDestinations(String fromId) {
    if (phase != GamePhase.fortify) return const {};
    return territoryDefs
        .map((d) => d.id)
        .where((id) => canFortify(fromId, id))
        .toSet();
  }

  /// Fortification is allowed along any connected path of own
  /// territories (see [fortifyPath]), however long, for the human
  /// and AI alike; only a jump without an owned path is forbidden.
  bool canFortify(String fromId, String toId) {
    if (phase != GamePhase.fortify || fromId == toId) return false;
    final from = territories[fromId];
    final to = territories[toId];
    if (from == null || to == null) return false;
    if (from.ownerId != currentPlayer.id ||
        to.ownerId != currentPlayer.id ||
        from.troops < 2) {
      return false;
    }
    return isConnectedThroughOwn(fromId, toId, currentPlayer.id);
  }

  bool fortify(String fromId, String toId, int count) {
    if (!canFortify(fromId, toId)) return false;
    if (count < 1 || count > territories[fromId]!.troops - 1) return false;
    territories[fromId]!.troops -= count;
    territories[toId]!.troops += count;
    lastFortifyResult = FortifyResult(
      fromId: fromId,
      toId: toId,
      count: count,
      path: fortifyPath(fromId, toId, currentPlayer.id) ?? [fromId, toId],
    );
    _addLog(
      '${currentPlayer.name} نقل $count جنود من ${defOf(fromId).nameAr} '
      'إلى ${defOf(toId).nameAr} عبر مناطقه المترابطة.',
    );
    return true;
  }

  void endTurn() {
    if (phase == GamePhase.finished || hasPendingIslandBonus) return;
    if (_checkGameEnd()) return;
    var next = currentPlayerIndex;
    do {
      next = (next + 1) % players.length;
    } while (!isAlive(players[next].id));
    currentPlayerIndex = next;
    if (next == 0) turnNumber++;
    _beginTurn();
  }

  bool _checkGameEnd() {
    final alive = players.where((p) => isAlive(p.id)).toList();
    if (alive.length == 1) {
      winnerId = alive.first.id;
      phase = GamePhase.finished;
      _addLog('فاز ${alive.first.name} بالسيطرة على السعودية كلها!');
      return true;
    }
    if (humanEliminated) {
      phase = GamePhase.finished;
      _addLog('خسرت كل أقاليمك. انتهت اللعبة.');
      return true;
    }
    return false;
  }

  // --- AI ------------------------------------------------------------------
  // The UI calls these step by step with delays so the player can follow.
  //
  // The AI plays one coherent turn, like a person: it first reads the
  // board and picks an objective (complete a nearby island, break a
  // complete island — especially the leader's — defend its own island
  // entrances, or expand safely), then lets that objective drive the
  // bonus/cards choice, reinforcement placement, attack sequence and
  // final fortification. It has no hidden information and no extra
  // troops: every decision uses only the public board and legal moves.
  //
  // Difficulty is honest thinking depth, not cheating:
  //  * easy   — basic objective sense, noisy judgement, human mistakes;
  //  * medium — a good planner with one step of follow-up evaluation;
  //  * hard   — sharper leader/threat weighting and a bounded search
  //             over follow-up attack sequences and enemy replies.
  // Search is capped by a node budget (not wall-clock luck), so an AI
  // turn stays fast on a phone browser.

  _AiPlan? _aiPlan;
  int? _aiPlanPlayerId;
  int? _aiPlanTurn;

  Map<String, TerritoryState> _cloneBoard(
    Map<String, TerritoryState> board,
  ) => {
    for (final e in board.entries)
      e.key: TerritoryState(ownerId: e.value.ownerId, troops: e.value.troops),
  };

  static final Map<String, List<TerritoryDef>> _membersByGroup = {
    for (final group in islandGroups)
      group.id: territoryDefs.where((d) => d.groupId == group.id).toList(),
  };

  /// Cached: [islandEntrances] rebuilds its map on every access.
  static final Map<String, Set<String>> _entrances = islandEntrances;

  List<TerritoryDef> _membersOf(String groupId) => _membersByGroup[groupId]!;

  int _ownedCountIn(
    Map<String, TerritoryState> board,
    int playerId,
    String groupId,
  ) =>
      _membersOf(groupId).where((d) => board[d.id]!.ownerId == playerId).length;

  int? _completeIslandOwner(Map<String, TerritoryState> board, String groupId) {
    final members = _membersOf(groupId);
    final owner = board[members.first.id]!.ownerId;
    return members.every((d) => board[d.id]!.ownerId == owner) ? owner : null;
  }

  bool _isEntrance(String territoryId) =>
      _entrances[defOf(territoryId).groupId]!.contains(territoryId);

  /// Income a player would get next round from complete islands.
  int _incomeOf(Map<String, TerritoryState> board, int playerId) {
    var income = baseReinforcements;
    for (final group in islandGroups) {
      if (_completeIslandOwner(board, group.id) == playerId) {
        income += group.reinforcementBonus;
      }
    }
    return income;
  }

  /// Overall strength as a human would judge the leader: armies,
  /// territory and, above all, recurring island income.
  double _strengthOf(Map<String, TerritoryState> board, int playerId) {
    var troops = 0;
    var count = 0;
    for (final state in board.values) {
      if (state.ownerId == playerId) {
        troops += state.troops;
        count++;
      }
    }
    if (count == 0) return 0;
    return troops +
        count * 1.5 +
        _incomeOf(board, playerId) * 4.0 +
        players[playerId].cards * 2.0;
  }

  int? _leaderId(Map<String, TerritoryState> board, int exceptPlayerId) {
    int? leader;
    var best = -1.0;
    for (final player in players) {
      if (player.id == exceptPlayerId) continue;
      final strength = _strengthOf(board, player.id);
      if (strength > best) {
        best = strength;
        leader = player.id;
      }
    }
    return leader;
  }

  /// Strongest attack an enemy could launch into [territoryId] right
  /// now (full attack, leaving one behind).
  int _enemyMaxSend(Map<String, TerritoryState> board, String territoryId) {
    final owner = board[territoryId]!.ownerId;
    var threat = 0;
    for (final n in TerritoryGeometry.instance.adjacency[territoryId]!) {
      final state = board[n]!;
      if (state.ownerId != owner) {
        threat = math.max(threat, state.troops - 1);
      }
    }
    return threat;
  }

  bool _isBorderOn(Map<String, TerritoryState> board, String territoryId) =>
      _enemyMaxSend(board, territoryId) > 0 ||
      TerritoryGeometry.instance.adjacency[territoryId]!.any(
        (n) => board[n]!.ownerId != board[territoryId]!.ownerId,
      );

  /// Board evaluation from [playerId]'s point of view. This is the
  /// shared judgement behind reinforcing, attacking and fortifying,
  /// so the phases pull in the same direction.
  double _evaluateBoard(
    Map<String, TerritoryState> board,
    int playerId,
    _AiPlan? plan,
  ) {
    final defenseAwareness = switch (difficulty) {
      Difficulty.easy => 0.55,
      Difficulty.medium => 1.0,
      Difficulty.hard => 1.3,
    };
    final incomeWeight = switch (difficulty) {
      Difficulty.easy => 0.15,
      Difficulty.medium => 6.0,
      Difficulty.hard => 7.5,
    };
    final leader = _leaderId(board, playerId);
    var score = 0.0;

    var ownTroops = 0;
    var ownCount = 0;
    for (final state in board.values) {
      if (state.ownerId == playerId) {
        ownTroops += state.troops;
        ownCount++;
      }
    }
    if (ownCount == 0) return -10000;
    score += ownTroops + ownCount * 2.4;

    // Island income and progress toward it dominate long-term play.
    for (final group in islandGroups) {
      final members = _membersOf(group.id);
      final own = _ownedCountIn(board, playerId, group.id);
      final fraction = own / members.length;
      score += group.reinforcementBonus * fraction * fraction * 2.2;
      final completeOwner = _completeIslandOwner(board, group.id);
      if (completeOwner == playerId) {
        score += group.reinforcementBonus * incomeWeight;
      } else if (completeOwner != null) {
        score -=
            group.reinforcementBonus *
            incomeWeight *
            (completeOwner == leader ? 1.15 : 0.85);
      }
      // Holding an entrance of an island you mostly own is a foothold.
      if (fraction >= 0.5) {
        for (final entrance in _entrances[group.id]!) {
          if (board[entrance]!.ownerId == playerId) {
            score += group.reinforcementBonus * 0.12;
          }
        }
      }
      if (plan != null && plan.groupId == group.id) {
        score += own * group.reinforcementBonus * 0.16;
      }
    }

    // Denying the leader matters more than bullying the weakest.
    // Easy barely tracks who is leading; hard tracks it closely.
    final leaderWeight = switch (difficulty) {
      Difficulty.easy => 0.04,
      Difficulty.medium => 0.18,
      Difficulty.hard => 0.22,
    };
    final otherWeight = switch (difficulty) {
      Difficulty.easy => 0.03,
      Difficulty.medium => 0.07,
      Difficulty.hard => 0.08,
    };
    for (final player in players) {
      if (player.id == playerId) continue;
      score -=
          _strengthOf(board, player.id) *
          (player.id == leader ? leaderWeight : otherWeight);
    }

    // Border safety: a territory an enemy can capture next turn is a
    // liability, doubly so at a complete island's entrance. Spare
    // troops idling in the interior are wasted.
    for (final def in territoryDefs) {
      final state = board[def.id]!;
      if (state.ownerId != playerId) continue;
      final threat = _enemyMaxSend(board, def.id);
      final border = _isBorderOn(board, def.id);
      if (!border) {
        score -= math.max(0, state.troops - 3) * 0.12;
        continue;
      }
      score += math.sqrt(state.troops) * 0.35;
      final deficit = threat + 1 - state.troops;
      if (deficit > 0) {
        var penalty = deficit * (_isEntrance(def.id) ? 2.2 : 1.1);
        if (_completeIslandOwner(board, def.groupId) == playerId) {
          penalty += groupOf(def.groupId).reinforcementBonus * 0.55;
        }
        if (plan?.kind == _AiObjectiveKind.defend &&
            plan?.groupId == def.groupId) {
          penalty += deficit * 1.5;
        }
        score -= penalty * defenseAwareness;
      } else {
        score += math.min(state.troops - threat - 1, 6) * 0.18;
      }
    }
    return score;
  }

  /// Enemy territories in [groupId] that [playerId] can attack now,
  /// weakest first.
  List<String> _attackableInGroup(
    Map<String, TerritoryState> board,
    int playerId,
    String groupId,
  ) {
    final targets = <String>{};
    for (final def in _membersOf(groupId)) {
      if (board[def.id]!.ownerId == playerId) continue;
      final reachable = TerritoryGeometry.instance.adjacency[def.id]!.any(
        (n) => board[n]!.ownerId == playerId,
      );
      if (reachable) targets.add(def.id);
    }
    return targets.toList()
      ..sort((a, b) => board[a]!.troops.compareTo(board[b]!.troops));
  }

  bool _canCaptureNow(
    Map<String, TerritoryState> board,
    int playerId,
    String targetId, {
    int extraTroops = 0,
  }) {
    for (final n in TerritoryGeometry.instance.adjacency[targetId]!) {
      final state = board[n]!;
      if (state.ownerId == playerId &&
          state.troops + extraTroops - 1 > board[targetId]!.troops) {
        return true;
      }
    }
    return false;
  }

  /// Reads the board and chooses this turn's objective.
  _AiPlan _choosePlan(int playerId) {
    final board = territories;
    final leader = _leaderId(board, playerId);
    final noise = switch (difficulty) {
      Difficulty.easy => 18.0,
      Difficulty.medium => 5.0,
      Difficulty.hard => 1.0,
    };
    _AiPlan? best;
    var bestScore = -double.infinity;

    void consider(_AiPlan plan, double score) {
      final judged = score + _random.nextDouble() * noise;
      if (judged > bestScore) {
        bestScore = judged;
        best = plan;
      }
    }

    for (final group in islandGroups) {
      final members = _membersOf(group.id);
      final own = _ownedCountIn(board, playerId, group.id);
      final missing = members.length - own;
      final completeOwner = _completeIslandOwner(board, group.id);
      final bonus = group.reinforcementBonus;

      if (completeOwner == playerId) {
        // Defend a complete island whose entrance can be taken.
        var deficit = 0;
        for (final entrance in _entrances[group.id]!) {
          deficit = math.max(
            deficit,
            _enemyMaxSend(board, entrance) + 1 - board[entrance]!.troops,
          );
        }
        if (deficit > 0) {
          consider(
            _AiPlan(
              kind: _AiObjectiveKind.defend,
              groupId: group.id,
              descriptionAr: 'الدفاع عن مداخل ${group.nameAr}',
            ),
            40 + bonus * 2.0 + deficit * 8.0,
          );
        } else {
          consider(
            _AiPlan(
              kind: _AiObjectiveKind.defend,
              groupId: group.id,
              descriptionAr: 'حماية ${group.nameAr} والتوسع منها',
            ),
            bonus * 0.7,
          );
        }
        continue;
      }

      if (completeOwner != null) {
        // Break a complete island, above all the leader's. Easy AI
        // only notices an obviously weak entrance.
        final entrances = _entrances[group.id]!
            .where(
              (id) =>
                  _canCaptureNow(board, playerId, id, extraTroops: 3) ||
                  TerritoryGeometry.instance.adjacency[id]!.any(
                    (n) => board[n]!.ownerId == playerId,
                  ),
            )
            .toList();
        final reachable = entrances.isNotEmpty;
        final weakest = _entrances[group.id]!
            .map((id) => board[id]!.troops)
            .reduce(math.min);
        if (difficulty == Difficulty.easy && (!reachable || weakest > 2)) {
          // Falls through to expansion below.
        } else {
          final isLeader = completeOwner == leader;
          consider(
            _AiPlan(
              kind: _AiObjectiveKind.breakIsland,
              groupId: group.id,
              targetPlayerId: completeOwner,
              descriptionAr:
                  'كسر ${group.nameAr} من ${players[completeOwner].name}',
            ),
            bonus * (isLeader ? 5.2 : 3.8) -
                weakest * 1.1 +
                (reachable ? 18 : -25) +
                (difficulty == Difficulty.hard && isLeader ? 10 : 0),
          );
          continue;
        }
      }

      if (own > 0 && missing > 0) {
        // Complete a nearby island. Easy only sees the last step or two.
        final seeable = difficulty == Difficulty.easy
            ? missing <= 2
            : missing <= 4;
        if (seeable) {
          final targets = _attackableInGroup(board, playerId, group.id);
          final missingDefenders = members
              .where((d) => board[d.id]!.ownerId != playerId)
              .fold(0, (sum, d) => sum + board[d.id]!.troops);
          var score =
              bonus *
                  switch (missing) {
                    1 => 7.0,
                    2 => 4.2,
                    3 => 2.5,
                    _ => 1.4,
                  } -
              missingDefenders * 0.8 -
              (targets.isEmpty ? 18 : 0) +
              own * 2.0;
          if (missing == 1 &&
              targets.isNotEmpty &&
              _canCaptureNow(board, playerId, targets.first, extraTroops: 3)) {
            score += 45;
          }
          consider(
            _AiPlan(
              kind: _AiObjectiveKind.complete,
              groupId: group.id,
              descriptionAr: 'إكمال ${group.nameAr}',
            ),
            score,
          );
        }
      }

      if (own > 0) {
        // Safe expansion from a foothold, toward weak neighbours.
        final targets = _attackableInGroup(board, playerId, group.id);
        final weak = targets.where((id) => board[id]!.troops <= 2).length;
        consider(
          _AiPlan(
            kind: _AiObjectiveKind.expand,
            groupId: group.id,
            descriptionAr: 'التوسع في ${group.nameAr}',
          ),
          6 + bonus * own / members.length + weak * 3.0,
        );
      }
    }

    return best ??
        const _AiPlan(
          kind: _AiObjectiveKind.expand,
          groupId: 'tabuk',
          descriptionAr: 'التوسع بحذر',
        );
  }

  bool _planStillValid(_AiPlan plan, int playerId) {
    final completeOwner = _completeIslandOwner(territories, plan.groupId);
    return switch (plan.kind) {
      _AiObjectiveKind.complete => completeOwner != playerId,
      _AiObjectiveKind.breakIsland => completeOwner == plan.targetPlayerId,
      _AiObjectiveKind.defend => completeOwner == playerId,
      _AiObjectiveKind.expand => true,
    };
  }

  _AiPlan _ensurePlan({bool announce = false}) {
    final player = currentPlayer;
    if (_aiPlan == null ||
        _aiPlanPlayerId != player.id ||
        _aiPlanTurn != turnNumber ||
        !_planStillValid(_aiPlan!, player.id)) {
      _aiPlan = _choosePlan(player.id);
      _aiPlanPlayerId = player.id;
      _aiPlanTurn = turnNumber;
      if (announce) {
        _addLog('${player.name} يخطط: ${_aiPlan!.descriptionAr}.');
      }
    }
    return _aiPlan!;
  }

  /// Extra troops beyond the base 3 that would make this turn's plan
  /// actually work: shoring up a threatened entrance, or reaching the
  /// strength to take the objective territory. Drives whether island
  /// bonuses are taken as troops and whether cards are spent now.
  int _desiredExtraTroops(_AiPlan plan, int playerId) {
    var need = 0;

    // Defence: every complete island entrance an enemy can capture.
    for (final group in islandGroups) {
      if (_completeIslandOwner(territories, group.id) != playerId) continue;
      for (final entrance in _entrances[group.id]!) {
        need = math.max(
          need,
          _enemyMaxSend(territories, entrance) +
              1 -
              territories[entrance]!.troops,
        );
      }
    }

    // Offence: strength to take the objective's key territory.
    final targets = switch (plan.kind) {
      _AiObjectiveKind.complete => _attackableInGroup(
        territories,
        playerId,
        plan.groupId,
      ),
      _AiObjectiveKind.breakIsland =>
        _entrances[plan.groupId]!
            .where(
              (id) => TerritoryGeometry.instance.adjacency[id]!.any(
                (n) => territories[n]!.ownerId == playerId,
              ),
            )
            .toList()
          ..sort(
            (a, b) => territories[a]!.troops.compareTo(territories[b]!.troops),
          ),
      _ => const <String>[],
    };
    if (targets.isNotEmpty) {
      final target = targets.first;
      var bestSource = 0;
      for (final n in TerritoryGeometry.instance.adjacency[target]!) {
        if (territories[n]!.ownerId == playerId) {
          bestSource = math.max(bestSource, territories[n]!.troops);
        }
      }
      // Full attack must outnumber the defenders and leave one behind.
      need = math.max(need, territories[target]!.troops + 2 - bestSource);
      if (plan.kind == _AiObjectiveKind.complete) {
        // A short chain to finish the island is worth funding too.
        final missing = _membersOf(plan.groupId)
            .where((d) => territories[d.id]!.ownerId != playerId)
            .toList();
        if (missing.length <= 2) {
          final chainCost =
              missing.fold(0, (sum, d) => sum + territories[d.id]!.troops) +
              missing.length +
              1 -
              bestSource;
          need = math.max(need, chainCost);
        }
      }
    }
    return math.max(0, need);
  }

  void aiReinforce() {
    final player = currentPlayer;
    final plan = _ensurePlan(announce: true);
    final cardsBefore = player.cards;
    final desiredPool =
        baseReinforcements + _desiredExtraTroops(plan, player.id);

    // Island bonuses: troops when the plan needs strength now or an
    // entrance is in danger; cards when safe, to spend at a decisive
    // moment later — as a person would bank them.
    final pending = List.of(pendingIslandBonusGroupIds)
      ..sort(
        (a, b) =>
            groupOf(b).reinforcementBonus
                .compareTo(groupOf(a).reinforcementBonus),
      );
    for (final groupId in pending) {
      var futureThreat = false;
      for (final entrance in _entrances[groupId]!) {
        // Enemy could reinforce next round before attacking.
        final enemyNextSend =
            _enemyMaxSend(territories, entrance) + baseReinforcements;
        if (enemyNextSend > territories[entrance]!.troops) {
          futureThreat = true;
        }
      }
      final needsTroops = reinforcementsRemaining < desiredPool || futureThreat;
      final takeCards = switch (difficulty) {
        Difficulty.easy => !needsTroops && _random.nextDouble() < 0.25,
        _ => !needsTroops,
      };
      chooseIslandBonus(
        groupId,
        takeCards ? BonusChoice.cards : BonusChoice.troops,
      );
    }

    // Spend previously banked cards only when they change an outcome:
    // reaching the strength to complete/break/defend this turn.
    if (cardsBefore > 0 && reinforcementsRemaining < desiredPool) {
      final shortfall = desiredPool - reinforcementsRemaining;
      final spend = math.min(cardsBefore, (shortfall / troopsPerCard).ceil());
      if (spend > 0) spendCards(spend);
    } else if (difficulty == Difficulty.easy &&
        cardsBefore >= 3 &&
        _random.nextDouble() < 0.4) {
      // Easy sometimes cashes in early without a decisive reason.
      spendCards(math.min(2, cardsBefore));
    }

    // Place troops where the marginal value is highest: the
    // objective's staging ground and threatened entrances first,
    // never idling in the safe interior. Large pools are placed in
    // small chunks so evaluation stays fast on a phone browser.
    while (reinforcementsRemaining > 0) {
      final chunk = reinforcementsRemaining > 16
          ? 3
          : reinforcementsRemaining > 8
          ? 2
          : 1;
      final owned = territoriesOf(player.id);
      if (owned.isEmpty) break;
      String target;
      if (difficulty == Difficulty.easy && _random.nextDouble() < 0.35) {
        final borders = owned.where((id) => isBorder(id)).toList();
        final pool = borders.isEmpty ? owned : borders;
        target = pool[_random.nextInt(pool.length)];
      } else {
        var bestScore = -double.infinity;
        target = owned.first;
        final noise = switch (difficulty) {
          Difficulty.easy => 3.0,
          Difficulty.medium => 0.4,
          Difficulty.hard => 0.1,
        };
        for (final id in owned) {
          territories[id]!.troops += chunk;
          var score = _evaluateBoard(territories, player.id, plan);
          territories[id]!.troops -= chunk;
          final border = isBorder(id);
          score += border ? 0.5 : -3.0;
          if (defOf(id).groupId == plan.groupId) score += 1.0;
          // Staging next to the objective territory.
          final stagesObjective = TerritoryGeometry.instance.adjacency[id]!.any(
            (n) =>
                territories[n]!.ownerId != player.id &&
                defOf(n).groupId == plan.groupId &&
                (plan.kind == _AiObjectiveKind.complete ||
                    plan.kind == _AiObjectiveKind.breakIsland),
          );
          if (stagesObjective) {
            score +=
                3.0 / (1 + math.max(0, territories[id]!.troops - 6) * 0.15);
          }
          if (_isEntrance(id) &&
              _completeIslandOwner(territories, defOf(id).groupId) ==
                  player.id) {
            score += 2.0;
          }
          score += _random.nextDouble() * noise;
          if (score > bestScore) {
            bestScore = score;
            target = id;
          }
        }
      }
      if (!placeReinforcement(target, chunk)) break;
    }
    if (phase == GamePhase.reinforce) finishReinforcing();
  }

  /// All legal winning attacks on [board] (half or full, as a human
  /// must choose), scored by the resulting position.
  List<_AiAttackCandidate> _attackCandidates(
    Map<String, TerritoryState> board,
    int playerId,
    _AiPlan plan, {
    required bool withLookahead,
    required List<int> nodeBudget,
  }) {
    final before = _evaluateBoard(board, playerId, plan);
    final leader = _leaderId(board, playerId);
    final candidates = <_AiAttackCandidate>[];

    for (final fromId in board.keys) {
      final from = board[fromId]!;
      if (from.ownerId != playerId || from.troops < 2) continue;
      final half = (from.troops ~/ 2).clamp(1, from.troops - 1);
      final full = from.troops - 1;
      for (final toId in TerritoryGeometry.instance.adjacency[fromId]!) {
        final to = board[toId]!;
        if (to.ownerId == playerId) continue;
        for (final send in {half, full}) {
          if (send <= to.troops) continue; // Never a suicidal attack.
          final after = _cloneBoard(board);
          final remaining = send - to.troops;
          after[fromId]!.troops -= send;
          after[toId]!
            ..ownerId = playerId
            ..troops = remaining;

          var score = _evaluateBoard(after, playerId, plan) - before;
          final targetGroup = defOf(toId).groupId;
          final bonus = groupOf(targetGroup).reinforcementBonus;
          final completesIsland =
              _completeIslandOwner(after, targetGroup) == playerId &&
              _completeIslandOwner(board, targetGroup) != playerId;
          final breaksIsland =
              _completeIslandOwner(board, targetGroup) == to.ownerId &&
              _completeIslandOwner(after, targetGroup) != to.ownerId;
          // Easy undervalues the long-term swing of island income
          // and does not single out the leader; hard prices both in.
          final strategicWeight = switch (difficulty) {
            Difficulty.easy => 0.0,
            Difficulty.medium => 1.0,
            Difficulty.hard => 1.0,
          };
          if (completesIsland) score += bonus * 1.2 * strategicWeight;
          if (breaksIsland) score += bonus * 1.4 * strategicWeight;
          if (plan.groupId == targetGroup &&
              (plan.kind == _AiObjectiveKind.complete ||
                  plan.kind == _AiObjectiveKind.breakIsland)) {
            score += 6 * strategicWeight;
          }
          if (to.ownerId == leader && difficulty != Difficulty.easy) {
            score += math.min(12.0, _incomeOf(board, to.ownerId) * 0.7);
          }
          final targetOwnerCount = board.values
              .where((s) => s.ownerId == to.ownerId)
              .length;
          if (targetOwnerCount == 1) score += 60; // Elimination.
          // Preserve the army: a bare 1-troop capture that is not
          // strategic, or stripping a complete island's entrance,
          // is how humans throw games away.
          final strategic =
              completesIsland || breaksIsland || targetOwnerCount == 1;
          if (remaining == 1 && !strategic) score -= 4;
          if (remaining >= 4) score += 1;
          if (_isEntrance(fromId) &&
              _completeIslandOwner(board, defOf(fromId).groupId) == playerId &&
              after[fromId]!.troops <= _enemyMaxSend(after, fromId)) {
            score -= groupOf(defOf(fromId).groupId).reinforcementBonus * 0.8;
          }
          if (send == full && half > to.troops) score -= 1.2;
          if (withLookahead) {
            score += 0.55 * _followUpValue(after, playerId, plan, nodeBudget);
          }
          candidates.add(
            _AiAttackCandidate(
              fromId: fromId,
              toId: toId,
              send: send,
              score: score,
            ),
          );
        }
      }
    }
    candidates.sort((a, b) => b.score.compareTo(a.score));
    return candidates;
  }

  /// Value of the best attack sequence continuing from [board]:
  /// medium looks one capture ahead, hard searches a short chain
  /// (complete the island, then hold its entrances) within a fixed
  /// node budget so the turn never stalls.
  double _followUpValue(
    Map<String, TerritoryState> board,
    int playerId,
    _AiPlan plan,
    List<int> nodeBudget,
  ) {
    final depth = switch (difficulty) {
      Difficulty.easy => 0,
      Difficulty.medium => 1,
      Difficulty.hard => 3,
    };
    if (depth == 0) return 0;
    return _searchFollowUps(board, playerId, plan, depth, nodeBudget);
  }

  double _searchFollowUps(
    Map<String, TerritoryState> board,
    int playerId,
    _AiPlan plan,
    int depth,
    List<int> nodeBudget,
  ) {
    if (depth == 0 || nodeBudget[0] <= 0) return 0;
    final candidates = _attackCandidates(
      board,
      playerId,
      plan,
      withLookahead: false,
      nodeBudget: nodeBudget,
    );
    var best = 0.0;
    final branchLimit = difficulty == Difficulty.hard ? 5 : 4;
    for (final candidate in candidates.take(branchLimit)) {
      if (nodeBudget[0]-- <= 0) break;
      if (candidate.score <= 0) continue;
      final after = _cloneBoard(board);
      final defenders = after[candidate.toId]!.troops;
      after[candidate.fromId]!.troops -= candidate.send;
      after[candidate.toId]!
        ..ownerId = playerId
        ..troops = candidate.send - defenders;
      final value =
          candidate.score +
          0.55 * _searchFollowUps(after, playerId, plan, depth - 1, nodeBudget);
      best = math.max(best, value);
    }
    return best;
  }

  /// Performs one AI attack chosen by the turn plan, or returns null
  /// when stopping is the better human decision.
  AttackResult? aiAttackOnce(int attacksSoFar) {
    final maxAttacks = switch (difficulty) {
      Difficulty.easy => 4,
      Difficulty.medium => 10,
      Difficulty.hard => 16,
    };
    if (attacksSoFar >= maxAttacks || phase != GamePhase.attack) return null;
    final plan = _ensurePlan();
    final nodeBudget = [
      switch (difficulty) {
        Difficulty.easy => 0,
        Difficulty.medium => 80,
        Difficulty.hard => 260,
      },
    ];
    final candidates = _attackCandidates(
      territories,
      currentPlayer.id,
      plan,
      withLookahead: difficulty != Difficulty.easy,
      nodeBudget: nodeBudget,
    );
    if (candidates.isEmpty) return null;

    final noise = switch (difficulty) {
      Difficulty.easy => 8.0,
      Difficulty.medium => 1.5,
      Difficulty.hard => 0.25,
    };
    _AiAttackCandidate? best;
    var bestScore = -double.infinity;
    // Easy sometimes fixates on a tempting weak target instead of
    // the best move; hard almost never does.
    final considered = difficulty == Difficulty.easy
        ? candidates.take(6)
        : candidates;
    for (final candidate in considered) {
      final judged = candidate.score + _random.nextDouble() * noise;
      if (judged > bestScore) {
        bestScore = judged;
        best = candidate;
      }
    }
    final threshold = switch (difficulty) {
      Difficulty.easy => -2.0,
      Difficulty.medium => 0.5,
      Difficulty.hard => 0.8,
    };
    if (best == null || bestScore < threshold) return null;
    return attack(best.fromId, best.toId, best.send);
  }

  /// AI fortification under exactly the human rule: any destination
  /// reachable through its own connected territories. Moves spare
  /// troops from the safe interior to threatened entrances/borders
  /// or the objective's staging ground; returns the move with its
  /// owned path so the UI can animate the route.
  FortifyResult? aiFortify() {
    if (phase == GamePhase.attack) finishAttacking();
    if (phase != GamePhase.fortify) return null;
    if (difficulty == Difficulty.easy && _random.nextDouble() < 0.35) {
      return null; // Easy sometimes forgets to consolidate.
    }
    final player = currentPlayer;
    final plan = _ensurePlan();

    // Connected components of own territory (the fortify rule).
    final componentOf = <String, int>{};
    var componentCount = 0;
    for (final id in territoriesOf(player.id)) {
      if (componentOf.containsKey(id)) continue;
      final queue = [id];
      componentOf[id] = componentCount;
      while (queue.isNotEmpty) {
        final current = queue.removeLast();
        for (final n in TerritoryGeometry.instance.adjacency[current]!) {
          if (territories[n]!.ownerId == player.id &&
              !componentOf.containsKey(n)) {
            componentOf[n] = componentCount;
            queue.add(n);
          }
        }
      }
      componentCount++;
    }

    final before = _evaluateBoard(territories, player.id, plan);
    String? bestFrom;
    String? bestTo;
    var bestCount = 0;
    var bestScore = -double.infinity;
    final noise = switch (difficulty) {
      Difficulty.easy => 6.0,
      Difficulty.medium => 1.0,
      Difficulty.hard => 0.2,
    };

    for (final fromId in territoriesOf(player.id)) {
      final from = territories[fromId]!;
      if (from.troops < 2) continue;
      for (final toId in territoriesOf(player.id)) {
        if (toId == fromId || componentOf[toId] != componentOf[fromId]) {
          continue;
        }
        final to = territories[toId]!;
        final destBorder = isBorder(toId);
        final destObjective =
            defOf(toId).groupId == plan.groupId &&
            TerritoryGeometry.instance.adjacency[toId]!.any(
              (n) => territories[n]!.ownerId != player.id,
            );
        if (!destBorder && !destObjective) continue;
        final safeNeed = _enemyMaxSend(territories, toId) + 1 - to.troops;
        final counts = <int>{
          from.troops - 1,
          ((from.troops - 1) / 2).ceil(),
          if (safeNeed > 0) safeNeed,
          if (destObjective) math.max(1, 8 - to.troops),
        }.where((c) => c >= 1 && c <= from.troops - 1);
        for (final count in counts) {
          final after = _cloneBoard(territories);
          after[fromId]!.troops -= count;
          after[toId]!.troops += count;
          var score = _evaluateBoard(after, player.id, plan) - before;
          if (_isEntrance(toId) &&
              _completeIslandOwner(territories, defOf(toId).groupId) ==
                  player.id) {
            score += 4;
          }
          if (safeNeed > 0) score += math.min(count, safeNeed) * 1.5;
          if (destObjective) score += 4;
          if (!isBorder(fromId)) score += 3;
          if (isBorder(fromId)) score -= 3;
          if (_isEntrance(fromId) &&
              _completeIslandOwner(territories, defOf(fromId).groupId) ==
                  player.id &&
              after[fromId]!.troops <= _enemyMaxSend(after, fromId)) {
            score -= 6;
          }
          score += _random.nextDouble() * noise;
          if (score > bestScore) {
            bestScore = score;
            bestFrom = fromId;
            bestTo = toId;
            bestCount = count;
          }
        }
      }
    }

    final threshold = switch (difficulty) {
      Difficulty.easy => 2.0,
      Difficulty.medium => 1.0,
      Difficulty.hard => 0.5,
    };
    if (bestFrom == null || bestTo == null || bestScore < threshold) {
      return null;
    }
    if (!fortify(bestFrom, bestTo, bestCount)) return null;
    return lastFortifyResult;
  }

  void aiFortifyAndEnd() {
    aiFortify();
    endTurn();
  }

  // --- Persistence ---------------------------------------------------------

  Map<String, dynamic> toJson() => {
    'version': 6,
    'mapVersion': 8,
    'players': players.map((p) => p.toJson()).toList(),
    'territories': {
      for (final e in territories.entries) e.key: e.value.toJson(),
    },
    'difficulty': difficulty.name,
    'currentPlayerIndex': currentPlayerIndex,
    'turnNumber': turnNumber,
    'phase': phase.name,
    'reinforcementsRemaining': reinforcementsRemaining,
    'pendingIslandBonusGroupIds': pendingIslandBonusGroupIds,
    'pendingMoveFromId': pendingMoveFromId,
    'pendingMoveToId': pendingMoveToId,
    'pendingMoveMin': pendingMoveMin,
    'winnerId': winnerId,
    'humanEliminated': humanEliminated,
    'humanCaptures': humanCaptures,
    'log': log,
    'aiPlanKind': _aiPlan?.kind.name,
    'aiPlanGroupId': _aiPlan?.groupId,
    'aiPlanTargetPlayerId': _aiPlan?.targetPlayerId,
    'aiPlanDescriptionAr': _aiPlan?.descriptionAr,
    'aiPlanPlayerId': _aiPlanPlayerId,
    'aiPlanTurn': _aiPlanTurn,
  };

  factory GameEngine.fromJson(
    Map<String, dynamic> json, {
    math.Random? random,
  }) {
    // Reject saves from older maps (different layout/rules) so the
    // caller starts fresh instead of resuming a broken game.
    final savedTerritories = (json['territories'] as Map<String, dynamic>).keys
        .toSet();
    final currentIds = territoryDefs.map((d) => d.id).toSet();
    if (json['mapVersion'] != 8 ||
        savedTerritories.length != currentIds.length ||
        !savedTerritories.containsAll(currentIds)) {
      throw const FormatException('Incompatible saved game (old map)');
    }
    final engine = GameEngine._(
      players: (json['players'] as List)
          .map((p) => Player.fromJson(p as Map<String, dynamic>))
          .toList(),
      territories: {
        for (final e in (json['territories'] as Map<String, dynamic>).entries)
          e.key: TerritoryState.fromJson(e.value as Map<String, dynamic>),
      },
      difficulty: Difficulty.values.byName(json['difficulty'] as String),
      random: random ?? math.Random(),
    );
    engine.currentPlayerIndex = json['currentPlayerIndex'] as int;
    engine.turnNumber = json['turnNumber'] as int;
    engine.phase = GamePhase.values.byName(json['phase'] as String);
    engine.reinforcementsRemaining = json['reinforcementsRemaining'] as int;
    engine.pendingIslandBonusGroupIds.addAll(
      (json['pendingIslandBonusGroupIds'] as List? ?? []).cast<String>(),
    );
    engine.pendingMoveFromId = null;
    engine.pendingMoveToId = null;
    engine.pendingMoveMin = json['pendingMoveMin'] as int? ?? 1;
    engine.winnerId = json['winnerId'] as int?;
    engine.humanEliminated = json['humanEliminated'] as bool? ?? false;
    engine.humanCaptures = json['humanCaptures'] as int? ?? 0;
    engine.log.addAll((json['log'] as List? ?? []).cast<String>());
    final planKind = json['aiPlanKind'] as String?;
    final planGroup = json['aiPlanGroupId'] as String?;
    if (planKind != null && planGroup != null) {
      engine._aiPlan = _AiPlan(
        kind: _AiObjectiveKind.values.byName(planKind),
        groupId: planGroup,
        targetPlayerId: json['aiPlanTargetPlayerId'] as int?,
        descriptionAr: json['aiPlanDescriptionAr'] as String? ?? '',
      );
      engine._aiPlanPlayerId = json['aiPlanPlayerId'] as int?;
      engine._aiPlanTurn = json['aiPlanTurn'] as int?;
    }
    return engine;
  }
}
