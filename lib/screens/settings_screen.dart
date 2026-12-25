import 'package:flutter/material.dart';
import '../l10n/app_strings.dart';
import '../services/app_settings.dart';
import '../services/satfinder_audio_service.dart';
import '../widgets/visual_guide_sheet.dart';

/// SatAlign Pro Global Ayarlar Ekranı:
/// - 9 Dil + Cihaz Dili (Otomatik)
/// - Koyu / Açık / Sistem Görünüm Modu
/// - 5 Farklı Renk Teması (Canlı Önizlemeli)
/// - Usta Ayarları (Offset Çanak Açısı, Bip Sesi, Titreşim)
/// - Görselli Kullanım Kılavuzu kısayolu
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: appSettings,
      builder: (context, _) {
        final theme = Theme.of(context);
        final accent = theme.colorScheme.primary;
        final isDark = theme.brightness == Brightness.dark;
        final cardBg = isDark ? const Color(0xFF131D33) : Colors.white;
        final borderCol = accent.withOpacity(isDark ? 0.22 : 0.25);

        return Scaffold(
          appBar: AppBar(
            title: Text(appSettings.t('settings_title')),
          ),
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              // 1. DİL SEÇİMİ
              _sectionHeader(context, Icons.translate, appSettings.t('sec_language')),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: cardBg,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: borderCol),
                ),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: AppStrings.languages.map((lang) {
                    final selected = appSettings.languagePref == lang.code;
                    final label = lang.code == 'system'
                        ? '${lang.flag} ${appSettings.t('lang_auto')}'
                        : '${lang.flag} ${lang.nativeName}';
                    return ChoiceChip(
                      label: Text(label, style: const TextStyle(fontSize: 12.5)),
                      selected: selected,
                      onSelected: (_) => appSettings.setLanguagePref(lang.code),
                    );
                  }).toList(),
                ),
              ),
              const SizedBox(height: 18),

              // 2. KOYU / AÇIK / SİSTEM MODU
              _sectionHeader(context, Icons.brightness_6, appSettings.t('sec_appearance')),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: cardBg,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: borderCol),
                ),
                child: SegmentedButton<ThemeMode>(
                  segments: [
                    ButtonSegment(
                      value: ThemeMode.dark,
                      icon: const Icon(Icons.dark_mode, size: 18),
                      label: Text(appSettings.t('mode_dark')),
                    ),
                    ButtonSegment(
                      value: ThemeMode.light,
                      icon: const Icon(Icons.light_mode, size: 18),
                      label: Text(appSettings.t('mode_light')),
                    ),
                    ButtonSegment(
                      value: ThemeMode.system,
                      icon: const Icon(Icons.phone_iphone, size: 18),
                      label: Text(appSettings.t('mode_system')),
                    ),
                  ],
                  selected: {appSettings.themeMode},
                  onSelectionChanged: (s) => appSettings.setThemeMode(s.first),
                ),
              ),
              const SizedBox(height: 18),

              // 3. RENK TEMALARI
              _sectionHeader(context, Icons.palette, appSettings.t('sec_theme')),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: cardBg,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: borderCol),
                ),
                child: Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: AppSettingsController.themePresets.map((preset) {
                    final selected = appSettings.accentThemeId == preset.id;
                    return InkWell(
                      borderRadius: BorderRadius.circular(14),
                      onTap: () => appSettings.setAccentTheme(preset.id),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 200),
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                        decoration: BoxDecoration(
                          color: selected
                              ? preset.seedColor.withOpacity(0.18)
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: selected
                                ? preset.seedColor
                                : theme.colorScheme.onSurface.withOpacity(0.16),
                            width: selected ? 2 : 1,
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 18,
                              height: 18,
                              decoration: BoxDecoration(
                                color: preset.seedColor,
                                shape: BoxShape.circle,
                              ),
                              child: selected
                                  ? const Icon(Icons.check, size: 12, color: Colors.black)
                                  : null,
                            ),
                            const SizedBox(width: 8),
                            Text(
                              appSettings.t(preset.nameKey),
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: selected ? FontWeight.bold : FontWeight.normal,
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ),
              const SizedBox(height: 18),

              // 4. USTA AYARLARI
              _sectionHeader(context, Icons.build_circle_outlined, appSettings.t('sec_installer')),
              Container(
                decoration: BoxDecoration(
                  color: cardBg,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: borderCol),
                ),
                child: Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            appSettings.t('offset_angle'),
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            appSettings.t('offset_sub'),
                            style: TextStyle(
                              fontSize: 12,
                              color: theme.colorScheme.onSurface.withOpacity(0.65),
                            ),
                          ),
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 8,
                            children: [22.0, 24.0, 26.0, 0.0].map((deg) {
                              final label = deg == 0.0 ? '0° (LNB)' : '${deg.toInt()}° Offset';
                              return ChoiceChip(
                                label: Text(label, style: const TextStyle(fontSize: 12)),
                                selected: appSettings.defaultDishOffsetDeg == deg,
                                onSelected: (_) => appSettings.setDefaultDishOffset(deg),
                              );
                            }).toList(),
                          ),
                        ],
                      ),
                    ),
                    const Divider(height: 1),
                    SwitchListTile(
                      secondary: Icon(Icons.volume_up, color: accent),
                      title: Text(appSettings.t('beep_sound')),
                      subtitle: Text(
                        appSettings.t('beep_sub'),
                        style: const TextStyle(fontSize: 12),
                      ),
                      value: appSettings.beepEnabled,
                      onChanged: (v) {
                        appSettings.setBeepEnabled(v);
                        if (v) SatfinderAudioService.instance.playLockConfirmed();
                      },
                    ),
                    if (appSettings.beepEnabled)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                        child: SegmentedButton<String>(
                          segments: [
                            ButtonSegment(
                              value: 'satfinder',
                              icon: const Icon(Icons.graphic_eq, size: 16),
                              label: Text(appSettings.t('sound_satfinder'), style: const TextStyle(fontSize: 12)),
                            ),
                            ButtonSegment(
                              value: 'classic',
                              icon: const Icon(Icons.touch_app, size: 16),
                              label: Text(appSettings.t('sound_classic'), style: const TextStyle(fontSize: 12)),
                            ),
                          ],
                          selected: {appSettings.soundStyle},
                          onSelectionChanged: (s) async {
                            await appSettings.setSoundStyle(s.first);
                            SatfinderAudioService.instance.playLockConfirmed();
                          },
                        ),
                      ),
                    const Divider(height: 1),
                    SwitchListTile(
                      secondary: Icon(Icons.vibration, color: accent),
                      title: Text(appSettings.t('haptic_fb')),
                      subtitle: Text(
                        appSettings.t('haptic_sub'),
                        style: const TextStyle(fontSize: 12),
                      ),
                      value: appSettings.hapticEnabled,
                      onChanged: (v) => appSettings.setHapticEnabled(v),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),

              // 5. REHBER & HAKKINDA
              _sectionHeader(context, Icons.help_outline, appSettings.t('sec_help')),
              Container(
                decoration: BoxDecoration(
                  color: cardBg,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: borderCol),
                ),
                child: Column(
                  children: [
                    ListTile(
                      leading: Icon(Icons.menu_book_rounded, color: accent),
                      title: Text(
                        appSettings.t('open_guide'),
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      subtitle: Text(
                        appSettings.t('open_guide_sub'),
                        style: const TextStyle(fontSize: 12),
                      ),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => showVisualGuideSheet(context, initialPage: 0),
                    ),
                    const Divider(height: 1),
                    ListTile(
                      leading: Icon(Icons.satellite_alt, color: accent),
                      title: Text(appSettings.t('about_app')),
                      subtitle: const Text('Developed by DARG Studio • v1.2.0'),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
            ],
          ),
        );
      },
    );
  }

  Widget _sectionHeader(BuildContext context, IconData icon, String title) {
    final accent = Theme.of(context).colorScheme.primary;
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 8),
      child: Row(
        children: [
          Icon(icon, size: 18, color: accent),
          const SizedBox(width: 6),
          Text(
            title,
            style: TextStyle(
              color: accent,
              fontWeight: FontWeight.bold,
              fontSize: 13.5,
            ),
          ),
        ],
      ),
    );
  }
}
