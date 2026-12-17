import 'package:flutter_test/flutter_test.dart';
import 'package:shifty_app/app.dart';

void main() {
  testWidgets('dashboard opens a menu destination', (tester) async {
    await tester.pumpWidget(const ShiftyApp());

    expect(find.text('Nadzorna plošča'), findsOneWidget);
    await tester.tap(find.text('Urnik'));
    await tester.pumpAndSettle();
    expect(find.text('Ta razdelek sledi v naslednjem koraku.'), findsOneWidget);
  });

  testWidgets('More switches from the admin to worker dashboard', (
    tester,
  ) async {
    await tester.pumpWidget(const ShiftyApp());

    await tester.tap(find.text('Več'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delavec1'));
    await tester.pumpAndSettle();

    expect(find.text('Zdravo, Delavec1.'), findsOneWidget);
  });
}
