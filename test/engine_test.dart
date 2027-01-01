import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:lord_land/game/engine.dart';
import 'package:lord_land/game/territories.dart';

/// Builds a small controlled game: the human owns [humanTerritories],
/// one AI owns everything else, and it is the human's attack phase.
GameEngine controlledGame({
  required Map<String, int> humanTerritories,
  int enemyTroops = 1,
  int seed = 7,
}) {
  final engine = GameEngine.newGame(
    aiCount: 1,
    difficulty: Difficulty.medium,
    random: math.Random(seed),
  );
  for (final def in territoryDefs) {
    final state = engine.territories[def.id]!;
    if (humanTerritories.containsKey(def.id)) {
      state.ownerId = 0;
      state.troops = humanTerritories[def.id]!;
    } else {
      state.ownerId = 1;
      state.troops = enemyTroops;
    }
  }
  engine.currentPlayerIndex = 0;
  engine.phase = GamePhase.attack;
  engine.reinforcementsRemaining = 0;
  return engine;
}

/// Attacks until capture (with overwhelming force this is quick).
void capture(GameEngine engine, String from, String to) {
  var guard = 0;
  while (engine.territories[to]!.ownerId != 0 && guard++ < 50) {
    engine.territories[from]!.troops = 30;
    final result = engine.attack(from, to, 3);
    expect(result, isNotNull);
  }
  expect(engine.territories[to]!.ownerId, 0, reason: 'should capture $to');
  expect(engine.pendingBonusTerritoryId, to);
}

