import 'package:flutter_test/flutter_test.dart';
import 'package:joina/app.dart';

void main() {
  testWidgets('blank page shows the Joina name', (tester) async {
    await tester.pumpWidget(const JoinaApp());
    await tester.pumpAndSettle();
    expect(find.text('Joina'), findsOneWidget);
  });
}
