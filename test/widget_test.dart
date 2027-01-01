import 'package:flutter_test/flutter_test.dart';
import 'package:lord_land/main.dart';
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
}
