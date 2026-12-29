import 'package:flutter_test/flutter_test.dart';
import 'package:ajl_timestamp_app/main.dart';

void main() {
  testWidgets('App renders AJL Timestamp title', (WidgetTester tester) async {
    await tester.pumpWidget(const AjlTimestampApp());
    expect(find.text('AJL Timestamp'), findsOneWidget);
  });
}
