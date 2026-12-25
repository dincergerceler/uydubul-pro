import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uydubul_pro/main.dart';
import 'package:uydubul_pro/services/app_settings.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('SatAlign Pro 5 sekmesi Türkçe ve İngilizce sorunsuz açılır', (WidgetTester tester) async {
    await appSettings.setLanguagePref('tr');
    await tester.pumpWidget(const UyduBulProApp(showIntro: false));
    await tester.pump();

    expect(find.text('AR'), findsOneWidget);
    expect(find.text('Pusula'), findsOneWidget);
    expect(find.text('Frekans'), findsOneWidget);
    expect(find.text('Hassas'), findsOneWidget);
    expect(find.text('Defter'), findsOneWidget);

    await appSettings.setLanguagePref('en');
    await tester.pump();
    expect(find.text('Compass'), findsOneWidget);
    expect(find.text('Align'), findsOneWidget);

    await appSettings.setThemeMode(ThemeMode.light);
    await appSettings.setAccentTheme('emerald');
    await tester.pump();
    expect(appSettings.themeMode, ThemeMode.light);
    expect(appSettings.accentThemeId, 'emerald');

    // Reset to defaults
    await appSettings.setLanguagePref('system');
    await appSettings.setThemeMode(ThemeMode.dark);
    await appSettings.setAccentTheme('cyan');
  });

  testWidgets('Global açılış introsu çerçevesiz uydu logosu ve SATALIGN PRO başlığını gösterir', (WidgetTester tester) async {
    await tester.pumpWidget(const UyduBulProApp(showIntro: true));
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.byKey(const Key('intro_satellite_logo')), findsOneWidget);
    expect(find.text('SATALIGN PRO'), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 2000));
    await tester.pump(const Duration(milliseconds: 600));
  });
}
