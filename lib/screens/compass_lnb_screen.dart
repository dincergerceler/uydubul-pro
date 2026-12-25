import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_compass/flutter_compass.dart';
import '../data/channel_database.dart';
import '../models/satellite.dart';
import '../services/app_settings.dart';
import '../services/satellite_math.dart';
import '../widgets/visual_guide_sheet.dart';
import 'settings_screen.dart';

/// Sadeleştirilmiş, herkesin 2 saniyede anlayacağı Pusula & Saat Kadranlı LNB Ayar Ekranı.
class CompassLnbScreen extends StatefulWidget {
  const CompassLnbScreen({
    super.key,
    required this.userLat,
    required this.userLon,
    required this.locationLabel,
    required this.selectedSatellite,
    required this.onSelectSatellite,
    required this.onSelectCity,
    required this.onRequestGps,
  });

  final double userLat;
  final double userLon;
  final String locationLabel;
  final SatelliteInfo selectedSatellite;
  final ValueChanged<SatelliteInfo> onSelectSatellite;
  final ValueChanged<CityPreset> onSelectCity;
  final VoidCallback onRequestGps;

  @override
  State<CompassLnbScreen> createState() => _CompassLnbScreenState();
}

class _CompassLnbScreenState extends State<CompassLnbScreen> {
  final ValueNotifier<double> _headingNotifier = ValueNotifier(0.0);
  StreamSubscription<CompassEvent>? _compassSub;

