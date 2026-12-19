import 'package:flutter_test/flutter_test.dart';
import 'package:volna_android/main.dart';

void main() {
  testWidgets('Volna app smoke test', (WidgetTester tester) async {
    await tester.pumpWidget(const VolnaApp());
    expect(find.text('VOLNA'), findsOneWidget);
  });
}