import 'dart:async';
import 'dart:math' as math;
import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_compass/flutter_compass.dart';
import 'package:sensors_plus/sensors_plus.dart';
import '../data/channel_database.dart';
import '../models/satellite.dart';
import '../services/satellite_math.dart';

/// Telefon kamerasını gökyüzüne tuttuğunda tüm uyduların yerini canlı gösteren AR Uydu Bulucu ekranı.
/// Masaüstünde veya simülasyon modunda parmakla/fareyle gökyüzünü 360° çevirerek test edilebilir.
class ArSkyFinderScreen extends StatefulWidget {
  const ArSkyFinderScreen({
    super.key,
    required this.userLat,
    required this.userLon,
    required this.locationLabel,
    required this.selectedSatellite,
    required this.onSelectSatellite,
  });

  final double userLat;
  final double userLon;
  final String locationLabel;
  final SatelliteInfo selectedSatellite;
  final ValueChanged<SatelliteInfo> onSelectSatellite;

  @override
  State<ArSkyFinderScreen> createState() => _ArSkyFinderScreenState();
}

class _ArSkyFinderScreenState extends State<ArSkyFinderScreen> {
  CameraController? _cameraController;
  bool _cameraReady = false;
  bool _simulatorMode = false;

  // Telefonun baktığı anlık yön (Azimuth) ve yukarı eğim (Elevation / Pitch)
  double _headingDeg = 160.0;
  double _pitchDeg = 40.0;
  bool _wasLocked = false;

  StreamSubscription<CompassEvent>? _compassSub;
  StreamSubscription<AccelerometerEvent>? _accelSub;

  @override
  void initState() {
    super.initState();
    final isMobile = !kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.iOS ||
            defaultTargetPlatform == TargetPlatform.android);
    _simulatorMode = !isMobile;

