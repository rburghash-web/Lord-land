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

  /// Value of attacking [toId] for [playerId] under island income:
  /// completing an island is worth its whole per-round bonus, and
  /// near-complete islands are worth pressing toward.
  double _islandAttackValue(String toId, int playerId) {
    final group = groupOf(defOf(toId).groupId);
    final missing = territoryDefs
        .where((d) => d.groupId == group.id)
        .where((d) => territories[d.id]!.ownerId != playerId)
        .length;
    if (missing == 1) return group.reinforcementBonus * 3.0;
    if (missing == 2) return group.reinforcementBonus * 1.2;
    if (missing == 3) return group.reinforcementBonus * 0.5;
    return 0;
  }

  /// Value of reinforcing [id]: defending a complete island's
  /// entrances protects its per-round bonus.
  double _islandDefenseValue(String id, int playerId) {
    final group = groupOf(defOf(id).groupId);
    if (!ownsWholeIsland(playerId, group.id)) return 0;
    final isEntrance = TerritoryGeometry.instance.adjacency[id]!.any(
      (n) => defOf(n).groupId != group.id,
    );
    return isEntrance ? group.reinforcementBonus * 0.8 : 0;
  }

  void aiReinforce() {
    final player = currentPlayer;
    // Island bonuses first: take cards only when the island is not
    // in immediate danger and the AI is strong enough to wait;
    // otherwise take the troops now to defend/attack.
    for (final groupId in List.of(pendingIslandBonusGroupIds)) {
      final group = groupOf(groupId);
      final entryThreat = territoryDefs
          .where((d) => d.groupId == groupId)
          .expand((d) => TerritoryGeometry.instance.adjacency[d.id]!)
          .where((n) => territories[n]!.ownerId != player.id)
          .fold(0, (sum, n) => sum + territories[n]!.troops);
      final takeCards =
          difficulty != Difficulty.easy &&
          group.reinforcementBonus >= 10 &&
          entryThreat <= 8;
      chooseIslandBonus(
        groupId,
        takeCards ? BonusChoice.cards : BonusChoice.troops,
      );
    }
    final spendThreshold = difficulty == Difficulty.easy ? 3 : 1;
    if (player.cards >= spendThreshold) {
      spendCards(
        difficulty == Difficulty.easy
            ? math.min(2, player.cards)
            : player.cards,
      );
    }
    while (reinforcementsRemaining > 0) {
      final owned = territoriesOf(player.id);
      String target;
      if (difficulty == Difficulty.easy || _random.nextDouble() < 0.2) {
        target = owned[_random.nextInt(owned.length)];
      } else {
        // Reinforce the border facing the strongest enemy, preferring
        // valuable territories and good launching points.
        var bestScore = -1.0;
        target = owned.first;
        for (final id in owned) {
          var enemyTroops = 0;
          var weakestNeighbor = 99;
          for (final n in TerritoryGeometry.instance.adjacency[id]!) {
            if (territories[n]!.ownerId != player.id) {
              enemyTroops += territories[n]!.troops;
              weakestNeighbor = math.min(
                weakestNeighbor,
                territories[n]!.troops,
              );
            }
          }
          if (enemyTroops == 0) continue;
          final score =
              enemyTroops * 1.0 +
              _islandDefenseValue(id, player.id) -
              territories[id]!.troops * 0.8 +
              (weakestNeighbor <= 2 ? 3 : 0);
          if (score > bestScore) {
            bestScore = score;
            target = id;
          }
        }
      }
      final chunk = difficulty == Difficulty.easy
          ? 1
          : math.min(reinforcementsRemaining, 3);
      placeReinforcement(target, chunk);
    }
  }

  /// Performs one AI attack. Capturing grants nothing by itself;
  /// income comes only from whole islands at the next round.
  /// Returns the attack result for animation, or null when the AI
  /// decides to stop attacking. Combat is deterministic, so the AI only
  /// attacks when it can actually win, with a safety margin by difficulty.
  AttackResult? aiAttackOnce(int attacksSoFar) {
    final maxAttacks = switch (difficulty) {
      Difficulty.easy => 3,
      Difficulty.medium => 8,
      Difficulty.hard => 14,
    };
    if (attacksSoFar >= maxAttacks) return null;

    String? bestFrom;
    String? bestTo;
    var bestSend = 0;
    var bestScore = -999.0;
    for (final fromId in territoriesOf(currentPlayer.id)) {
      final from = territories[fromId]!;
      if (from.troops < 2) continue;
      for (final toId in TerritoryGeometry.instance.adjacency[fromId]!) {
        final to = territories[toId]!;
        if (to.ownerId == currentPlayer.id) continue;
        // Prefer winning with half the troops; fall back to all of them.
        final half = halfAttackCount(fromId);
        final full = fullAttackCount(fromId);
        final int send;
        if (half > to.troops) {
          send = half;
        } else if (full > to.troops) {
          send = full;
        } else {
          continue; // Cannot win this fight; do not throw troops away.
        }
        final remaining = send - to.troops;
        final margin = switch (difficulty) {
          Difficulty.easy => 2,
          Difficulty.medium => 1,
          Difficulty.hard => 0,
        };
        final islandValue = _islandAttackValue(toId, currentPlayer.id);
        if (remaining <= margin &&
            !(difficulty == Difficulty.hard && islandValue >= 20)) {
          continue;
        }
        var score =
            islandValue +
            remaining * 1.0 -
            (send == full ? 2.0 : 0.0) +
            _random.nextDouble() * (difficulty == Difficulty.easy ? 8 : 2);
        if (score > bestScore) {
          bestScore = score;
          bestFrom = fromId;
          bestTo = toId;
          bestSend = send;
        }
      }
    }
    if (bestFrom == null || bestTo == null) return null;

    return attack(bestFrom, bestTo, bestSend);
  }

  /// AI fortification under exactly the human rule: any destination
  /// reachable through its own connected territories. Returns the
  /// move (with its owned path) so the UI can animate the route,
  /// instead of troops silently teleporting across the map.
  FortifyResult? aiFortify() {
    if (phase == GamePhase.attack) finishAttacking();
    if (phase == GamePhase.fortify && difficulty != Difficulty.easy) {
      // Move spare troops from interior territories to the weakest border.
      String? bestFrom;
      String? bestTo;
      var bestNeed = 0;
      for (final fromId in territoriesOf(currentPlayer.id)) {
        if (territories[fromId]!.troops < 3 || isBorder(fromId)) continue;
        for (final toId in territoriesOf(currentPlayer.id)) {
          if (!isBorder(toId) || !canFortify(fromId, toId)) continue;
          final enemy = TerritoryGeometry.instance.adjacency[toId]!
              .where((n) => territories[n]!.ownerId != currentPlayer.id)
              .fold(0, (sum, n) => sum + territories[n]!.troops);
          final need = enemy - territories[toId]!.troops;
          if (need > bestNeed) {
            bestNeed = need;
            bestFrom = fromId;
            bestTo = toId;
          }
        }
      }
      if (bestFrom != null && bestTo != null) {
        fortify(bestFrom, bestTo, territories[bestFrom]!.troops - 1);
        return lastFortifyResult;
      }
    }
    return null;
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
    return engine;
  }
}
