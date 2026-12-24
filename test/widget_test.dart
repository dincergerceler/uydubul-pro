import 'package:flutter_test/flutter_test.dart';
import 'package:uydubul_pro/main.dart';

void main() {
  testWidgets('UyduBul Pro ana ekranı sorunsuz açılır', (WidgetTester tester) async {
    await tester.pumpWidget(const UyduBulProApp());
    await tester.pump();

    expect(find.text('AR Gökyüzü'), findsOneWidget);
    expect(find.text('Pusula & LNB'), findsOneWidget);
    expect(find.text('Frekans Ara'), findsOneWidget);
  });
}
