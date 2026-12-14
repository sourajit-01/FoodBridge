import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:foodbridge/app/app.dart';
import 'package:foodbridge/core/storage/cache.dart';
import 'package:foodbridge/features/donations/data/demo_gateway.dart';
import 'package:foodbridge/shared/providers.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('opens an explicitly labeled donor demo', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final cache = BrowserCache(prefs);
    final demo = DemoGateway(cache);
    await demo.open();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          prefsProvider.overrideWithValue(prefs),
          cacheProvider.overrideWithValue(cache),
          demoProvider.overrideWithValue(demo),
          onlineProvider.overrideWith((_) => Stream.value(true)),
        ],
        child: const FoodBridgeApp(),
      ),
    );
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Explore demo'),
      120,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('Explore demo'));
    await tester.pumpAndSettle();
    expect(find.text('Choose your role'), findsOneWidget);
    await tester.tap(find.text('Food donor'));
    await tester.pumpAndSettle();
    expect(find.text('Hello, Aarav.'), findsOneWidget);
    expect(find.text('DEMO MODE'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
