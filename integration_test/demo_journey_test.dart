import 'package:flutter_test/flutter_test.dart';
import 'package:foodbridge/main.dart' as app;
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('demo opens donor home, donation list and donation details', (
    tester,
  ) async {
    await app.main();
    await tester.pumpAndSettle();
    final demo = find.text('Explore demo');
    await tester.scrollUntilVisible(
      demo,
      100,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(demo);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Food donor'));
    await tester.pumpAndSettle();
    expect(find.text('Hello, Aarav.'), findsOneWidget);
    await tester.tap(find.text('Donations'));
    await tester.pumpAndSettle();
    expect(find.text('My donations'), findsOneWidget);
    final listing = find.text('Vegetable biryani');
    await tester.scrollUntilVisible(
      listing,
      110,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(listing);
    await tester.pumpAndSettle();
    expect(find.text('Donation details'), findsOneWidget);
  });
}
