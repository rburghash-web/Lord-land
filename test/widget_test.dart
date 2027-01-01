import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lord_land/game/engine.dart';
import 'package:lord_land/main.dart';
import 'package:lord_land/ui/game_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('home screen shows the main menu in Arabic', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const LordLandApp());
    await tester.pumpAndSettle();

    expect(find.text('Lord-land'), findsOneWidget);
    expect(find.text('لعبة محلية جديدة'), findsOneWidget);
    expect(find.text('استكمال اللعبة'), findsOneWidget);
    expect(find.text('الإحصائيات'), findsOneWidget);
  });

  testWidgets('setup screen opens from the home menu', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const LordLandApp());
    await tester.pumpAndSettle();

    await tester.tap(find.text('لعبة محلية جديدة'));
    await tester.pumpAndSettle();

    expect(find.text('الصعوبة'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('ابدأ اللعبة!'), 200);
    expect(find.text('ابدأ اللعبة!'), findsOneWidget);
  });

  testWidgets('status bar names the turn and manual touch frees the camera', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final engine = GameEngine.newGame(
      aiCount: 1,
      difficulty: Difficulty.easy,
      random: math.Random(7),
    );
    await tester.pumpWidget(MaterialApp(home: GameScreen(engine: engine)));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('دورك • التعزيز'), findsOneWidget);

    // Hand the turn to the AI: its camera glide starts, then a
    // manual touch on the map must cancel the automatic camera
    // without hanging the turn loop.
    engine.currentPlayerIndex = 1;
    engine.phase = GamePhase.reinforce;
    await tester.pumpWidget(
      MaterialApp(
        home: GameScreen(key: const ValueKey('ai-turn'), engine: engine),
      ),
    );
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pump(const Duration(milliseconds: 120));
    await tester.tapAt(const Offset(200, 320));
    for (var i = 0; i < 120; i++) {
      await tester.pump(const Duration(milliseconds: 250));
      if (engine.currentPlayer.isHuman) break;
    }
    expect(engine.currentPlayer.isHuman, isTrue);
    expect(find.textContaining('دورك'), findsWidgets);
  });
}