    if (isMobile) {
      _initCamera();
      _startSensors();
    } else {
      _centerOnSelectedSatellite();
    }
  }

  void _centerOnSelectedSatellite() {
    final target = SatelliteMath.calculateLookAngles(
      userLatDeg: widget.userLat,
      userLonDeg: widget.userLon,
      satLonDeg: widget.selectedSatellite.longitudeDeg,
    );
    setState(() {
      _headingDeg = (target.azimuthDeg - 12 + 360) % 360;
      _pitchDeg = (target.elevationDeg - 5).clamp(0, 85);
    });
  }

  Future<void> _initCamera() async {
    try {
      final cameras = await availableCameras();
      if (cameras.isEmpty) {
        if (mounted) setState(() => _simulatorMode = true);
        return;
      }
      final backCam = cameras.firstWhere(
        (c) => c.lensDirection == CameraLensDirection.back,
        orElse: () => cameras.first,
      );
      final controller = CameraController(
        backCam,
        ResolutionPreset.medium,
        enableAudio: false,
      );
      await controller.initialize();
      if (!mounted) {
        controller.dispose();
        return;
      }
      setState(() {
        _cameraController = controller;
        _cameraReady = true;
      });
    } catch (_) {
      if (mounted) setState(() => _simulatorMode = true);
    }
  }

  void _startSensors() {
    _compassSub = FlutterCompass.events?.listen((event) {
      if (_simulatorMode || !mounted) return;
      final heading = event.heading;
      if (heading != null) {
        setState(() {
          // Yumuşatma (low-pass filter)
          final delta = SatelliteMath.shortestAngleDelta(_headingDeg, heading);
          _headingDeg = (_headingDeg + delta * 0.25 + 360) % 360;
        });
      }
    });

    _accelSub = accelerometerEventStream().listen((event) {
      if (_simulatorMode || !mounted) return;
      // Telefon dik tutulup gökyüzüne kaldırıldığında 0° (ufuk) -> 90° (zenit)
      final gNorm = math.sqrt(
        event.x * event.x + event.y * event.y + event.z * event.z,
      );
      if (gNorm < 0.1) return;
      final pitchRad = math.asin((-event.z / gNorm).clamp(-1.0, 1.0));
      final rawPitch = pitchRad * 180.0 / math.pi;
      setState(() {
        _pitchDeg = _pitchDeg * 0.80 + rawPitch.clamp(-20.0, 88.0) * 0.20;
      });
    });
  }

  @override
  void dispose() {
    _compassSub?.cancel();
    _accelSub?.cancel();
    _cameraController?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final targetAngles = SatelliteMath.calculateLookAngles(
      userLatDeg: widget.userLat,
      userLonDeg: widget.userLon,
      satLonDeg: widget.selectedSatellite.longitudeDeg,
    );

    final dAz = SatelliteMath.shortestAngleDelta(_headingDeg, targetAngles.azimuthDeg);
    final dEl = targetAngles.elevationDeg - _pitchDeg;
    final isLocked = dAz.abs() <= 3.5 && dEl.abs() <= 3.5 && targetAngles.isVisible;

    if (isLocked && !_wasLocked) {
      _wasLocked = true;
      HapticFeedback.heavyImpact();
    } else if (!isLocked) {
      _wasLocked = false;
    }

    return Scaffold(
      backgroundColor: Colors.black,
      body: GestureDetector(
        onPanUpdate: _simulatorMode
            ? (details) {
                setState(() {
                  _headingDeg = (_headingDeg - details.delta.dx * 0.25 + 360) % 360;
                  _pitchDeg = (_pitchDeg + details.delta.dy * 0.22).clamp(-10.0, 88.0);
                });
              }
            : null,
        child: Stack(
          fit: StackFit.expand,
          children: [
            // 1. Canlı Kamera veya Simülasyon Gökyüzü Arka Planı
            if (!_simulatorMode && _cameraReady && _cameraController != null)
              CameraPreview(_cameraController!)
            else
              _SimulatedSkyBackground(pitchDeg: _pitchDeg),

            // 2. AR Uydu Kuşağı & Tüm Uyduların Gökyüzü İzdüşümü
            CustomPaint(
              painter: _ArSkyOverlayPainter(
                headingDeg: _headingDeg,
                pitchDeg: _pitchDeg,
                userLat: widget.userLat,
                userLon: widget.userLon,
                selectedSatellite: widget.selectedSatellite,
                isLocked: isLocked,
              ),
            ),

            // 3. Üst Kontrol Çubuğu (Uydu Seçici + Simülatör Modu)
            SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 10, 14, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                            decoration: BoxDecoration(
                              color: Colors.black.withOpacity(0.65),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(color: Colors.cyanAccent.withOpacity(0.4)),
                            ),
                            child: DropdownButtonHideUnderline(
                              child: DropdownButton<SatelliteInfo>(
                                value: widget.selectedSatellite,
                                dropdownColor: const Color(0xFF0F172A),
                                isExpanded: true,
                                iconEnabledColor: Colors.cyanAccent,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 15,
                                ),
                                items: ChannelDatabase.satellites
                                    .map(
                                      (s) => DropdownMenuItem(
                                        value: s,
                                        child: Text('${s.shortName} — ${s.region}'),
                                      ),
                                    )
                                    .toList(),
                                onChanged: (sat) {
                                  if (sat != null) widget.onSelectSatellite(sat);
                                },
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        IconButton.filled(
                          style: IconButton.styleFrom(
                            backgroundColor: _simulatorMode
                                ? Colors.amber.shade700
                                : Colors.black.withOpacity(0.65),
                          ),
                          tooltip: _simulatorMode ? 'Simülatör Açık (Sürükle)' : 'Canlı Kamera',
                          icon: Icon(
                            _simulatorMode ? Icons.touch_app : Icons.videocam,
                            color: Colors.white,
                          ),
                          onPressed: () {
                            setState(() => _simulatorMode = !_simulatorMode);
                          },
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    // Yönlendirme Bandı
                    Center(
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 220),
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                        decoration: BoxDecoration(
                          color: isLocked
                              ? Colors.green.shade600.withOpacity(0.92)
                              : Colors.black.withOpacity(0.72),
                          borderRadius: BorderRadius.circular(24),
                          border: Border.all(
                            color: isLocked ? Colors.greenAccent : Colors.amberAccent,
                            width: 1.5,
                          ),
                        ),
                        child: Text(
                          isLocked
                              ? '✓ ${widget.selectedSatellite.shortName} KİLİTLENDİ! Çanağı bu hizaya sabitle'
                              : _buildDirectionHint(dAz, dEl),
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                            fontSize: 13.5,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // 4. Alt Usta Bilgi Kartı (Azimuth, Elevation, LNB Skew)
            Positioned(
              left: 14,
              right: 14,
              bottom: 16,
              child: Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: const Color(0xFF0B1220).withOpacity(0.88),
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: Colors.white.withOpacity(0.15)),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          '📍 ${widget.locationLabel}',
                          style: const TextStyle(color: Colors.white70, fontSize: 12.5),
                        ),
                        Text(
                          _simulatorMode
                              ? 'Simülatör: Gökyüzünü sürükle'
                              : 'Pusula: ${_headingDeg.toStringAsFixed(0)}° • Eğim: ${_pitchDeg.toStringAsFixed(0)}°',
                          style: const TextStyle(color: Colors.cyanAccent, fontSize: 12),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        _MetricTile(
                          label: 'YÖN (AZIMUTH)',
                          value: '${targetAngles.azimuthDeg.toStringAsFixed(1)}°',
                          color: Colors.cyanAccent,
                        ),
                        _MetricTile(
                          label: 'YÜKSEKLİK (EL)',
                          value: '${targetAngles.elevationDeg.toStringAsFixed(1)}°',
                          color: Colors.amberAccent,
                        ),
                        _MetricTile(
                          label: 'LNB SKEW',
                          value: '${targetAngles.lnbSkewDeg.toStringAsFixed(1)}°',
                          color: Colors.greenAccent,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _buildDirectionHint(double dAz, double dEl) {
    final azPart = dAz.abs() <= 3.5
        ? 'Yön Tamam'
        : (dAz > 0 ? 'Sağa ${dAz.abs().toStringAsFixed(0)}° dön →' : '← Sola ${dAz.abs().toStringAsFixed(0)}° dön');
    final elPart = dEl.abs() <= 3.5
        ? 'Yükseklik Tamam'
        : (dEl > 0 ? '↑ Yukarı ${dEl.abs().toStringAsFixed(0)}°' : '↓ Aşağı ${dEl.abs().toStringAsFixed(0)}°');
    return '$azPart  •  $elPart';
  }
}

class _MetricTile extends StatelessWidget {
  const _MetricTile({
    required this.label,
    required this.value,
    required this.color,
  });

  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        children: [
          Text(
            label,
            style: const TextStyle(color: Colors.white54, fontSize: 10.5, letterSpacing: 0.6),
          ),
          const SizedBox(height: 3),
          Text(
            value,
            style: TextStyle(color: color, fontSize: 19, fontWeight: FontWeight.w800),
          ),
        ],
      ),
    );
  }
}

class _SimulatedSkyBackground extends StatelessWidget {
  const _SimulatedSkyBackground({required this.pitchDeg});
  final double pitchDeg;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color(0xFF071B3D),
            Color(0xFF0E3D7A),
            Color(0xFF1F6FA8),
            Color(0xFF394B59),
          ],
          stops: [0.0, 0.45, 0.78, 1.0],
        ),
      ),
    );
  }
}

