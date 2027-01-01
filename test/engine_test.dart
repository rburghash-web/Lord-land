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
  engine.pendingIslandBonusGroupIds.clear();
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
  expect(engine.hasPendingIslandBonus, isFalse);
}

void main() {
  group('map data', () {
    test('has 54 territories and the owner island bonus values', () {
      expect(territoryDefs.length, 54);
      expect(territoryDefs.map((d) => d.id).toSet().length, 54);
      final bonus = {for (final g in islandGroups) g.id: g.reinforcementBonus};
      expect(bonus, {
        'tabuk': 12,
        'north': 10,
        'eastern': 18,
        'madinah': 8,
        'hail_qassim': 13,
        'riyadh': 16,
        'makkah': 11,
        'south': 9,
      });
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
      expect(engine.reinforcementsRemaining, 3);
      expect(
        engine.pendingIslandBonusGroupIds.length,
        engine.completeIslandsOf(0).length,
      );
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

    test('reinforcements are exactly 3 without a complete island', () {
      // 8 territories vs 46: territory count adds nothing. The
      // human holds one territory in every island, so neither side
      // owns any island completely.
      final engine = controlledGame(
        humanTerritories: {
          for (final group in islandGroups)
            territoryDefs.firstWhere((d) => d.groupId == group.id).id: 5,
        },
      );
      expect(engine.territoriesOf(0).length, 8);
      expect(engine.territoriesOf(1).length, 46);
      expect(engine.reinforcementsFor(0), 3);
      expect(engine.reinforcementsFor(1), 3);
      expect(engine.reinforcementBreakdownAr(0), '3 أساسية فقط');
    });

    test('placing all reinforcements moves to the attack phase', () {
      final engine = GameEngine.newGame(
        aiCount: 3,
        difficulty: Difficulty.easy,
        random: math.Random(2),
      );
      for (final groupId in List.of(engine.pendingIslandBonusGroupIds)) {
        engine.chooseIslandBonus(groupId, BonusChoice.troops);
      }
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

  group('island income (owner-specified rule)', () {
    Map<String, int> wholeIsland(String groupId, {int troops = 2}) => {
      for (final d in territoryDefs.where((d) => d.groupId == groupId))
        d.id: troops,
    };

    test('capturing a single territory grants no troops and no cards', () {
      final engine = controlledGame(humanTerritories: {'diriyah': 30});
      capture(engine, 'diriyah', 'riyadh');
      // 30 sent - 1 defender, and nothing on top: no +10 any more.
      expect(engine.territories['riyadh']!.troops, 29);
      expect(engine.players[0].cards, 0);
      expect(engine.hasPendingIslandBonus, isFalse);
      // Re-capturing it later still grants nothing.
      engine.territories['riyadh']!.ownerId = 1;
      engine.territories['riyadh']!.troops = 1;
      capture(engine, 'diriyah', 'riyadh');
      expect(engine.territories['riyadh']!.troops, 29);
      expect(engine.players[0].cards, 0);
    });

    test('a complete island adds its bonus every round as troops', () {
      final engine = controlledGame(humanTerritories: wholeIsland('tabuk'));
      expect(engine.ownsWholeIsland(0, 'tabuk'), isTrue);
      expect(engine.reinforcementsFor(0), 3 + 12);
      expect(engine.reinforcementBreakdownAr(0), '3 أساسية + جزيرة تبوك +12');

      // Simulate the start of the human round twice: the +12 comes
      // back every round while Tabuk stays complete.
      for (var round = 0; round < 2; round++) {
        engine.currentPlayerIndex = 1;
        engine.phase = GamePhase.fortify;
        engine.endTurn(); // back to the human, new round begins
        expect(engine.currentPlayerIndex, 0);
        expect(engine.reinforcementsRemaining, 3);
        expect(engine.pendingIslandBonusGroupIds, ['tabuk']);
        // Nothing can be placed before the choice is made.
        expect(engine.placeReinforcement('tabuk', 1), isFalse);
        expect(engine.chooseIslandBonus('tabuk', BonusChoice.troops), isTrue);
        expect(engine.reinforcementsRemaining, 3 + 12);
      }
    });

    test('losing one territory cuts the bonus until the island is whole', () {
      final engine = controlledGame(humanTerritories: wholeIsland('tabuk'));
      engine.territories['haql']!.ownerId = 1; // island broken
      expect(engine.ownsWholeIsland(0, 'tabuk'), isFalse);
      expect(engine.reinforcementsFor(0), 3);
      engine.currentPlayerIndex = 1;
      engine.phase = GamePhase.fortify;
      engine.endTurn();
      expect(engine.pendingIslandBonusGroupIds, isEmpty);
      expect(engine.reinforcementsRemaining, 3);

      // Take it back: next round the bonus returns.
      engine.territories['haql']!.ownerId = 0;
      engine.currentPlayerIndex = 1;
      engine.phase = GamePhase.fortify;
      engine.endTurn();
      expect(engine.pendingIslandBonusGroupIds, ['tabuk']);
    });

    test('cards come only from a complete island bonus choice', () {
      expect(GameEngine.cardsForBonus(12), 4);
      expect(GameEngine.cardsForBonus(8), 3);
      final engine = controlledGame(humanTerritories: wholeIsland('madinah'));
      engine.currentPlayerIndex = 1;
      engine.phase = GamePhase.fortify;
      engine.endTurn();
      expect(engine.pendingIslandBonusGroupIds, ['madinah']);
      expect(engine.chooseIslandBonus('madinah', BonusChoice.cards), isTrue);
      expect(engine.players[0].cards, 3); // ceil(8 / 3)
      expect(engine.reinforcementsRemaining, 3); // base only
      expect(engine.spendCards(3), isTrue);
      expect(engine.reinforcementsRemaining, 3 + 9);
      expect(engine.players[0].cards, 0);
      // No second helping: the choice is consumed.
      expect(engine.chooseIslandBonus('madinah', BonusChoice.cards), isFalse);
    });

    test('multiple complete islands stack on the 3 base troops', () {
      final engine = controlledGame(
        humanTerritories: {...wholeIsland('tabuk'), ...wholeIsland('south')},
      );
      expect(engine.reinforcementsFor(0), 3 + 12 + 9);
      engine.currentPlayerIndex = 1;
      engine.phase = GamePhase.fortify;
      engine.endTurn();
      expect(engine.pendingIslandBonusGroupIds.toSet(), {'tabuk', 'south'});
      engine.chooseIslandBonus('tabuk', BonusChoice.troops);
      engine.chooseIslandBonus('south', BonusChoice.cards);
      expect(engine.reinforcementsRemaining, 3 + 12);
      expect(engine.players[0].cards, 3); // ceil(9 / 3)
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

  group('human-like AI planning', () {
    /// Controlled AI turn: player 1 is the AI under test. The rest of
    /// the map is split between players 0 and 2 so nobody accidentally
    /// owns a complete island unless the scenario says so.
    GameEngine aiScenario({
      required Map<String, int> aiTerritories,
      Map<String, int> enemyTerritories = const {},
      Map<String, int> leaderTerritories = const {},
      int enemyTroops = 1,
      Difficulty difficulty = Difficulty.hard,
      int seed = 7,
    }) {
      final engine = GameEngine.newGame(
        aiCount: 2,
        difficulty: difficulty,
        random: math.Random(seed),
      );
      for (var i = 0; i < territoryDefs.length; i++) {
        final state = engine.territories[territoryDefs[i].id]!;
        state.ownerId = i.isEven ? 0 : 2;
        state.troops = enemyTroops;
      }
      enemyTerritories.forEach((id, troops) {
        engine.territories[id]!
          ..ownerId = 0
          ..troops = troops;
      });
      leaderTerritories.forEach((id, troops) {
        engine.territories[id]!
          ..ownerId = 2
          ..troops = troops;
      });
      aiTerritories.forEach((id, troops) {
        engine.territories[id]!
          ..ownerId = 1
          ..troops = troops;
      });
      engine.currentPlayerIndex = 1;
      engine.phase = GamePhase.reinforce;
      engine.reinforcementsRemaining = GameEngine.baseReinforcements;
      engine.pendingIslandBonusGroupIds
        ..clear()
        ..addAll(engine.completeIslandsOf(1).map((g) => g.id));
      return engine;
    }

    Map<String, int> islandExcept(
      String groupId,
      String exceptId, {
      int troops = 2,
    }) => {
      for (final d in territoryDefs.where(
        (d) => d.groupId == groupId && d.id != exceptId,
      ))
        d.id: troops,
    };

    Map<String, int> wholeIslandAi(String groupId, {int troops = 2}) => {
      for (final d in territoryDefs.where((d) => d.groupId == groupId))
        d.id: troops,
    };

    test('completes its island instead of taking a weak side target', () {
      final engine = aiScenario(
        aiTerritories: {
          ...islandExcept('tabuk', 'haql'),
          'tabuk': 10,
          'rafha': 10, // tempting weak hafar next door
        },
        enemyTerritories: {'haql': 2},
      );
      engine.phase = GamePhase.attack;
      final result = engine.aiAttackOnce(0);
      expect(result, isNotNull);
      expect(result!.toId, 'haql');
      expect(result.captured, isTrue);
      expect(engine.ownsWholeIsland(1, 'tabuk'), isTrue);
    });

    test('breaks the leader complete island at its entrance', () {
      final engine = aiScenario(
        aiTerritories: {'rafha': 12, 'tayma': 12},
        leaderTerritories: wholeIslandAi('eastern', troops: 3),
      );
      engine.phase = GamePhase.attack;
      expect(engine.ownsWholeIsland(2, 'eastern'), isTrue);
      final result = engine.aiAttackOnce(0);
      expect(result, isNotNull);
      expect(result!.toId, 'hafar'); // eastern entrance, bonus +18
      expect(result.captured, isTrue);
      expect(engine.ownsWholeIsland(2, 'eastern'), isFalse);
    });

    test('hard breaks the leader where easy takes the weak target', () {
      GameEngine scenario(Difficulty difficulty) => aiScenario(
        difficulty: difficulty,
        aiTerritories: {'rafha': 12, 'tayma': 12},
        // A defended entrance: breaking the leader costs real troops,
        // which easy will not pay while a weak target is available.
        leaderTerritories: wholeIslandAi('eastern', troops: 5),
      );
      final hard = scenario(Difficulty.hard)..phase = GamePhase.attack;
      expect(hard.aiAttackOnce(0)!.toId, 'hafar');

      final easy = scenario(Difficulty.easy)..phase = GamePhase.attack;
      final easyResult = easy.aiAttackOnce(0);
      expect(easyResult, isNotNull);
      expect(easyResult!.toId, isNot('hafar'));
    });

    test('defends a threatened complete-island entrance with troops', () {
      final engine = aiScenario(
        aiTerritories: {...wholeIslandAi('tabuk'), 'tayma': 2, 'umluj': 8},
        enemyTerritories: {'qurayyat': 10, 'hail': 2},
      );
      expect(engine.pendingIslandBonusGroupIds, ['tabuk']);
      engine.aiReinforce();
      // Took the +12 as troops (no cards) and shored up Tayma so the
      // 9-troop enemy attack can no longer capture it.
      expect(engine.players[1].cards, 0);
      expect(engine.territories['tayma']!.troops, greaterThanOrEqualTo(10));
      expect(engine.phase, GamePhase.attack);
    });

    test('never attacks a fight it cannot win', () {
      final engine = aiScenario(aiTerritories: {'riyadh': 4}, enemyTroops: 3);
      engine.phase = GamePhase.attack;
      // Full attack sends 3 against 3 defenders: a tie is repelled.
      expect(engine.aiAttackOnce(0), isNull);
      expect(engine.territories['riyadh']!.troops, 4);
    });

    test('stops instead of wasting its army on a worthless capture', () {
      final engine = aiScenario(aiTerritories: {'riyadh': 6}, enemyTroops: 4);
      engine.phase = GamePhase.attack;
      // It could capture a neighbour and be left with 1 troop there
      // and 1 at the Riyadh entrance: a human keeps the army.
      expect(engine.aiAttackOnce(0), isNull);
      expect(engine.territories['riyadh']!.troops, 6);
    });

    test('reinforces the objective staging ground, not the interior', () {
      final engine = aiScenario(
        aiTerritories: {...islandExcept('tabuk', 'haql'), 'tabuk': 4},
        enemyTerritories: {'haql': 5},
      );
      final interiorBefore = engine.territories['wajh']!.troops;
      final stagingBefore =
          engine.territories['tabuk']!.troops +
          engine.territories['duba']!.troops;
      engine.aiReinforce();
      final stagingAfter =
          engine.territories['tabuk']!.troops +
          engine.territories['duba']!.troops;
      expect(stagingAfter - stagingBefore, greaterThanOrEqualTo(2));
      expect(engine.territories['wajh']!.troops, interiorBefore);
    });

    test('fortifies from the interior to the threatened entrance', () {
      final engine = aiScenario(
        aiTerritories: {
          ...wholeIslandAi('tabuk'),
          'tabuk': 15,
          'tayma': 2,
          'umluj': 8,
        },
        enemyTerritories: {'qurayyat': 10, 'hail': 2},
      );
      engine.phase = GamePhase.fortify;
      final result = engine.aiFortify();
      expect(result, isNotNull);
      expect(result!.toId, 'tayma');
      expect(result.fromId, isNot('umluj')); // does not strip the other gate
      expect(engine.territories['tayma']!.troops, greaterThanOrEqualTo(10));
    });

    test('banks cards when safe instead of spending them at once', () {
      final engine = aiScenario(
        aiTerritories: {
          ...wholeIslandAi('madinah'),
          'badr': 10,
          'hinakiyah': 10,
        },
      );
      engine.players[1].cards = 2;
      expect(engine.pendingIslandBonusGroupIds, ['madinah']);
      engine.aiReinforce();
      // Madinah bonus taken as 3 cards, previous 2 kept: 5 banked.
      expect(engine.players[1].cards, 5);
      expect(engine.phase, GamePhase.attack);
    });

    test('spends banked cards when they complete the island', () {
      final engine = aiScenario(
        aiTerritories: {...islandExcept('tabuk', 'haql'), 'tabuk': 4},
        enemyTerritories: {'haql': 6},
      );
      engine.players[1].cards = 2;
      engine.aiReinforce();
      expect(engine.players[1].cards, lessThan(2));
      // Staging strength now beats Haql's 6 defenders.
      final staging = math.max(
        engine.territories['tabuk']!.troops,
        engine.territories['duba']!.troops,
      );
      expect(staging - 1, greaterThan(6));
      final result = engine.aiAttackOnce(0);
      expect(result!.toId, 'haql');
      expect(engine.ownsWholeIsland(1, 'tabuk'), isTrue);
    });

    test('AI-vs-AI simulations stay legal, fast and never hang', () {
      for (final difficulty in Difficulty.values) {
        final engine = GameEngine.newGame(
          aiCount: 5,
          difficulty: difficulty,
          random: math.Random(23),
        );
        final watch = Stopwatch()..start();
        var turns = 0;
        while (engine.phase != GamePhase.finished && turns < 120) {
          engine.aiReinforce();
          var attacks = 0;
          while (engine.aiAttackOnce(attacks) != null) {
            attacks++;
            expect(attacks, lessThan(20));
            if (engine.phase == GamePhase.finished) break;
          }
          if (engine.phase == GamePhase.finished) break;
          engine.aiFortifyAndEnd();
          turns++;
          for (final state in engine.territories.values) {
            expect(state.troops, greaterThanOrEqualTo(1));
          }
        }
        watch.stop();
        expect(turns, greaterThan(10), reason: '$difficulty');
        // 120 full AI turns must stay far inside a phone-browser
        // budget; the UI also spaces them out with animation delays.
        expect(
          watch.elapsedMilliseconds,
          lessThan(15000),
          reason: '$difficulty took ${watch.elapsedMilliseconds}ms',
        );
      }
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
      expect(engine.hasPendingIslandBonus, isFalse);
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
      json['mapVersion'] = 7; // previous rules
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
