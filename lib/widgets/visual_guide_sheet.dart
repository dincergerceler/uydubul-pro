import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../services/app_settings.dart';

/// Herhangi bir sekmeden açılabilen 5 sayfalık çizimli/görselli kullanım kılavuzu.
void showVisualGuideSheet(BuildContext context, {int initialPage = 0}) {
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _VisualGuideSheet(initialPage: initialPage),
  );
}

class _VisualGuideSheet extends StatefulWidget {
  const _VisualGuideSheet({required this.initialPage});

  final int initialPage;

  @override
  State<_VisualGuideSheet> createState() => _VisualGuideSheetState();
}

class _VisualGuideSheetState extends State<_VisualGuideSheet> {
  late final PageController _pageCtrl;
  late int _currentPage;

  @override
  void initState() {
    super.initState();
    _currentPage = widget.initialPage.clamp(0, 4);
    _pageCtrl = PageController(initialPage: _currentPage);
  }

  @override
  void dispose() {
    _pageCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accent = theme.colorScheme.primary;
    final isDark = theme.brightness == Brightness.dark;
    final bg = isDark ? const Color(0xFF0F172A) : Colors.white;

    final pages = [
      (
        appSettings.t('guide_1_title'),
        appSettings.t('guide_1_desc'),
        _GuideArtwork(stepIndex: 0, accent: accent, isDark: isDark),
      ),
      (
        appSettings.t('guide_2_title'),
        appSettings.t('guide_2_desc'),
        _GuideArtwork(stepIndex: 1, accent: accent, isDark: isDark),
      ),
      (
        appSettings.t('guide_3_title'),
        appSettings.t('guide_3_desc'),
        _GuideArtwork(stepIndex: 2, accent: accent, isDark: isDark),
      ),
      (
        appSettings.t('guide_4_title'),
        appSettings.t('guide_4_desc'),
        _GuideArtwork(stepIndex: 3, accent: accent, isDark: isDark),
      ),
      (
        appSettings.t('guide_5_title'),
        appSettings.t('guide_5_desc'),
        _GuideArtwork(stepIndex: 4, accent: accent, isDark: isDark),
      ),
    ];

    return Container(
      height: MediaQuery.of(context).size.height * 0.78,
      decoration: BoxDecoration(
        color: bg,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        border: Border.all(color: accent.withOpacity(0.28)),
      ),
      child: Column(
        children: [
          const SizedBox(height: 10),
          Container(
            width: 44,
            height: 4,
            decoration: BoxDecoration(
              color: theme.colorScheme.onSurface.withOpacity(0.24),
              borderRadius: BorderRadius.circular(4),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 12, 10, 6),
            child: Row(
              children: [
                Icon(Icons.menu_book_rounded, color: accent),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    appSettings.t('guide_title'),
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close),
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
          ),
          Expanded(
            child: PageView.builder(
              controller: _pageCtrl,
              itemCount: pages.length,
              onPageChanged: (i) => setState(() => _currentPage = i),
              itemBuilder: (_, idx) {
                final (title, desc, artwork) = pages[idx];
                return SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                  child: Column(
                    children: [
                      Container(
                        height: 225,
                        width: double.infinity,
                        decoration: BoxDecoration(
                          color: isDark
                              ? const Color(0xFF0A101E)
                              : const Color(0xFFF1F5F9),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: accent.withOpacity(0.28)),
                        ),
                        child: artwork,
                      ),
                      const SizedBox(height: 18),
                      Text(
                        title,
                        textAlign: TextAlign.center,
                        style: theme.textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.bold,
                          fontSize: 19,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        desc,
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          height: 1.5,
                          color: theme.colorScheme.onSurface.withOpacity(0.82),
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
          // Sayfa noktaları + İleri / Anladım butonu
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 18),
            child: Row(
              children: [
                Row(
                  children: List.generate(
                    pages.length,
                    (i) => AnimatedContainer(
                      duration: const Duration(milliseconds: 220),
                      margin: const EdgeInsets.only(right: 6),
                      width: _currentPage == i ? 22 : 8,
                      height: 8,
                      decoration: BoxDecoration(
                        color: _currentPage == i
                            ? accent
                            : theme.colorScheme.onSurface.withOpacity(0.22),
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                  ),
                ),
                const Spacer(),
                FilledButton.icon(
                  onPressed: () {
                    if (_currentPage < pages.length - 1) {
                      _pageCtrl.nextPage(
                        duration: const Duration(milliseconds: 280),
                        curve: Curves.easeOutCubic,
                      );
                    } else {
                      Navigator.pop(context);
                    }
                  },
                  icon: Icon(
                    _currentPage < pages.length - 1
                        ? Icons.arrow_forward
                        : Icons.check,
                    size: 18,
                  ),
                  label: Text(
                    _currentPage < pages.length - 1
                        ? appSettings.t('next')
                        : appSettings.t('done'),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Hassas Ayar ekranının içine gömülen canlı "Telefonu Nereye Yaslamalı?" şeması.
class DishPlacementDiagram extends StatelessWidget {
  const DishPlacementDiagram({
    super.key,
    required this.isLnbMode,
    required this.dishOffsetDeg,
  });

  final bool isLnbMode;
  final double dishOffsetDeg;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accent = theme.colorScheme.primary;
    final isDark = theme.brightness == Brightness.dark;

    final hint = isLnbMode
        ? appSettings.t('place_lnb_hint')
        : (dishOffsetDeg == 0.0
            ? appSettings.t('place_dish_0')
            : appSettings.t('place_dish_22'));

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF101B30) : const Color(0xFFEEF4FB),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: accent.withOpacity(0.28)),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 112,
            height: 84,
            child: CustomPaint(
              painter: _MiniPlacementPainter(
                isLnbMode: isLnbMode,
                isArmMode: dishOffsetDeg == 0.0,
                accent: accent,
                isDark: isDark,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  appSettings.t('place_phone_title'),
                  style: TextStyle(
                    color: accent,
                    fontWeight: FontWeight.bold,
                    fontSize: 12.5,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  hint,
                  style: TextStyle(
                    fontSize: 11.5,
                    height: 1.35,
                    color: theme.colorScheme.onSurface.withOpacity(0.82),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _MiniPlacementPainter extends CustomPainter {
  const _MiniPlacementPainter({
    required this.isLnbMode,
    required this.isArmMode,
    required this.accent,
    required this.isDark,
  });

  final bool isLnbMode;
  final bool isArmMode;
  final Color accent;
  final bool isDark;

  @override
  void paint(Canvas canvas, Size size) {
    final metal = isDark ? Colors.white70 : const Color(0xFF334155);
    final paintMetal = Paint()
      ..color = metal
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.6
      ..strokeCap = StrokeCap.round;

    if (isLnbMode) {
      // Çanak ön görünümü + LNB + telefon yaslama
      final center = Offset(size.width * 0.5, size.height * 0.5);
      canvas.drawCircle(
        center,
        30,
        Paint()
          ..color = metal.withOpacity(0.35)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2,
      );
      // LNB gövdesi (hafif eğik)
      canvas.save();
      canvas.translate(center.dx, center.dy);
      canvas.rotate(-0.26);
      canvas.drawCircle(
        Offset.zero,
        10,
        Paint()..color = accent.withOpacity(0.28),
      );
      canvas.drawCircle(Offset.zero, 10, paintMetal);
      // Kablo
      canvas.drawLine(const Offset(0, 10), const Offset(0, 26), paintMetal);
      // Telefon üst/yan kenarı LNB'ye yaslı
      final phoneRect = RRect.fromRectAndRadius(
        const Rect.fromLTWH(-20, -24, 40, 11),
        const Radius.circular(3),
      );
      canvas.drawRRect(phoneRect, Paint()..color = Colors.greenAccent);
      canvas.restore();
      return;
    }

    // Yan görünüm: direk + çanak + LNB kolu + telefon
    final poleX = size.width * 0.28;
    canvas.drawLine(
      Offset(poleX, size.height * 0.92),
      Offset(poleX, size.height * 0.36),
      paintMetal,
    );

    // Çanak eğrisi
    final dishPath = Path()
      ..moveTo(size.width * 0.36, size.height * 0.14)
      ..quadraticBezierTo(
        size.width * 0.26,
        size.height * 0.45,
        size.width * 0.44,
        size.height * 0.72,
      );
    canvas.drawPath(dishPath, paintMetal..strokeWidth = 3.2);

    // LNB kolu + LNB kafası
    final armStart = Offset(size.width * 0.41, size.height * 0.65);
    final armEnd = Offset(size.width * 0.80, size.height * 0.50);
    canvas.drawLine(armStart, armEnd, paintMetal..strokeWidth = 2.4);
    canvas.drawCircle(armEnd, 5, Paint()..color = accent);

    // Telefon konumu (yeşil vurgulu)
    canvas.save();
    if (isArmMode) {
      // LNB kolunun üstünde düz
      canvas.translate(size.width * 0.59, size.height * 0.54);
      canvas.rotate(-0.37);
      final r = RRect.fromRectAndRadius(
        const Rect.fromLTWH(-15, -9, 30, 8),
        const Radius.circular(2.5),
      );
      canvas.drawRRect(r, Paint()..color = Colors.greenAccent);
    } else {
      // Çanağın arka düz bracketına yaslı
      canvas.translate(size.width * 0.24, size.height * 0.43);
      canvas.rotate(-0.18);
      final r = RRect.fromRectAndRadius(
        const Rect.fromLTWH(-5, -16, 9, 32),
        const Radius.circular(2.5),
      );
      canvas.drawRRect(r, Paint()..color = Colors.greenAccent);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _MiniPlacementPainter oldDelegate) =>
      oldDelegate.isLnbMode != isLnbMode ||
      oldDelegate.isArmMode != isArmMode ||
      oldDelegate.accent != accent ||
      oldDelegate.isDark != isDark;
}

/// 5 sayfalık görselli kılavuzun vektör illüstrasyonları.
class _GuideArtwork extends StatelessWidget {
  const _GuideArtwork({
    required this.stepIndex,
    required this.accent,
    required this.isDark,
  });

  final int stepIndex;
  final Color accent;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _GuideArtworkPainter(
        stepIndex: stepIndex,
        accent: accent,
        isDark: isDark,
      ),
    );
  }
}

class _GuideArtworkPainter extends CustomPainter {
  const _GuideArtworkPainter({
    required this.stepIndex,
    required this.accent,
    required this.isDark,
  });

  final int stepIndex;
  final Color accent;
  final bool isDark;

  @override
  void paint(Canvas canvas, Size size) {
    final fg = isDark ? Colors.white : const Color(0xFF0F172A);
    final muted = fg.withOpacity(0.45);

    switch (stepIndex) {
      case 0:
        _paintArSun(canvas, size, fg, muted);
        break;
      case 1:
        _paintDishClinometer(canvas, size, fg, muted);
        break;
      case 2:
        _paintLnbClock(canvas, size, fg, muted);
        break;
      case 3:
        _paintObstacle(canvas, size, fg, muted);
        break;
      default:
        _paintFreqAndLedger(canvas, size, fg, muted);
        break;
    }
  }

  void _paintArSun(Canvas canvas, Size size, Color fg, Color muted) {
    // Gökyüzü uydu yayı
    final arcPath = Path()
      ..moveTo(size.width * 0.1, size.height * 0.65)
      ..quadraticBezierTo(
        size.width * 0.5,
        size.height * 0.08,
        size.width * 0.9,
        size.height * 0.65,
      );
    canvas.drawPath(
      arcPath,
      Paint()
        ..color = accent.withOpacity(0.65)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4,
    );

    // Güneş
    final sunCenter = Offset(size.width * 0.28, size.height * 0.34);
    canvas.drawCircle(
      sunCenter,
      20,
      Paint()..color = Colors.amber.withOpacity(0.22),
    );
    canvas.drawCircle(sunCenter, 12, Paint()..color = Colors.amber);

    // Hedef uydu + nişangah
    final satCenter = Offset(size.width * 0.64, size.height * 0.36);
    canvas.drawCircle(
      satCenter,
      22,
      Paint()
        ..color = Colors.greenAccent
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2,
    );
    canvas.drawCircle(satCenter, 7, Paint()..color = Colors.greenAccent);

    // Telefon çerçevesi (altta)
    final phone = RRect.fromRectAndRadius(
      Rect.fromCenter(
        center: Offset(size.width * 0.5, size.height * 0.78),
        width: 52,
        height: 70,
      ),
      const Radius.circular(10),
    );
    canvas.drawRRect(
      phone,
      Paint()
        ..color = accent.withOpacity(0.18)
        ..style = PaintingStyle.fill,
    );
    canvas.drawRRect(
      phone,
      Paint()
        ..color = fg
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
  }

  void _paintDishClinometer(Canvas canvas, Size size, Color fg, Color muted) {
    final stroke = Paint()
      ..color = fg
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;

    // Direk
    final poleX = size.width * 0.34;
    canvas.drawLine(
      Offset(poleX, size.height * 0.88),
      Offset(poleX, size.height * 0.35),
      stroke,
    );

    // Parabol çanak
    final dish = Path()
      ..moveTo(size.width * 0.44, size.height * 0.16)
      ..quadraticBezierTo(
        size.width * 0.30,
        size.height * 0.48,
        size.width * 0.50,
        size.height * 0.74,
      );
    canvas.drawPath(dish, stroke..strokeWidth = 4);

    // LNB kolu
    final armStart = Offset(size.width * 0.47, size.height * 0.66);
    final armEnd = Offset(size.width * 0.78, size.height * 0.48);
    canvas.drawLine(armStart, armEnd, stroke..strokeWidth = 2.6);
    canvas.drawCircle(armEnd, 8, Paint()..color = accent);

    // Çanak arkası telefon (22°/24°)
    canvas.save();
    canvas.translate(size.width * 0.28, size.height * 0.45);
    canvas.rotate(-0.18);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(-7, -24, 14, 48),
        const Radius.circular(4),
      ),
      Paint()..color = Colors.greenAccent,
    );
    canvas.restore();

    // LNB kolu üstü alternatif telefon (0°)
    canvas.save();
    canvas.translate(size.width * 0.63, size.height * 0.53);
    canvas.rotate(-0.48);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(-20, -10, 40, 10),
        const Radius.circular(3),
      ),
      Paint()..color = Colors.amberAccent.withOpacity(0.85),
    );
    canvas.restore();

    _drawBadge(canvas, Offset(size.width * 0.14, size.height * 0.16), '22°/24°', Colors.greenAccent);
    _drawBadge(canvas, Offset(size.width * 0.68, size.height * 0.72), '0° LNB', Colors.amberAccent);
  }

  void _paintLnbClock(Canvas canvas, Size size, Color fg, Color muted) {
    final c = Offset(size.width * 0.5, size.height * 0.5);
    final r = size.height * 0.36;

    // Saat kadranı
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..color = muted
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2,
    );

    for (int i = 0; i < 12; i++) {
      final a = (i * 30 - 90) * math.pi / 180;
      canvas.drawLine(
        Offset(c.dx + math.cos(a) * (r - 8), c.dy + math.sin(a) * (r - 8)),
        Offset(c.dx + math.cos(a) * r, c.dy + math.sin(a) * r),
        Paint()
          ..color = i == 6 ? Colors.greenAccent : muted
          ..strokeWidth = i % 3 == 0 ? 3 : 1.5,
      );
    }

    // LNB dönüşü (saat 5:30 yönünde)
    canvas.save();
    canvas.translate(c.dx, c.dy);
    canvas.rotate(-0.35);
    canvas.drawCircle(Offset.zero, 18, Paint()..color = accent.withOpacity(0.25));
    canvas.drawCircle(
      Offset.zero,
      18,
      Paint()
        ..color = accent
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.6,
    );
    canvas.drawLine(
      const Offset(0, 18),
      const Offset(0, 56),
      Paint()
        ..color = Colors.greenAccent
        ..strokeWidth = 5
        ..strokeCap = StrokeCap.round,
    );
    canvas.restore();
  }

  void _paintObstacle(Canvas canvas, Size size, Color fg, Color muted) {
    final groundY = size.height * 0.84;
    canvas.drawLine(
      Offset(18, groundY),
      Offset(size.width - 18, groundY),
      Paint()
        ..color = muted
        ..strokeWidth = 2,
    );

    // Çanak
    final dish = Offset(size.width * 0.16, groundY - 14);
    canvas.drawCircle(dish, 10, Paint()..color = accent);

    // Karşı bina
    final bRect = Rect.fromLTWH(size.width * 0.56, groundY - 82, 48, 82);
    canvas.drawRect(bRect, Paint()..color = muted.withOpacity(0.35));
    canvas.drawRect(
      bRect,
      Paint()
        ..color = fg.withOpacity(0.7)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );

    // Sinyal ışını (bina üstünden yeşil geçiş)
    canvas.drawLine(
      dish,
      Offset(size.width * 0.88, size.height * 0.14),
      Paint()
        ..color = Colors.greenAccent
        ..strokeWidth = 3.2
        ..strokeCap = StrokeCap.round,
    );
    _drawBadge(canvas, Offset(size.width * 0.52, size.height * 0.16), '1 kat ≈ 3m', Colors.greenAccent);
  }

  void _paintFreqAndLedger(Canvas canvas, Size size, Color fg, Color muted) {
    // Sol kart: Frekans ↻
    final left = RRect.fromRectAndRadius(
      Rect.fromLTWH(size.width * 0.10, size.height * 0.22, size.width * 0.36, size.height * 0.56),
      const Radius.circular(14),
    );
    canvas.drawRRect(left, Paint()..color = accent.withOpacity(0.16));
    canvas.drawRRect(
      left,
      Paint()
        ..color = accent
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
    _drawBadge(canvas, Offset(size.width * 0.15, size.height * 0.44), '8.800+ TV', accent);

    // Sağ kart: Defter + WhatsApp
    final right = RRect.fromRectAndRadius(
      Rect.fromLTWH(size.width * 0.54, size.height * 0.22, size.width * 0.36, size.height * 0.56),
      const Radius.circular(14),
    );
    canvas.drawRRect(right, Paint()..color = Colors.greenAccent.withOpacity(0.14));
    canvas.drawRRect(
      right,
      Paint()
        ..color = Colors.greenAccent
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
    _drawBadge(canvas, Offset(size.width * 0.58, size.height * 0.44), '✓ WhatsApp', Colors.greenAccent);
  }

  void _drawBadge(Canvas canvas, Offset pos, String text, Color color) {
    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          color: color,
          fontSize: 12,
          fontWeight: FontWeight.bold,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, pos);
  }

  @override
  bool shouldRepaint(covariant _GuideArtworkPainter oldDelegate) =>
      oldDelegate.stepIndex != stepIndex ||
      oldDelegate.accent != accent ||
      oldDelegate.isDark != isDark;
}
