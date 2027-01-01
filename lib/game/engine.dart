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
    required this.attackerDice,
    required this.defenderDice,
    required this.attackerLosses,
    required this.defenderLosses,
    required this.captured,
  });

  final String fromId;
  final String toId;
  final List<int> attackerDice;
  final List<int> defenderDice;
  final int attackerLosses;
  final int defenderLosses;
  final bool captured;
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

  /// Territory just captured, waiting for the bonus choice (troops/cards).
  String? pendingBonusTerritoryId;

  /// After the bonus choice, troops must move from [pendingMoveFromId]
  /// into the captured territory.
  String? pendingMoveFromId;
  String? pendingMoveToId;
  int pendingMoveMin = 1;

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

  /// Cards granted when choosing the card option for a capture bonus.
  /// Delayed and flexible, so worth slightly more than the raw bonus:
  /// Riyadh (+10) -> 4 cards (12 troops later), Diriyah (+3) -> 1 card.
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

    const startingTroops = {
      2: 32,
      3: 28,
      4: 25,
      5: 22,
      6: 20,
      7: 18,
      8: 16,
      9: 15,
      10: 14,
    };
    for (final player in players) {
      final owned = ids
          .where((id) => territories[id]!.ownerId == player.id)
          .toList();
      var extra = (startingTroops[players.length] ?? 14) - owned.length;
      while (extra > 0) {
        territories[owned[rng.nextInt(owned.length)]]!.troops++;
        extra--;
      }
    }

    final engine = GameEngine._(
      players: players,
      territories: territories,
      difficulty: difficulty,
      random: rng,
    );
    engine._addLog('بدأت اللعبة على خريطة السعودية. دورك أولًا!');
    engine._beginTurn();
    return engine;
  }

  Player get currentPlayer => players[currentPlayerIndex];
  bool get isHumanTurn => currentPlayer.isHuman && phase != GamePhase.finished;
  bool get hasPendingCapture =>
      pendingBonusTerritoryId != null || pendingMoveToId != null;

  TerritoryDef defOf(String id) => territoryDefs.firstWhere((d) => d.id == id);

  List<String> territoriesOf(int playerId) => territories.entries
      .where((e) => e.value.ownerId == playerId)
      .map((e) => e.key)
      .toList();

  bool isAlive(int playerId) => territoriesOf(playerId).isNotEmpty;

  int reinforcementsFor(int playerId) =>
      math.max(3, territoriesOf(playerId).length ~/ 3);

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
    reinforcementsRemaining = reinforcementsFor(currentPlayer.id);
    _addLog(
      'دور ${currentPlayer.name}: +$reinforcementsRemaining تعزيزات '
      '(${territoriesOf(currentPlayer.id).length} إقليمًا).',
    );
  }

  // --- Reinforce phase -----------------------------------------------------

  /// Spends [count] of the current player's cards for troops to place.
  bool spendCards(int count) {
    if (phase != GamePhase.reinforce || count <= 0) return false;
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
    if (phase != GamePhase.reinforce) return false;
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
    if (phase == GamePhase.reinforce) {
      reinforcementsRemaining = 0;
      phase = GamePhase.attack;
    }
  }

  // --- Attack phase --------------------------------------------------------

  bool canAttack(String fromId, String toId) {
    if (phase != GamePhase.attack || hasPendingCapture) return false;
    final from = territories[fromId];
    final to = territories[toId];
    if (from == null || to == null) return false;
    return from.ownerId == currentPlayer.id &&
        to.ownerId != currentPlayer.id &&
        from.troops >= 2 &&
        TerritoryGeometry.instance.areAdjacent(fromId, toId);
  }

  int maxAttackDice(String fromId) =>
      math.min(3, territories[fromId]!.troops - 1);

  AttackResult? attack(String fromId, String toId, int diceCount) {
    if (!canAttack(fromId, toId)) return null;
    final from = territories[fromId]!;
    final to = territories[toId]!;
    final attackerCount = math.min(diceCount, maxAttackDice(fromId));
    if (attackerCount < 1) return null;
    final defenderCount = math.min(2, to.troops);

    final attackerDice = List<int>.generate(
      attackerCount,
      (_) => _random.nextInt(6) + 1,
    )..sort((a, b) => b.compareTo(a));
    final defenderDice = List<int>.generate(
      defenderCount,
      (_) => _random.nextInt(6) + 1,
    )..sort((a, b) => b.compareTo(a));

    var attackerLosses = 0;
    var defenderLosses = 0;
    for (var i = 0; i < math.min(attackerCount, defenderCount); i++) {
      if (attackerDice[i] > defenderDice[i]) {
        defenderLosses++;
      } else {
        attackerLosses++; // Ties go to the defender.
      }
    }
    from.troops -= attackerLosses;
    to.troops -= defenderLosses;

    final captured = to.troops <= 0;
    if (captured) {
      final previousOwner = to.ownerId;
      to.ownerId = currentPlayer.id;
      to.troops = 0; // Filled by bonus troops and/or the move-in.
      pendingBonusTerritoryId = toId;
      pendingMoveFromId = fromId;
      pendingMoveToId = toId;
      pendingMoveMin = math.min(attackerCount, from.troops - 1).clamp(1, 99);
      if (currentPlayer.isHuman) humanCaptures++;
      _addLog(
        '${currentPlayer.name} احتل ${defOf(toId).nameAr} '
        '(مكافأة +${defOf(toId).captureBonus})!',
      );
      if (!isAlive(previousOwner)) {
        _addLog('خرج ${players[previousOwner].name} من اللعبة.');
        if (players[previousOwner].isHuman) humanEliminated = true;
      }
    } else {
      _addLog(
        '${currentPlayer.name} هاجم ${defOf(toId).nameAr} من '
        '${defOf(fromId).nameAr}: خسر $attackerLosses مقابل $defenderLosses.',
      );
    }
    return AttackResult(
      fromId: fromId,
      toId: toId,
      attackerDice: attackerDice,
      defenderDice: defenderDice,
      attackerLosses: attackerLosses,
      defenderLosses: defenderLosses,
      captured: captured,
    );
  }

  /// Resolves the one-time capture bonus. Granted on every capture,
  /// including re-capturing a territory that was lost earlier.
  bool chooseCaptureBonus(BonusChoice choice) {
    final territoryId = pendingBonusTerritoryId;
    if (territoryId == null) return false;
    final bonus = defOf(territoryId).captureBonus;
    if (choice == BonusChoice.troops) {
      territories[territoryId]!.troops += bonus;
      _addLog(
        '${currentPlayer.name} أخذ مكافأة ${defOf(territoryId).nameAr}: '
        '+$bonus جنود فيها.',
      );
    } else {
      final cards = cardsForBonus(bonus);
      currentPlayer.cards += cards;
      _addLog(
        '${currentPlayer.name} أخذ مكافأة ${defOf(territoryId).nameAr}: '
        '$cards بطاقة تعزيز (كل بطاقة = $troopsPerCard جنود لاحقًا).',
      );
    }
    pendingBonusTerritoryId = null;
    return true;
  }

  int get pendingMoveMax {
    final fromId = pendingMoveFromId;
    if (fromId == null) return 0;
    return territories[fromId]!.troops - 1;
  }

  bool moveAfterCapture(int count) {
    final fromId = pendingMoveFromId;
    final toId = pendingMoveToId;
    if (fromId == null || toId == null || pendingBonusTerritoryId != null) {
      return false;
    }
    if (count < pendingMoveMin || count > pendingMoveMax) return false;
    territories[fromId]!.troops -= count;
    territories[toId]!.troops += count;
    pendingMoveFromId = null;
    pendingMoveToId = null;
    _checkGameEnd();
    return true;
  }

  void finishAttacking() {
    if (phase == GamePhase.attack && !hasPendingCapture) {
      phase = GamePhase.fortify;
    }
  }

  // --- Fortify phase -------------------------------------------------------

  /// True if [toId] is reachable from [fromId] through own territories.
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
    final visited = <String>{fromId};
    final queue = <String>[fromId];
    while (queue.isNotEmpty) {
      final current = queue.removeLast();
      if (current == toId) return true;
      for (final neighbor in TerritoryGeometry.instance.adjacency[current]!) {
        if (territories[neighbor]!.ownerId == currentPlayer.id &&
            visited.add(neighbor)) {
          queue.add(neighbor);
        }
      }
    }
    return false;
  }

  bool fortify(String fromId, String toId, int count) {
    if (!canFortify(fromId, toId)) return false;
    if (count < 1 || count > territories[fromId]!.troops - 1) return false;
    territories[fromId]!.troops -= count;
    territories[toId]!.troops += count;
    _addLog('${currentPlayer.name} نقل $count جنود إلى ${defOf(toId).nameAr}.');
    return true;
  }

  void endTurn() {
    if (phase == GamePhase.finished || hasPendingCapture) return;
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

  void aiReinforce() {
    final player = currentPlayer;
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
              defOf(id).captureBonus * 0.6 -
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

  /// Performs one AI attack (including bonus choice and move-in).
  /// Returns false when the AI decides to stop attacking.
  bool aiAttackOnce(int attacksSoFar) {
    final maxAttacks = switch (difficulty) {
      Difficulty.easy => 3,
      Difficulty.medium => 8,
      Difficulty.hard => 14,
    };
    if (attacksSoFar >= maxAttacks) return false;

    String? bestFrom;
    String? bestTo;
    var bestScore = -999.0;
    for (final fromId in territoriesOf(currentPlayer.id)) {
      final from = territories[fromId]!;
      if (from.troops < 2) continue;
      for (final toId in TerritoryGeometry.instance.adjacency[fromId]!) {
        final to = territories[toId]!;
        if (to.ownerId == currentPlayer.id) continue;
        final advantage = from.troops - to.troops;
        final threshold = switch (difficulty) {
          Difficulty.easy => 2,
          Difficulty.medium => 1,
          Difficulty.hard => 0,
        };
        if (advantage < threshold &&
            !(difficulty == Difficulty.hard &&
                defOf(toId).captureBonus >= 6 &&
                advantage >= -1)) {
          continue;
        }
        var score =
            advantage * 2.0 +
            defOf(toId).captureBonus * 1.2 -
            to.troops * 0.5 +
            _random.nextDouble() * (difficulty == Difficulty.easy ? 6 : 2);
        if (score > bestScore) {
          bestScore = score;
          bestFrom = fromId;
          bestTo = toId;
        }
      }
    }
    if (bestFrom == null || bestTo == null) return false;

    final result = attack(bestFrom, bestTo, maxAttackDice(bestFrom));
    if (result == null) return false;
    if (result.captured) {
      final bonus = defOf(bestTo).captureBonus;
      // Take cards for big bonuses when the new territory is not in
      // immediate danger; otherwise take the troops on the spot.
      final enemyAround = TerritoryGeometry.instance.adjacency[bestTo]!
          .where((n) => territories[n]!.ownerId != currentPlayer.id)
          .fold(0, (sum, n) => sum + territories[n]!.troops);
      final takeCards =
          bonus >= 6 && enemyAround <= 6 && difficulty != Difficulty.easy;
      chooseCaptureBonus(takeCards ? BonusChoice.cards : BonusChoice.troops);
      final move = math
          .max(pendingMoveMin, (pendingMoveMax * 2) ~/ 3)
          .clamp(pendingMoveMin, math.max(pendingMoveMin, pendingMoveMax));
      moveAfterCapture(move.toInt());
    }
    return phase != GamePhase.finished;
  }

  void aiFortifyAndEnd() {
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
      }
    }
    endTurn();
  }

  // --- Persistence ---------------------------------------------------------

  Map<String, dynamic> toJson() => {
    'players': players.map((p) => p.toJson()).toList(),
    'territories': {
      for (final e in territories.entries) e.key: e.value.toJson(),
    },
    'difficulty': difficulty.name,
    'currentPlayerIndex': currentPlayerIndex,
    'turnNumber': turnNumber,
    'phase': phase.name,
    'reinforcementsRemaining': reinforcementsRemaining,
    'pendingBonusTerritoryId': pendingBonusTerritoryId,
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
    engine.pendingBonusTerritoryId = json['pendingBonusTerritoryId'] as String?;
    engine.pendingMoveFromId = json['pendingMoveFromId'] as String?;
    engine.pendingMoveToId = json['pendingMoveToId'] as String?;
    engine.pendingMoveMin = json['pendingMoveMin'] as int? ?? 1;
    engine.winnerId = json['winnerId'] as int?;
    engine.humanEliminated = json['humanEliminated'] as bool? ?? false;
    engine.humanCaptures = json['humanCaptures'] as int? ?? 0;
    engine.log.addAll((json['log'] as List? ?? []).cast<String>());
    return engine;
  }
}