class _ArSkyOverlayPainter extends CustomPainter {
  _ArSkyOverlayPainter({
    required this.headingDeg,
    required this.pitchDeg,
    required this.userLat,
    required this.userLon,
    required this.selectedSatellite,
    required this.isLocked,
  });

  final double headingDeg;
  final double pitchDeg;
  final double userLat;
  final double userLon;
  final SatelliteInfo selectedSatellite;
  final bool isLocked;

  static const double _hFov = 62.0;
  static const double _vFov = 78.0;

  Offset _project(Size size, double az, double el) {
    final dAz = SatelliteMath.shortestAngleDelta(headingDeg, az);
    final dEl = el - pitchDeg;
    final x = size.width * 0.5 + (dAz / (_hFov * 0.5)) * (size.width * 0.5);
    final y = size.height * 0.5 - (dEl / (_vFov * 0.5)) * (size.height * 0.5);
    return Offset(x, y);
  }

  @override
  void paint(Canvas canvas, Size size) {
    // 1. Ufuk çizgisi (0° elevation)
    final horizonY = _project(size, headingDeg, 0).dy;
    if (horizonY > 0 && horizonY < size.height) {
      final horizonPaint = Paint()
        ..color = Colors.white.withOpacity(0.28)
        ..strokeWidth = 1.2;
      canvas.drawLine(Offset(0, horizonY), Offset(size.width, horizonY), horizonPaint);
    }

    // 2. Jeosenkron Uydu Kuşağı (Clarke Belt) yayı
    final arcPoints = SatelliteMath.generateClarkeBeltArc(
      userLatDeg: userLat,
      userLonDeg: userLon,
    );
    if (arcPoints.length >= 2) {
      final arcPath = Path();
      bool started = false;
      for (final p in arcPoints) {
        final dAz = SatelliteMath.shortestAngleDelta(headingDeg, p.azimuthDeg);
        if (dAz.abs() > 70) continue;
        final pt = _project(size, p.azimuthDeg, p.elevationDeg);
        if (!started) {
          arcPath.moveTo(pt.dx, pt.dy);
          started = true;
        } else {
          arcPath.lineTo(pt.dx, pt.dy);
        }
      }
      final arcPaint = Paint()
        ..color = Colors.cyanAccent.withOpacity(0.45)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0;
      canvas.drawPath(arcPath, arcPaint);
    }

    // 3. Görünür tüm uyduları gökyüzüne çiz
    for (final sat in ChannelDatabase.satellites) {
      final angles = SatelliteMath.calculateLookAngles(
        userLatDeg: userLat,
        userLonDeg: userLon,
        satLonDeg: sat.longitudeDeg,
      );
      if (!angles.isVisible) continue;

      final dAz = SatelliteMath.shortestAngleDelta(headingDeg, angles.azimuthDeg);
      if (dAz.abs() > 55) continue;

      final pt = _project(size, angles.azimuthDeg, angles.elevationDeg);
      final isSelected = sat.id == selectedSatellite.id;

      // Uydu dairesi + parlama
      final glowPaint = Paint()
        ..color = (isSelected ? Colors.amberAccent : Colors.cyanAccent).withOpacity(isSelected ? 0.35 : 0.18);
      canvas.drawCircle(pt, isSelected ? 26 : 14, glowPaint);

      final dotPaint = Paint()
        ..color = isSelected ? (isLocked ? Colors.greenAccent : Colors.amberAccent) : Colors.cyanAccent;
      canvas.drawCircle(pt, isSelected ? 10 : 6, dotPaint);

      // Etiket
      final tp = TextPainter(
        text: TextSpan(
          text: sat.shortName,
          style: TextStyle(
            color: isSelected ? Colors.amberAccent : Colors.white.withOpacity(0.85),
            fontSize: isSelected ? 13 : 10.5,
            fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
            shadows: const [Shadow(color: Colors.black, blurRadius: 4)],
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(pt.dx - tp.width / 2, pt.dy - (isSelected ? 34 : 24)));
    }

    // 4. Merkez Nişangah (Reticle)
    final center = Offset(size.width * 0.5, size.height * 0.5);
    final reticleColor = isLocked ? Colors.greenAccent : Colors.white.withOpacity(0.85);
    final reticlePaint = Paint()
      ..color = reticleColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = isLocked ? 3.0 : 1.8;

    canvas.drawCircle(center, 34, reticlePaint);
    canvas.drawLine(Offset(center.dx - 46, center.dy), Offset(center.dx - 22, center.dy), reticlePaint);
    canvas.drawLine(Offset(center.dx + 22, center.dy), Offset(center.dx + 46, center.dy), reticlePaint);
    canvas.drawLine(Offset(center.dx, center.dy - 46), Offset(center.dx, center.dy - 22), reticlePaint);
    canvas.drawLine(Offset(center.dx, center.dy + 22), Offset(center.dx, center.dy + 46), reticlePaint);
  }

  @override
  bool shouldRepaint(covariant _ArSkyOverlayPainter oldDelegate) => true;
}