  @override
  void initState() {
    super.initState();
    final isMobile = !kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.iOS ||
            defaultTargetPlatform == TargetPlatform.android);
    if (isMobile) {
      _compassSub = FlutterCompass.events?.listen((e) {
        if (!mounted || e.heading == null) return;
        final delta = SatelliteMath.shortestAngleDelta(_headingNotifier.value, e.heading!);
        if (delta.abs() < 0.4) return;
        _headingNotifier.value = (_headingNotifier.value + delta * 0.25 + 360) % 360;
      });
    }
  }

  @override
  void dispose() {
    _compassSub?.cancel();
    _headingNotifier.dispose();
    super.dispose();
  }

  /// LNB Skew açısını herkesin anladığı saat yönüne çevirir (0° = Saat 6:00).
  String _clockPositionText(double skewDeg) {
    // 30 derece = 1 saat; 6:00'dan itibaren (negatif = saat yönünün tersine -> 5:30/5:00, pozitif = saat yönünde -> 6:30/7:00)
    // Çanağın karşısında durup LNB'ye bakarken: kablo aşağı (6 yönü) bakar.
    // Negatif açı (saat yönünün tersine) -> kablo SAĞA (Saat 5:30 / 5:00) kayar.
    // Pozitif açı (saat yönünde) -> kablo SOLA (Saat 6:30 / 7:00) kayar.
    final totalMinutes = (360 + skewDeg * 2.0).round(); // 1° = 2 dakika
    final hours = (totalMinutes ~/ 60) % 12;
    final mins = totalMinutes % 60;
    final displayHour = hours == 0 ? 12 : hours;
    final minStr = mins.toString().padLeft(2, '0');
    return 'Saat $displayHour:$minStr';
  }

  String _simpleLnbGuide(double skewDeg) {
    final absDeg = skewDeg.abs().toStringAsFixed(0);
    if (skewDeg.abs() < 1.5) {
      return 'LNB kablosu tam aşağı (Saat 6:00) düz baksın.';
    }
    final clock = _clockPositionText(skewDeg);
    if (skewDeg < 0) {
      return 'Çanağın karşısında dur → LNB kablosunu SAĞA ($clock yönüne, $absDeg°) çevir.';
    }
    return 'Çanağın karşısında dur → LNB kablosunu SOLA ($clock yönüne, $absDeg°) çevir.';
  }

  @override
  Widget build(BuildContext context) {
    final angles = SatelliteMath.calculateLookAngles(
      userLatDeg: widget.userLat,
      userLonDeg: widget.userLon,
      satLonDeg: widget.selectedSatellite.longitudeDeg,
    );

    return Scaffold(
      appBar: AppBar(
        title: Text('${appSettings.t('tab_compass')} & LNB'),
        actions: [
          IconButton(
            tooltip: 'GPS',
            icon: Icon(Icons.my_location, color: Theme.of(context).colorScheme.primary),
            onPressed: widget.onRequestGps,
          ),
          IconButton(
            tooltip: appSettings.t('guide_tooltip'),
            icon: const Icon(Icons.help_outline),
            onPressed: () => showVisualGuideSheet(context, initialPage: 2),
          ),
          IconButton(
            tooltip: appSettings.t('settings_tooltip'),
            icon: const Icon(Icons.settings_outlined),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const SettingsScreen()),
            ),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(14),
        children: [
          // Konum & Uydu Seçici
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFF131C31),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: Colors.white12),
            ),
            child: Column(
              children: [
                Row(
                  children: [
                    const Icon(Icons.location_on, color: Colors.cyanAccent, size: 18),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        widget.locationLabel,
                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600, fontSize: 13.5),
                      ),
                    ),
                    PopupMenuButton<CityPreset>(
                      color: const Color(0xFF1E293B),
                      onSelected: widget.onSelectCity,
                      itemBuilder: (_) => ChannelDatabase.cities
                          .map((c) => PopupMenuItem(value: c, child: Text(c.name)))
                          .toList(),
                      child: const Chip(
                        visualDensity: VisualDensity.compact,
                        label: Text('Şehir Seç', style: TextStyle(fontSize: 12)),
                        backgroundColor: Color(0xFF1E3A5F),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<SatelliteInfo>(
                  value: widget.selectedSatellite,
                  dropdownColor: const Color(0xFF1E293B),
                  decoration: InputDecoration(
                    isDense: true,
                    labelText: 'Ayarlanacak Uydu',
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                  items: ChannelDatabase.satellites
                      .map((s) => DropdownMenuItem(value: s, child: Text('${s.shortName} — ${s.region}', overflow: TextOverflow.ellipsis)))
                      .toList(),
                  onChanged: (s) {
                    if (s != null) widget.onSelectSatellite(s);
                  },
                ),
              ],
            ),
          ),

          const SizedBox(height: 14),

          // 1. BASİT ÇANAK YÖNÜ & EĞİM KARTI
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: const Color(0xFF131C31),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: Colors.cyanAccent.withOpacity(0.25)),
            ),
            child: Column(
              children: [
                const Text(
                  '1. ÇANAK YÖNÜ VE EĞİMİ',
                  style: TextStyle(color: Colors.cyanAccent, fontWeight: FontWeight.bold, fontSize: 13),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: 185,
                  height: 185,
                  child: CustomPaint(
                    painter: _SimpleCompassPainter(
                      headingNotifier: _headingNotifier,
                      targetAzimuthDeg: angles.azimuthDeg,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    _BigValueBox('Çanak Yönü', '${angles.azimuthDeg.toStringAsFixed(1)}°', Colors.cyanAccent),
                    const SizedBox(width: 10),
                    _BigValueBox('Çanak Eğimi', '${angles.elevationDeg.toStringAsFixed(1)}°', Colors.amberAccent),
                  ],
                ),
              ],
            ),
          ),

          const SizedBox(height: 14),

          // 2. SÜPER BASİT SAAT KADRANLI LNB DURUŞU
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: const Color(0xFF131C31),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: Colors.greenAccent.withOpacity(0.3)),
            ),
            child: Column(
              children: [
                const Text(
                  '2. LNB DURUŞU (ÇANAĞIN KARŞISINDAN BAKIŞ)',
                  style: TextStyle(color: Colors.greenAccent, fontWeight: FontWeight.bold, fontSize: 12.5),
                ),
                const SizedBox(height: 14),
                SizedBox(
                  width: 170,
                  height: 170,
                  child: CustomPaint(
                    painter: _ClockLnbPainter(skewDeg: angles.lnbSkewDeg),
                  ),
                ),
                const SizedBox(height: 12),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  decoration: BoxDecoration(
                    color: Colors.green.withOpacity(0.14),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Colors.greenAccent.withOpacity(0.45)),
                  ),
                  child: Column(
                    children: [
                      Text(
                        '${_clockPositionText(angles.lnbSkewDeg)}  (${angles.lnbSkewDeg.toStringAsFixed(1)}°)',
                        style: const TextStyle(color: Colors.amberAccent, fontSize: 18, fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        _simpleLnbGuide(angles.lnbSkewDeg),
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: Colors.white, fontSize: 13, height: 1.35),
                      ),
                    ],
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

class _BigValueBox extends StatelessWidget {
  const _BigValueBox(this.label, this.val, this.color);
  final String label;
  final String val;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          color: Colors.white.withOpacity(0.05),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          children: [
            Text(label, style: const TextStyle(color: Colors.white60, fontSize: 12)),
            const SizedBox(height: 2),
            Text(val, style: TextStyle(color: color, fontSize: 22, fontWeight: FontWeight.w800)),
          ],
        ),
      ),
    );
  }
}

class _SimpleCompassPainter extends CustomPainter {
  _SimpleCompassPainter({
    required this.headingNotifier,
    required this.targetAzimuthDeg,
  }) : super(repaint: headingNotifier);

  final ValueNotifier<double> headingNotifier;
  final double targetAzimuthDeg;

  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(size.width / 2, size.height / 2);
    final r = size.width * 0.44;

