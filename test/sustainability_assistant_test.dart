import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:foodbridge/features/sustainability/presentation/assistant.dart';
import 'package:foodbridge/shared/providers.dart';
import 'package:material_ui/material_ui.dart';

class _DemoMode extends DemoMode {
  @override
  bool build() => true;
}

void main() {
  testWidgets('demo mode never offers a Gemini request', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [modeProvider.overrideWith(_DemoMode.new)],
        child: const MaterialApp(home: SustainabilityAssistantPage()),
      ),
    );
    expect(find.text('AI is unavailable in demo mode.'), findsOneWidget);
    expect(find.byType(OutlinedButton), findsNWidgets(4));
    expect(
      tester.widgetList<OutlinedButton>(find.byType(OutlinedButton)),
      everyElement(
        isA<OutlinedButton>().having((b) => b.onPressed, 'action', isNull),
      ),
    );
  });
}
