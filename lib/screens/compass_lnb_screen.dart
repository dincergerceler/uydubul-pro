import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_compass/flutter_compass.dart';
import '../data/channel_database.dart';
import '../models/satellite.dart';
import '../services/satellite_math.dart';

/// Uydu ustaları için Pusula (Azimuth), Çanak Yükseklik (Elevation) ve Görsel LNB Skew Ayar Ekranı.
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
  double _headingDeg = 0.0;
  StreamSubscription<CompassEvent>? _compassSub;

  @override
  void initState() {
    super.initState();
    final isMobile = !kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.iOS ||
            defaultTargetPlatform == TargetPlatform.android);
    if (isMobile) {
      _compassSub = FlutterCompass.events?.listen((e) {
        if (mounted && e.heading != null) {
          setState(() => _headingDeg = e.heading!);
        }
      });
    }
  }

  @override
  void dispose() {
    _compassSub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final angles = SatelliteMath.calculateLookAngles(
      userLatDeg: widget.userLat,
      userLonDeg: widget.userLon,
      satLonDeg: widget.selectedSatellite.longitudeDeg,
    );

    return Scaffold(
      backgroundColor: const Color(0xFF0A101E),
      appBar: AppBar(
        backgroundColor: const Color(0xFF0F172A),
        title: const Text('Pusula & LNB Skew Ayarı'),
        actions: [
          IconButton(
            tooltip: 'GPS Konumu Güncelle',
            icon: const Icon(Icons.my_location, color: Colors.cyanAccent),
            onPressed: widget.onRequestGps,
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // Konum & Uydu Seçici Kartı
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: const Color(0xFF131C31),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: Colors.white12),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.location_on, color: Colors.cyanAccent, size: 18),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        '${widget.locationLabel} (${widget.userLat.toStringAsFixed(2)}°N, ${widget.userLon.toStringAsFixed(2)}°E)',
                        style: const TextStyle(color: Colors.white70, fontSize: 13),
                      ),
                    ),
                    PopupMenuButton<CityPreset>(
                      tooltip: 'Şehir Seç',
                      color: const Color(0xFF1E293B),
                      onSelected: widget.onSelectCity,
                      itemBuilder: (_) => ChannelDatabase.cities
                          .map((c) => PopupMenuItem(value: c, child: Text(c.name)))
                          .toList(),
                      child: const Chip(
                        label: Text('Şehir Seç', style: TextStyle(fontSize: 12)),
                        backgroundColor: Color(0xFF1E3A5F),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<SatelliteInfo>(
                  value: widget.selectedSatellite,
                  dropdownColor: const Color(0xFF1E293B),
                  decoration: InputDecoration(
                    labelText: 'Hedef Uydu',
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  ),
                  items: ChannelDatabase.satellites
                      .map((s) => DropdownMenuItem(value: s, child: Text('${s.shortName} — ${s.name}')))
                      .toList(),
                  onChanged: (s) {
                    if (s != null) widget.onSelectSatellite(s);
                  },
                ),
              ],
            ),
          ),

          const SizedBox(height: 18),

          // Görsel Uydu Pusulası
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: const Color(0xFF131C31),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: Colors.cyanAccent.withOpacity(0.25)),
            ),
            child: Column(
              children: [
                const Text(
                  'ÇANAK YÖNÜ (AZIMUTH PUSULASI)',
                  style: TextStyle(color: Colors.cyanAccent, fontWeight: FontWeight.bold, fontSize: 13),
                ),
                const SizedBox(height: 14),
                SizedBox(
                  width: 220,
                  height: 220,
                  child: CustomPaint(
                    painter: _CompassDialPainter(
                      phoneHeadingDeg: _headingDeg,
                      targetAzimuthDeg: angles.azimuthDeg,
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: [
                    _AngleSummary('Azimuth (Yön)', '${angles.azimuthDeg.toStringAsFixed(1)}°', Colors.cyanAccent),
                    _AngleSummary('Elevation (Eğim)', '${angles.elevationDeg.toStringAsFixed(1)}°', Colors.amberAccent),
                    _AngleSummary('Mesafe', '${angles.distanceKm.toStringAsFixed(0)} km', Colors.white70),
                  ],
                ),
              ],
            ),
          ),

          const SizedBox(height: 18),

          // Görsel LNB Skew Göstergesi (Ustaların en çok kullandığı araç)
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: const Color(0xFF131C31),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: Colors.greenAccent.withOpacity(0.25)),
            ),
            child: Row(
              children: [
                SizedBox(
                  width: 110,
                  height: 110,
                  child: CustomPaint(
                    painter: _LnbSkewPainter(skewDeg: angles.lnbSkewDeg),
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'LNB SKEW (POLARİZASYON)',
                        style: TextStyle(color: Colors.greenAccent, fontWeight: FontWeight.bold, fontSize: 12.5),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        '${angles.lnbSkewDeg.toStringAsFixed(1)}°',
                        style: const TextStyle(color: Colors.white, fontSize: 28, fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        angles.skewInstruction,
                        style: const TextStyle(color: Colors.amberAccent, fontWeight: FontWeight.w600, fontSize: 13.5),
                      ),
                      const SizedBox(height: 4),
                      const Text(
                        'Not: Çanağın tam önünde durup LNB\'ye bakarak kablo çıkışını bu açıya çevir.',
                        style: TextStyle(color: Colors.white54, fontSize: 11.5),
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

class _AngleSummary extends StatelessWidget {
  const _AngleSummary(this.label, this.value, this.color);
  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(label, style: const TextStyle(color: Colors.white54, fontSize: 11.5)),
        const SizedBox(height: 3),
        Text(value, style: TextStyle(color: color, fontSize: 18, fontWeight: FontWeight.bold)),
      ],
    );
  }
}

class _CompassDialPainter extends CustomPainter {
  _CompassDialPainter({
    required this.phoneHeadingDeg,
    required this.targetAzimuthDeg,
  });

  final double phoneHeadingDeg;
  final double targetAzimuthDeg;

  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(size.width / 2, size.height / 2);
    final r = size.width * 0.45;

    final ringPaint = Paint()
      ..color = Colors.white24
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    canvas.drawCircle(c, r, ringPaint);

    canvas.save();
    canvas.translate(c.dx, c.dy);
    canvas.rotate(-phoneHeadingDeg * math.pi / 180.0);

    // K / D / G / B yön harfleri
    const labels = {'K': 0.0, 'D': 90.0, 'G': 180.0, 'B': 270.0};
    labels.forEach((txt, deg) {
      final rad = (deg - 90) * math.pi / 180.0;
      final pos = Offset(math.cos(rad) * (r - 18), math.sin(rad) * (r - 18));
      final tp = TextPainter(
        text: TextSpan(
          text: txt,
          style: TextStyle(
            color: txt == 'K' ? Colors.redAccent : Colors.white70,
            fontWeight: FontWeight.bold,
            fontSize: 14,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, pos - Offset(tp.width / 2, tp.height / 2));
    });

    // Hedef Uydu Yön Çizgisi
    final satRad = (targetAzimuthDeg - 90) * math.pi / 180.0;
    final satEnd = Offset(math.cos(satRad) * (r - 8), math.sin(satRad) * (r - 8));
    final satPaint = Paint()
      ..color = Colors.amberAccent
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(Offset.zero, satEnd, satPaint);
    canvas.drawCircle(satEnd, 7, Paint()..color = Colors.amberAccent);

    canvas.restore();

    // Merkez nokta
    canvas.drawCircle(c, 6, Paint()..color = Colors.cyanAccent);
  }

  @override
  bool shouldRepaint(covariant _CompassDialPainter oldDelegate) => true;
}

class _LnbSkewPainter extends CustomPainter {
  _LnbSkewPainter({required this.skewDeg});
  final double skewDeg;

  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(size.width / 2, size.height / 2);
    final r = size.width * 0.42;

    canvas.drawCircle(
      c,
      r,
      Paint()
        ..color = Colors.white12
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );

    // Dikey referans (0°)
    canvas.drawLine(
      Offset(c.dx, c.dy - r),
      Offset(c.dx, c.dy + r),
      Paint()
        ..color = Colors.white24
        ..strokeWidth = 1,
    );

    // LNB gövdesi + dönmüş kablo çıkışı
    canvas.save();
    canvas.translate(c.dx, c.dy);
    canvas.rotate(skewDeg * math.pi / 180.0);

    canvas.drawCircle(Offset.zero, 16, Paint()..color = const Color(0xFF334155));
    canvas.drawCircle(
      Offset.zero,
      16,
      Paint()
        ..color = Colors.greenAccent
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5,
    );

    // LNB alt kablo ucu (6 yönünden skewDeg kadar dönmüş)
    final cablePaint = Paint()
      ..color = Colors.amberAccent
      ..strokeWidth = 7
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(const Offset(0, 16), Offset(0, r - 2), cablePaint);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _LnbSkewPainter oldDelegate) => oldDelegate.skewDeg != skewDeg;
}
