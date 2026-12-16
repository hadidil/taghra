import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taghra/main.dart';

void main() {
  testWidgets('shows the four grocery destinations', (tester) async {
    await tester.pumpWidget(const ProviderScope(child: TaghraApp()));
    await tester.pumpAndSettle();

    for (final label in ['Home', 'My List', 'Expenses', 'Profile']) {
      expect(find.text(label), findsWidgets);
    }
    expect(find.text('Cook'), findsNothing);
    expect(find.text('Assistant'), findsNothing);
  });
}
