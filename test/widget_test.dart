import 'package:flutter_test/flutter_test.dart';
import 'package:smarthome_ai_guardian_app/main.dart';

void main() {
  testWidgets('SmartHome AI Guardian dashboard test',
      (WidgetTester tester) async {
    await tester.pumpWidget(const SmartHomeApp());

    expect(find.text('SmartHome AI Guardian'), findsOneWidget);
    expect(find.text('Temperature'), findsOneWidget);
    expect(find.text('Vibration'), findsOneWidget);
    expect(find.text('Power Usage'), findsOneWidget);
  });
}