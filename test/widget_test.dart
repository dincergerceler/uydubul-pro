import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:uydubul_pro/main.dart';

void main() {
  testWidgets('UyduBul Pro 5 sekmesi sorunsuz açılır', (WidgetTester tester) async {
    await tester.pumpWidget(const UyduBulProApp(showIntro: false));
    await tester.pump();

    expect(find.text('AR'), findsOneWidget);
    expect(find.text('Pusula'), findsOneWidget);
    expect(find.text('Frekans'), findsOneWidget);
    expect(find.text('Araçlar'), findsOneWidget);
    expect(find.text('Defter'), findsOneWidget);
  });

  testWidgets('Sade yazısız açılış introsu çerçevesiz uydu logosunu gösterir', (WidgetTester tester) async {
    await tester.pumpWidget(const UyduBulProApp(showIntro: true));
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.byKey(const Key('intro_satellite_logo')), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 2000));
    await tester.pump(const Duration(milliseconds: 600));
  });
}
