import 'package:flutter_test/flutter_test.dart';
import 'package:uydubul_pro/main.dart';

void main() {
  testWidgets('UyduBul Pro 5 sekmesi sorunsuz açılır', (WidgetTester tester) async {
    await tester.pumpWidget(const UyduBulProApp());
    await tester.pump();

    expect(find.text('AR'), findsOneWidget);
    expect(find.text('Pusula'), findsOneWidget);
    expect(find.text('Frekans'), findsOneWidget);
    expect(find.text('Araçlar'), findsOneWidget);
    expect(find.text('Defter'), findsOneWidget);
  });
}