    canvas.drawCircle(c, r, Paint()..color = const Color(0xFF0A101E));
    canvas.drawCircle(
      c,
      r,
      Paint()..color = Colors.white24..style = PaintingStyle.stroke..strokeWidth = 2,
    );

    canvas.save();
    canvas.translate(c.dx, c.dy);
    canvas.rotate(-headingNotifier.value * math.pi / 180.0);

    const labels = {'K': 0.0, 'D': 90.0, 'G': 180.0, 'B': 270.0};
    labels.forEach((txt, deg) {
      final rad = (deg - 90) * math.pi / 180.0;
      final pos = Offset(math.cos(rad) * (r - 16), math.sin(rad) * (r - 16));
      final tp = TextPainter(
        text: TextSpan(
          text: txt,
          style: TextStyle(
            color: txt == 'K' ? Colors.redAccent : Colors.white70,
            fontWeight: FontWeight.bold,
            fontSize: 13,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, pos - Offset(tp.width / 2, tp.height / 2));
    });

    final satRad = (targetAzimuthDeg - 90) * math.pi / 180.0;
    final satEnd = Offset(math.cos(satRad) * (r - 8), math.sin(satRad) * (r - 8));
    canvas.drawLine(
      Offset.zero,
      satEnd,
      Paint()..color = Colors.amberAccent..strokeWidth = 4..strokeCap = StrokeCap.round,
    );
    canvas.drawCircle(satEnd, 7, Paint()..color = Colors.amberAccent);

    canvas.restore();
    canvas.drawCircle(c, 5.5, Paint()..color = Colors.cyanAccent);
  }

  @override
  bool shouldRepaint(covariant _SimpleCompassPainter oldDelegate) =>
      oldDelegate.targetAzimuthDeg != targetAzimuthDeg;
}

/// Saat kadranı (12, 5, 6, 7) üzerinde LNB'nin tam nasıl duracağını gösteren ultra-anlaşılır çizim.
class _ClockLnbPainter extends CustomPainter {
  _ClockLnbPainter({required this.skewDeg});
  final double skewDeg;

  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(size.width / 2, size.height / 2);
    final r = size.width * 0.44;

    // Arka plan çanak dairesi
    canvas.drawCircle(c, r, Paint()..color = const Color(0xFF0A101E));
    canvas.drawCircle(
      c,
      r,
      Paint()..color = Colors.white24..style = PaintingStyle.stroke..strokeWidth = 2,
    );

    // Saat işaretleri: 12 (üst), 6 (tam dik alt), 5 (sağ alt), 7 (sol alt)
    _drawClockLabel(canvas, c, r - 14, -90, '12', Colors.white38);
    _drawClockLabel(canvas, c, r - 14, 90, '6', Colors.white70);
    _drawClockLabel(canvas, c, r - 14, 60, '5', Colors.amberAccent);
    _drawClockLabel(canvas, c, r - 14, 120, '7', Colors.amberAccent);

    // Kesikli dik 6:00 referans çizgisi
    canvas.drawLine(
      c,
      Offset(c.dx, c.dy + r - 26),
      Paint()..color = Colors.white24..strokeWidth = 1.5,
    );

    // LNB Gövdesi + Alt Kablo Çıkışı (skewDeg kadar dönmüş)
    canvas.save();
    canvas.translate(c.dx, c.dy);
    canvas.rotate(skewDeg * math.pi / 180.0);

    // LNB alt bağlantı boynu & kablo
    canvas.drawRRect(
      RRect.fromRectAndRadius(const Rect.fromLTWH(-7, 14, 14, 42), const Radius.circular(6)),
      Paint()..color = Colors.amberAccent,
    );
    // F-konnektör ucu
    canvas.drawRRect(
      RRect.fromRectAndRadius(const Rect.fromLTWH(-5, 52, 10, 12), const Radius.circular(3)),
      Paint()..color = Colors.white70,
    );

    // LNB Yuvarlak Kafa
    canvas.drawCircle(Offset.zero, 22, Paint()..color = const Color(0xFF1E293B));
    canvas.drawCircle(
      Offset.zero,
      22,
      Paint()..color = Colors.greenAccent..style = PaintingStyle.stroke..strokeWidth = 3,
    );
    canvas.drawCircle(Offset.zero, 10, Paint()..color = Colors.white.withOpacity(0.85));

    canvas.restore();
  }

  void _drawClockLabel(Canvas canvas, Offset c, double radius, double deg, String text, Color color) {
    final rad = deg * math.pi / 180.0;
    final pos = Offset(c.dx + math.cos(rad) * radius, c.dy + math.sin(rad) * radius);
    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(color: color, fontSize: 13, fontWeight: FontWeight.bold),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, pos - Offset(tp.width / 2, tp.height / 2));
  }

  @override
  bool shouldRepaint(covariant _ClockLnbPainter oldDelegate) => oldDelegate.skewDeg != skewDeg;
}
