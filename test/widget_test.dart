import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taghra/main.dart';

void main() {
  testWidgets('shows the five main tabs', (tester) async {
    await tester.pumpWidget(const ProviderScope(child: TaghraApp()));
    await tester.pumpAndSettle();

    for (final label in ['Home', 'Shop', 'Cook', 'Budget', 'Assistant']) {
      expect(find.text(label), findsWidgets);
    }
  });
}
