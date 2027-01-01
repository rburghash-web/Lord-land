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

/// Captures [to] from [from] with overwhelming force in one attack:
/// sends 30 against the default 1 defender, leaving 29 standing there.
void capture(GameEngine engine, String from, String to) {
  engine.territories[from]!.troops = 31;
  final result = engine.attack(from, to, 30);
  expect(result, isNotNull);
  expect(result!.captured, isTrue, reason: 'should capture $to');
  expect(engine.territories[to]!.ownerId, 0);
  expect(engine.pendingBonusTerritoryId, to);
}

void main() {
  group('map data', () {
    test('has 54 territories with Riyadh +10 and Diriyah +3', () {
      expect(territoryDefs.length, 54);
      final byId = {for (final d in territoryDefs) d.id: d};
      expect(byId['riyadh']!.captureBonus, 10);
      expect(byId['diriyah']!.captureBonus, 3);
      expect(territoryDefs.map((d) => d.id).toSet().length, 54);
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

    test('Riyadh borders Diriyah and has a sea route from Yabrin', () {
      final geometry = TerritoryGeometry.instance;
      expect(geometry.areAdjacent('riyadh', 'diriyah'), isTrue);
      expect(geometry.areAdjacent('yabrin', 'riyadh'), isTrue);
      expect(geometry.isSeaRoute('yabrin', 'riyadh'), isTrue);
      // The old long Jeddah-Riyadh crossing is gone.
      expect(geometry.areAdjacent('jeddah', 'riyadh'), isFalse);
      expect(seaRoutes.length, 8);
    });

    test('territories form 8 landmasses with their own sub-territories', () {
      expect(islandGroups.length, 8);
      for (final group in islandGroups) {
        final members = territoryDefs
            .where((d) => d.groupId == group.id)
            .length;
        expect(members, greaterThanOrEqualTo(6), reason: group.id);
      }
      // Tabuk and Riyadh are each one landmass divided into territories.
      expect(
        territoryDefs.where((d) => d.groupId == 'tabuk').length,
        greaterThanOrEqualTo(6),
      );
      expect(
        territoryDefs.where((d) => d.groupId == 'riyadh').length,
        greaterThanOrEqualTo(6),
      );
    });

    test('territory cells exactly tile each landmass outline', () {
      final geometry = TerritoryGeometry.instance;
      double area(List<MapPoint> polygon) {
        var sum = 0.0;
        for (var i = 0; i < polygon.length; i++) {
          final a = polygon[i];
          final b = polygon[(i + 1) % polygon.length];
          sum += a.x * b.y - b.x * a.y;
        }
        return sum.abs() / 2;
      }

      for (final group in islandGroups) {
        final cells = territoryDefs
            .where((d) => d.groupId == group.id)
            .fold(0.0, (sum, d) => sum + area(geometry.rawPolygons[d.id]!));
        expect(
          cells,
          closeTo(area(geometry.groupOutlines[group.id]!), 0.5),
          reason: group.id,
        );
      }
      // Every seed lies in its own cell, so taps and labels line up.
      for (final def in territoryDefs) {
        expect(geometry.territoryAt(def.seed), def.id, reason: def.id);
      }
    });

    test('landmasses are separated by sea', () {
      final geometry = TerritoryGeometry.instance;
      for (final a in islandGroups) {
        for (final b in islandGroups) {
          if (a.id.compareTo(b.id) >= 0) continue;
          var best = double.infinity;
          for (final p in geometry.groupOutlines[a.id]!) {
            for (final q in geometry.groupOutlines[b.id]!) {
              best = math.min(best, p.distanceTo(q));
            }
          }
          expect(best, greaterThan(10.0), reason: '${a.id} vs ${b.id}');
        }
      }
      // Yabrin to Riyadh crosses sea; Riyadh to Diriyah does not.
      expect(geometry.crossesSea('yabrin', 'riyadh'), isTrue);
      expect(geometry.crossesSea('riyadh', 'diriyah'), isFalse);
    });
    test('visible shared borders are always attackable (Yanbu-AlUla)', () {
      final geometry = TerritoryGeometry.instance;
      // The reported v3 bug: Yanbu borders AlUla on the drawn map.
      expect(geometry.sharedBorderBetween('yanbu', 'ula'), greaterThan(0.8));
      expect(geometry.areAdjacent('yanbu', 'ula'), isTrue);
      final engine = controlledGame(humanTerritories: {'yanbu': 6});
      expect(engine.canAttack('yanbu', 'ula'), isTrue);
      // Full audit: every meaningfully shared drawn border is an
      // adjacency, and every same-island adjacency shares a border.
      for (final a in territoryDefs) {
        for (final b in territoryDefs) {
          if (a.groupId != b.groupId || a.id == b.id) continue;
          final shared = geometry.sharedBorderBetween(a.id, b.id);
          if (shared > 0.8) {
            expect(
              geometry.areAdjacent(a.id, b.id),
              isTrue,
              reason: '${a.id}-${b.id} share $shared but are not adjacent',
            );
          }
          if (geometry.areAdjacent(a.id, b.id)) {
            expect(
              shared,
              greaterThan(0.8),
              reason: '${a.id}-${b.id} adjacent without a visible border',
            );
          }
        }
      }
    });

    test('every island has exactly two external entrances', () {
      final groupOf = {for (final d in territoryDefs) d.id: d.groupId};
      // One sea route per island link, eight routes in a single ring.
      expect(seaRoutes.length, 8);
      expect(islandLinks.length, 8);
      for (final (a, b) in seaRoutes) {
        expect(groupOf[a], isNot(groupOf[b]), reason: '$a-$b');
        expect(
          islandLinks.any(
            (link) =>
                (link.$1 == groupOf[a] && link.$2 == groupOf[b]) ||
                (link.$1 == groupOf[b] && link.$2 == groupOf[a]),
          ),
          isTrue,
          reason: 'route $a-$b is not a declared island link',
        );
      }
      // Each island is entered through exactly two territories, each
      // reached by a single route from a different neighbouring island.
      final entrances = islandEntrances;
      for (final group in islandGroups) {
        expect(entrances[group.id]!.length, 2, reason: group.id);
        final neighbours = <String>{};
        for (final (a, b) in seaRoutes) {
          if (groupOf[a] == group.id) neighbours.add(groupOf[b]!);
          if (groupOf[b] == group.id) neighbours.add(groupOf[a]!);
        }
        expect(neighbours.length, 2, reason: '${group.id} neighbours');
      }
      // No other cross-island adjacency exists anywhere in the graph:
      // the eight sea routes are the only links between islands.
      final geometry = TerritoryGeometry.instance;
      var crossIslandLinks = 0;
      for (final def in territoryDefs) {
        for (final neighbour in geometry.adjacency[def.id]!) {
          if (groupOf[neighbour] != def.groupId) crossIslandLinks++;
        }
      }
      expect(crossIslandLinks, seaRoutes.length * 2);
      // The ring joins geographic neighbours only, in this order.
      expect(islandLinks, [
        ('tabuk', 'north'),
        ('north', 'eastern'),
        ('eastern', 'riyadh'),
        ('riyadh', 'south'),
        ('south', 'makkah'),
        ('makkah', 'madinah'),
        ('madinah', 'hail_qassim'),
        ('hail_qassim', 'tabuk'),
      ]);
      // Every route is a short hop between neighbouring islands,
      // never a long crossing of the whole map.
      final seedOf = {for (final d in territoryDefs) d.id: d.seed};
      for (final (a, b) in seaRoutes) {
        expect(
          seedOf[a]!.distanceTo(seedOf[b]!),
          lessThan(105),
          reason: 'route $a-$b is too long',
        );
      }
      // Exact entrances of every island in the neighbour ring.
      expect(entrances['tabuk'], {'tayma', 'umluj'});
      expect(entrances['north'], {'qurayyat', 'rafha'});
      expect(entrances['eastern'], {'hafar', 'yabrin'});
      expect(entrances['riyadh'], {'riyadh', 'aflaj'});
      expect(entrances['south'], {'sharurah', 'baha'});
      expect(entrances['makkah'], {'taif', 'rabigh'});
      expect(entrances['madinah'], {'badr', 'hinakiyah'});
      expect(entrances['hail_qassim'], {'rass', 'hail'});
    });

    test('attacking through an entrance: higher captures, lower repelled', () {
      // Eastern island entrances are Hafr Al-Batin and Yabrin only;
      // from Rafha (North island) only Hafr Al-Batin can be attacked.
      final engine = controlledGame(
        humanTerritories: {'rafha': 10},
        enemyTroops: 4,
      );
      expect(engine.canAttack('rafha', 'hafar'), isTrue);
      expect(engine.canAttack('rafha', 'khafji'), isFalse);
      expect(engine.canAttack('rafha', 'dammam'), isFalse);
      final win = engine.attack('rafha', 'hafar', 9)!;
      expect(win.captured, isTrue);
      expect(engine.territories['hafar']!.troops, 5); // 9 - 4

      // Attacking an entrance with fewer troops is repelled and the
      // attackers are lost while the entrance defenders weaken.
      final repelled = controlledGame(
        humanTerritories: {'rafha': 4},
        enemyTroops: 6,
      );
      final loss = repelled.attack('rafha', 'hafar', 3)!;
      expect(loss.captured, isFalse);
      expect(repelled.territories['rafha']!.troops, 1);
      expect(repelled.territories['hafar']!.troops, 3); // 6 - 3
      expect(repelled.territories['hafar']!.ownerId, 1);
    });

    test('each island has a distinct coast profile', () {
      final profiles = islandGroups
          .map((g) => g.coastProfile.join(','))
          .toSet();
      expect(profiles.length, islandGroups.length);
      for (final group in islandGroups) {
        expect(group.coastProfile.length, 16, reason: group.id);
      }
    });

    test('v5 map is bigger, islands distinct, territories separated', () {
      expect(mapWidth, greaterThanOrEqualTo(320));
      expect(mapHeight, greaterThanOrEqualTo(280));
      // Every island has its own silhouette recipe.
      final recipes = islandGroups
          .map(
            (g) =>
                '${g.rotationDegrees}|${g.shapePower}|'
                '${g.radiusX / g.radiusY}',
          )
          .toSet();
      expect(recipes.length, islandGroups.length);
      // Display polygons are shrunk, leaving gaps between territories,
      // while raw cells still tile the island (checked above).
      final geometry = TerritoryGeometry.instance;
      double area(List<MapPoint> polygon) {
        var sum = 0.0;
        for (var i = 0; i < polygon.length; i++) {
          final a = polygon[i];
          final b = polygon[(i + 1) % polygon.length];
          sum += a.x * b.y - b.x * a.y;
        }
        return sum.abs() / 2;
      }

      for (final def in territoryDefs) {
        final ratio =
            area(geometry.polygons[def.id]!) /
            area(geometry.rawPolygons[def.id]!);
        expect(ratio, lessThan(0.86), reason: def.id);
        expect(ratio, greaterThan(0.70), reason: def.id);
      }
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
      expect(engine.territories.length, 54);
      for (final player in engine.players) {
        expect(engine.territoriesOf(player.id), isNotEmpty);
      }
      expect(engine.isHumanTurn, isTrue);
      expect(engine.phase, GamePhase.reinforce);
      expect(engine.reinforcementsRemaining, engine.reinforcementsFor(0));
    });

    test('every territory in the world starts with exactly 1 troop', () {
      // Every AI count and every difficulty: the whole map is 1s at
      // creation, before anyone acts. Reinforcements for the first
      // turn exist only as a pending pool, never auto-placed.
      for (var aiCount = 1; aiCount <= 9; aiCount++) {
        for (final difficulty in Difficulty.values) {
          final engine = GameEngine.newGame(
            aiCount: aiCount,
            difficulty: difficulty,
            random: math.Random(aiCount * 10 + difficulty.index),
          );
          for (final def in territoryDefs) {
            expect(
              engine.territories[def.id]!.troops,
              1,
              reason: '${def.id} with $aiCount AI on $difficulty',
            );
          }
          final total = engine.players.fold(
            0,
            (sum, p) => sum + engine.totalTroopsOf(p.id),
          );
          expect(total, territoryDefs.length);
          // The human moves first and nothing has been placed yet.
          expect(engine.isHumanTurn, isTrue);
          expect(engine.phase, GamePhase.reinforce);
          expect(engine.reinforcementsRemaining, greaterThan(0));
          expect(engine.turnNumber, 1);
          for (final player in engine.players) {
            expect(player.cards, 0);
          }
        }
      }
    });

    test('reinforcements are at least 3 and scale with territory count', () {
      final engine = controlledGame(humanTerritories: {'riyadh': 5});
      expect(engine.reinforcementsFor(0), 3);
      expect(engine.reinforcementsFor(1), 17); // 53 territories ~/ 3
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
      expect(engine.territories['riyadh']!.troops, 29); // 30 sent - 1 defender
      expect(engine.chooseCaptureBonus(BonusChoice.troops), isTrue);
      expect(engine.territories['riyadh']!.troops, 39); // +10 bonus
    });

    test('capturing Diriyah grants +3 troops or 1 card', () {
      final troopsGame = controlledGame(humanTerritories: {'riyadh': 30});
      capture(troopsGame, 'riyadh', 'diriyah');
      troopsGame.chooseCaptureBonus(BonusChoice.troops);
      expect(troopsGame.territories['diriyah']!.troops, 32); // 29 + 3 bonus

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
      expect(engine.territories['riyadh']!.troops, 39);

      // Lose Riyadh, then take it back: the +10 is granted again.
      engine.territories['riyadh']!.ownerId = 1;
      engine.territories['riyadh']!.troops = 1;
      engine.phase = GamePhase.attack;
      capture(engine, 'diriyah', 'riyadh');
      engine.chooseCaptureBonus(BonusChoice.troops);
      expect(engine.territories['riyadh']!.troops, 39); // bonus granted again
    });

    test('pending bonus blocks further attacks until chosen', () {
      final engine = controlledGame(humanTerritories: {'diriyah': 30});
      capture(engine, 'diriyah', 'riyadh');
      expect(engine.hasPendingCapture, isTrue);
      expect(engine.canAttack('riyadh', 'kharj'), isFalse);
      engine.chooseCaptureBonus(BonusChoice.cards);
      expect(engine.hasPendingCapture, isFalse);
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
      // But the Yabrin sea route reaches Riyadh.
      expect(engine.canAttack('yabrin', 'riyadh'), isFalse); // not owned
      final sea = controlledGame(humanTerritories: {'yabrin': 10});
      expect(sea.canAttack('yabrin', 'riyadh'), isTrue);
    });

    test('fortify needs a connected path of own territories', () {
      // Same island, both owned, but no own path between them: the
      // territories between Yanbu and Khaybar belong to the enemy.
      final sameIsland = controlledGame(
        humanTerritories: {'yanbu': 10, 'khaybar': 2},
      );
      sameIsland.phase = GamePhase.fortify;
      expect(sameIsland.canFortify('yanbu', 'khaybar'), isFalse);
      expect(sameIsland.fortify('yanbu', 'khaybar', 5), isFalse);
      expect(sameIsland.fortifyDestinations('yanbu'), isEmpty);

      // Between islands with an owned entrance path: Tayma-Qurayyat
      // is Tabuk island's entrance to the North island.
      final gated = controlledGame(
        humanTerritories: {'tayma': 10, 'qurayyat': 2, 'turayf': 2},
      );
      gated.phase = GamePhase.fortify;
      expect(gated.canFortify('tayma', 'qurayyat'), isTrue);
      expect(gated.canFortify('tayma', 'turayf'), isTrue);
      expect(gated.fortifyDestinations('tayma'), {'qurayyat', 'turayf'});
      expect(gated.fortify('tayma', 'turayf', 5), isTrue);
      expect(gated.territories['turayf']!.troops, 7);
      expect(gated.territories['tayma']!.troops, 5);

      // Between islands without an owned path: Yanbu and Rabigh are
      // both owned, but every route between them crosses enemy land.
      final cutOff = controlledGame(
        humanTerritories: {'yanbu': 10, 'rabigh': 2},
      );
      cutOff.phase = GamePhase.fortify;
      expect(cutOff.canFortify('yanbu', 'rabigh'), isFalse);
      expect(cutOff.canFortify('yanbu', 'tabuk'), isFalse);
    });

    test('human fortifies far (Riyadh to Tabuk) through owned path', () {
      // Build an owned chain from Riyadh to Tabuk along real adjacency.
      final geometry = TerritoryGeometry.instance;
      final previous = <String, String?>{'riyadh': null};
      final queue = ['riyadh'];
      while (queue.isNotEmpty) {
        final current = queue.removeAt(0);
        if (current == 'tabuk') break;
        for (final n in geometry.adjacency[current]!) {
          if (!previous.containsKey(n)) {
            previous[n] = current;
            queue.add(n);
          }
        }
      }
      final chain = <String>[];
      String? current = 'tabuk';
      while (current != null) {
        chain.add(current);
        current = previous[current];
      }
      expect(chain.length, greaterThan(4)); // genuinely far, multi-island
      final engine = controlledGame(
        humanTerritories: {for (final id in chain) id: 2, 'riyadh': 12},
      );
      engine.phase = GamePhase.fortify;
      expect(engine.canFortify('riyadh', 'tabuk'), isTrue);
      expect(engine.fortifyDestinations('riyadh'), contains('tabuk'));
      final path = engine.fortifyPath('riyadh', 'tabuk', 0)!;
      expect(path.first, 'riyadh');
      expect(path.last, 'tabuk');
      for (final id in path) {
        expect(engine.territories[id]!.ownerId, 0, reason: id);
      }
      expect(engine.fortify('riyadh', 'tabuk', 8), isTrue);
      expect(engine.territories['tabuk']!.troops, 10);
      expect(engine.lastFortifyResult!.path, path);

      // Break the chain: without an owned path the same move is banned.
      final middle = path[path.length ~/ 2];
      engine.territories[middle]!.ownerId = 1;
      expect(engine.fortifyPath('riyadh', 'tabuk', 0), isNull);
      expect(engine.canFortify('riyadh', 'tabuk'), isFalse);
    });

    test('AI fortifies under exactly the same owned-path rule', () {
      final engine = controlledGame(
        humanTerritories: {'riyadh': 5, 'tabuk': 5},
      );
      // AI owns only Riyadh and Tabuk: no owned path, no teleporting.
      engine.currentPlayerIndex = 1;
      engine.phase = GamePhase.fortify;
      // Give the AI those two instead of the human.
      engine.territories['riyadh']!.ownerId = 1;
      engine.territories['tabuk']!.ownerId = 1;
      for (final def in territoryDefs) {
        if (def.id != 'riyadh' && def.id != 'tabuk') {
          engine.territories[def.id]!.ownerId = 0;
        }
      }
      expect(engine.canFortify('riyadh', 'tabuk'), isFalse);
      expect(engine.fortify('riyadh', 'tabuk', 3), isFalse);

      // Give the AI the whole chain: the long move becomes legal.
      final path = () {
        final geometry = TerritoryGeometry.instance;
        final previous = <String, String?>{'riyadh': null};
        final queue = ['riyadh'];
        while (queue.isNotEmpty) {
          final cur = queue.removeAt(0);
          if (cur == 'tabuk') break;
          for (final n in geometry.adjacency[cur]!) {
            if (!previous.containsKey(n)) {
              previous[n] = cur;
              queue.add(n);
            }
          }
        }
        final chain = <String>[];
        String? cur = 'tabuk';
        while (cur != null) {
          chain.add(cur);
          cur = previous[cur];
        }
        return chain;
      }();
      for (final id in path) {
        engine.territories[id]!.ownerId = 1;
      }
      expect(engine.canFortify('riyadh', 'tabuk'), isTrue);
      expect(engine.fortify('riyadh', 'tabuk', 3), isTrue);
      expect(engine.lastFortifyResult!.path.first, 'riyadh');
      expect(engine.lastFortifyResult!.path.last, 'tabuk');
    });
  });

  group('deterministic combat (higher number wins, no dice)', () {
    test('half and full attack counts leave one troop behind', () {
      final engine = controlledGame(humanTerritories: {'riyadh': 10});
      expect(engine.halfAttackCount('riyadh'), 5);
      expect(engine.fullAttackCount('riyadh'), 9);
      engine.territories['riyadh']!.troops = 3;
      expect(engine.halfAttackCount('riyadh'), 1);
      expect(engine.fullAttackCount('riyadh'), 2);
      engine.territories['riyadh']!.troops = 2;
      expect(engine.halfAttackCount('riyadh'), 1);
      expect(engine.fullAttackCount('riyadh'), 1);
    });

    test('attacking with more troops captures and leaves the difference', () {
      final engine = controlledGame(
        humanTerritories: {'diriyah': 11},
        enemyTroops: 6,
      );
      final result = engine.attack('diriyah', 'riyadh', 10)!;
      expect(result.captured, isTrue);
      expect(result.remainingTroops, 4);
      expect(engine.territories['riyadh']!.ownerId, 0);
      expect(engine.territories['riyadh']!.troops, 4);
      expect(engine.territories['diriyah']!.troops, 1);
    });

    test('attacking with fewer troops fails and weakens the defender', () {
      final engine = controlledGame(
        humanTerritories: {'diriyah': 5},
        enemyTroops: 6,
      );
      final result = engine.attack('diriyah', 'riyadh', 4)!;
      expect(result.captured, isFalse);
      expect(engine.territories['diriyah']!.troops, 1);
      expect(engine.territories['riyadh']!.troops, 2); // 6 - 4
      expect(engine.territories['riyadh']!.ownerId, 1);
    });

    test('a tie is repelled and leaves the defender with 1 troop', () {
      final engine = controlledGame(
        humanTerritories: {'diriyah': 7},
        enemyTroops: 6,
      );
      final result = engine.attack('diriyah', 'riyadh', 6)!;
      expect(result.captured, isFalse);
      expect(engine.territories['riyadh']!.troops, 1);
      expect(engine.territories['riyadh']!.ownerId, 1);
      expect(engine.territories['diriyah']!.troops, 1);
    });

    test('sea route attack from Yabrin can capture Riyadh', () {
      final engine = controlledGame(
        humanTerritories: {'yabrin': 20},
        enemyTroops: 5,
      );
      final result = engine.attack('yabrin', 'riyadh', 19)!;
      expect(result.captured, isTrue);
      expect(engine.territories['riyadh']!.troops, 14);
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
      while (engine.aiAttackOnce(attacks) != null) {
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
        while (engine.aiAttackOnce(attacks) != null) {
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

    test('an old-map save is rejected instead of resuming broken', () {
      final engine = controlledGame(humanTerritories: {'riyadh': 9});
      final json =
          jsonDecode(jsonEncode(engine.toJson())) as Map<String, dynamic>;
      json['mapVersion'] = 6; // previous map
      expect(() => GameEngine.fromJson(json), throwsFormatException);
      json.remove('mapVersion'); // v1
      expect(() => GameEngine.fromJson(json), throwsFormatException);
    });

    test('HUD helpers count troops and remaining players', () {
      final engine = controlledGame(
        humanTerritories: {'riyadh': 9, 'diriyah': 4},
        enemyTroops: 2,
      );
      expect(engine.totalTroopsOf(0), 13);
      expect(engine.totalTroopsOf(1), 52 * 2);
      expect(engine.alivePlayerCount, 2);
      for (final def in territoryDefs) {
        if (engine.territories[def.id]!.ownerId == 1) {
          engine.territories[def.id]!.ownerId = 0;
        }
      }
      expect(engine.alivePlayerCount, 1);
    });
  });
}
