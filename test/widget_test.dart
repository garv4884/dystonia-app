import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:breaking_the_spasms/main.dart';

void main() {
  testWidgets('App smoke test', (WidgetTester tester) async {
    await tester.pumpWidget(
      const ProviderScope(
        child: BreakingTheSpasmsApp(),
      ),
    );

    expect(find.text('Breaking The Spasms'), findsWidgets);
  });
}

