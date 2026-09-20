import 'package:flutter_test/flutter_test.dart';
import 'package:gharz_app/main.dart';

void main() {
  testWidgets('dashboard renders', (tester) async {
    await tester.pumpWidget(const GharzApp());
    expect(find.text('صندوق همدلی'), findsOneWidget);
    expect(find.text('موجودی حساب من'), findsOneWidget);
    expect(find.text('قسط بعدی'), findsOneWidget);
  });
}
