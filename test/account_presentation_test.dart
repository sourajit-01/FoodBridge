import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:foodbridge/features/authentication/presentation/auth.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('welcome presents a clear sign-in and demo choice', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(400, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      const ProviderScope(child: MaterialApp(home: WelcomePage())),
    );
    expect(find.text('Rescue surplus food.'), findsOneWidget);
    expect(find.text('Continue'), findsNothing);
    expect(find.text('Skip'), findsNothing);
    expect(find.text('Sign in or register'), findsOneWidget);
    expect(find.text('Explore demo'), findsOneWidget);
  });
}