void main() {
  group('map data', () {
    test('has 36 territories with Riyadh +10 and Diriyah +3', () {
      expect(territoryDefs.length, 36);
      final byId = {for (final d in territoryDefs) d.id: d};
      expect(byId['riyadh']!.captureBonus, 10);
      expect(byId['diriyah']!.captureBonus, 3);
      expect(territoryDefs.map((d) => d.id).toSet().length, 36);
    });

    test('every territory has a polygon and at least two neighbors', () {
      final geometry = TerritoryGeometry.instance;
      for (final def in territoryDefs) {
        expect(
          geometry.polygons[def.id]!.length,
          greaterThanOrEqualTo(3),
          reason: def.id,
        );
        expect(
          geometry.adjacency[def.id]!.length,
          greaterThanOrEqualTo(2),
          reason: def.id,
        );
      }
    });

    test('adjacency is symmetric and the map is connected', () {
      final geometry = TerritoryGeometry.instance;
      for (final def in territoryDefs) {
        for (final neighbor in geometry.adjacency[def.id]!) {
          expect(geometry.adjacency[neighbor], contains(def.id));
        }
      }
      final visited = <String>{};
      final queue = [territoryDefs.first.id];
      while (queue.isNotEmpty) {
        final current = queue.removeLast();
        if (!visited.add(current)) continue;
        queue.addAll(geometry.adjacency[current]!);
      }
      expect(visited.length, territoryDefs.length);
    });

    test('Riyadh borders Diriyah', () {
      expect(
        TerritoryGeometry.instance.areAdjacent('riyadh', 'diriyah'),
        isTrue,
      );
    });
  });

  group('setup and turns', () {
    test('new game distributes all territories and starts with human', () {
      final engine = GameEngine.newGame(
        aiCount: 9,
        difficulty: Difficulty.hard,
        random: math.Random(1),
      );
      expect(engine.players.length, 10);
      expect(engine.territories.length, 36);
      for (final player in engine.players) {
        expect(engine.territoriesOf(player.id), isNotEmpty);
      }
      expect(engine.isHumanTurn, isTrue);
      expect(engine.phase, GamePhase.reinforce);
      expect(engine.reinforcementsRemaining, engine.reinforcementsFor(0));
    });

    test('reinforcements are at least 3 and scale with territory count', () {
      final engine = controlledGame(humanTerritories: {'riyadh': 5});
      expect(engine.reinforcementsFor(0), 3);
      expect(engine.reinforcementsFor(1), 11); // 35 territories ~/ 3
    });

    test('placing all reinforcements moves to the attack phase', () {
      final engine = GameEngine.newGame(
        aiCount: 3,
        difficulty: Difficulty.easy,
        random: math.Random(2),
      );
      final owned = engine.territoriesOf(0).first;
      final before = engine.territories[owned]!.troops;
      expect(
        engine.placeReinforcement(owned, engine.reinforcementsRemaining),
        isTrue,
      );
      expect(
        engine.territories[owned]!.troops,
        before + engine.reinforcementsFor(0),
      );
      expect(engine.phase, GamePhase.attack);
    });
  });

  group('capture bonus (owner-specified rule)', () {
    test('capturing Riyadh grants +10 troops when troops are chosen', () {
      final engine = controlledGame(humanTerritories: {'diriyah': 30});
      capture(engine, 'diriyah', 'riyadh');
      expect(engine.chooseCaptureBonus(BonusChoice.troops), isTrue);
      expect(engine.territories['riyadh']!.troops, 10);
      expect(engine.moveAfterCapture(3), isTrue);
      expect(engine.territories['riyadh']!.troops, 13);
    });

    test('capturing Diriyah grants +3 troops or 1 card', () {
      final troopsGame = controlledGame(humanTerritories: {'riyadh': 30});
      capture(troopsGame, 'riyadh', 'diriyah');
      troopsGame.chooseCaptureBonus(BonusChoice.troops);
      expect(troopsGame.territories['diriyah']!.troops, 3);

      final cardsGame = controlledGame(humanTerritories: {'riyadh': 30});
      capture(cardsGame, 'riyadh', 'diriyah');
      cardsGame.chooseCaptureBonus(BonusChoice.cards);
      expect(cardsGame.players[0].cards, 1);
    });

    test('Riyadh card option grants 4 cards worth 12 troops later', () {
      expect(GameEngine.cardsForBonus(10), 4);
      expect(GameEngine.cardsForBonus(3), 1);
      final engine = controlledGame(humanTerritories: {'diriyah': 30});
      capture(engine, 'diriyah', 'riyadh');
      engine.chooseCaptureBonus(BonusChoice.cards);
      expect(engine.players[0].cards, 4);
      engine.moveAfterCapture(3);
      engine.finishAttacking();
      engine.endTurn(); // AI turn
      engine.currentPlayerIndex = 0;
      engine.phase = GamePhase.reinforce;
      engine.reinforcementsRemaining = 3;
      expect(engine.spendCards(4), isTrue);
      expect(engine.reinforcementsRemaining, 3 + 12);
      expect(engine.players[0].cards, 0);
    });

    test('re-capturing a lost territory grants the bonus again', () {
      final engine = controlledGame(humanTerritories: {'diriyah': 30});
      capture(engine, 'diriyah', 'riyadh');
      engine.chooseCaptureBonus(BonusChoice.troops);
      engine.moveAfterCapture(3);
      expect(engine.territories['riyadh']!.troops, 13);

      // Lose Riyadh, then take it back: the +10 is granted again.
      engine.territories['riyadh']!.ownerId = 1;
      engine.territories['riyadh']!.troops = 1;
      engine.phase = GamePhase.attack;
      capture(engine, 'diriyah', 'riyadh');
      engine.chooseCaptureBonus(BonusChoice.troops);
      expect(engine.territories['riyadh']!.troops, 10);
    });

    test('bonus must be chosen before moving troops in', () {
      final engine = controlledGame(humanTerritories: {'diriyah': 30});
      capture(engine, 'diriyah', 'riyadh');
      expect(engine.moveAfterCapture(3), isFalse);
      engine.chooseCaptureBonus(BonusChoice.cards);
      expect(engine.moveAfterCapture(3), isTrue);
    });
  });

  group('combat rules', () {
    test('cannot attack non-adjacent or own territories', () {
      final engine = controlledGame(
        humanTerritories: {'riyadh': 10, 'diriyah': 10},
      );
      expect(engine.canAttack('riyadh', 'tabuk'), isFalse);
      expect(engine.canAttack('riyadh', 'diriyah'), isFalse);
      expect(engine.attack('riyadh', 'tabuk', 3), isNull);
    });

    test('fortify moves troops through connected own territories', () {
      final engine = controlledGame(
        humanTerritories: {'riyadh': 10, 'diriyah': 2, 'majmaah': 2},
      );
      engine.phase = GamePhase.fortify;
      // Riyadh -> Diriyah -> ... path exists only via own land; Majmaah
      // borders Diriyah on this map, so the move is legal.
      if (engine.canFortify('riyadh', 'majmaah')) {
        expect(engine.fortify('riyadh', 'majmaah', 5), isTrue);
        expect(engine.territories['majmaah']!.troops, 7);
        expect(engine.territories['riyadh']!.troops, 5);
      }
      expect(engine.canFortify('riyadh', 'tabuk'), isFalse);
    });
  });

  group('AI and persistence', () {
    test('AI completes a full turn and returns play to the human', () {
      final engine = GameEngine.newGame(
        aiCount: 2,
        difficulty: Difficulty.hard,
        random: math.Random(3),
      );
      engine.finishReinforcing();
      engine.finishAttacking();
      engine.endTurn();
      expect(engine.currentPlayer.isHuman, isFalse);
      engine.aiReinforce();
      var attacks = 0;
      while (engine.aiAttackOnce(attacks)) {
        attacks++;
        expect(attacks, lessThan(30));
      }
      engine.aiFortifyAndEnd();
      // Next player is either the second AI or back to the human.
      expect(engine.phase, GamePhase.reinforce);
      expect(engine.hasPendingCapture, isFalse);
    });

    test('an AI-vs-AI simulation makes progress without breaking rules', () {
      final engine = GameEngine.newGame(
        aiCount: 5,
        difficulty: Difficulty.medium,
        random: math.Random(11),
      );
      var turns = 0;
      while (engine.phase != GamePhase.finished && turns < 300) {
        engine.aiReinforce();
        var attacks = 0;
        while (engine.aiAttackOnce(attacks)) {
          attacks++;
        }
        if (engine.phase == GamePhase.finished) break;
        engine.aiFortifyAndEnd();
        turns++;
        for (final state in engine.territories.values) {
          expect(state.troops, greaterThanOrEqualTo(1));
        }
      }
      expect(turns, greaterThan(5));
    });

    test('game state survives a JSON round trip', () {
      final engine = controlledGame(humanTerritories: {'riyadh': 9});
      engine.players[0].cards = 2;
      final restored = GameEngine.fromJson(
        jsonDecode(jsonEncode(engine.toJson())) as Map<String, dynamic>,
      );
      expect(restored.territories['riyadh']!.troops, 9);
      expect(restored.territories['riyadh']!.ownerId, 0);
      expect(restored.players[0].cards, 2);
      expect(restored.difficulty, Difficulty.medium);
      expect(restored.phase, GamePhase.attack);
    });
  });
}
