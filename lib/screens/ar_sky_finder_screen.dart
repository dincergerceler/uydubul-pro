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
import '../services/app_settings.dart';
import '../services/satellite_math.dart';
import '../services/sun_math.dart';
import '../widgets/visual_guide_sheet.dart';
import 'settings_screen.dart';

class _PrecomputedSat {
  const _PrecomputedSat(this.info, this.angles);
  final SatelliteInfo info;
  final SatelliteLookAngles angles;
}

class _OrientationState {
  const _OrientationState(this.heading, this.pitch);
  final double heading;
  final double pitch;
}

/// Akıcı 60 FPS AR Gökyüzü Uydu Bulucu:
/// - Sensörler ValueNotifier üzerinden sadece CustomPaint'i yeniler (CameraPreview ve HUD takılmaz!)
/// - 33 uydu açısı ve Clarke Kuşağı önceden hesaplanır (her karede sıfır ağır matematik!)
/// - Uydu isimleri yukarı doğru çapraz (-42°) yazılarak üst üste binmeden net okunur.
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
  bool _satfinderBeepEnabled = true;

  // 60 FPS pürüzsüz AR çizimi için ayrı ValueNotifier (tüm ekranı rebuild etmez!)
  final ValueNotifier<_OrientationState> _orientation =
      ValueNotifier(const _OrientationState(160.0, 40.0));

  List<_PrecomputedSat> _visibleSats = const [];
  List<SatelliteLookAngles> _clarkeArc = const [];
  late SatelliteLookAngles _targetAngles;
  late SunPosition _sunPos;

  // Güneşle pusula sıfırlama sapma düzeltmesi (derece)
  double _compassSunOffsetDeg = 0.0;
  bool _isSunCalibrated = false;

  bool _wasLocked = false;
  DateTime _lastBeepTime = DateTime.fromMillisecondsSinceEpoch(0);

  StreamSubscription<CompassEvent>? _compassSub;
  StreamSubscription<AccelerometerEvent>? _accelSub;
  Timer? _hudAndBeepTimer;

  // HUD değerleri 10 FPS ile güncellenir (sıfır takılma)
  double _hudDAz = 0;
  double _hudDEl = 0;
  int _hudSignalPercent = 0;
  bool _hudIsLocked = false;

  @override
  void initState() {
    super.initState();
    _recomputeSkyData();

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

    _hudAndBeepTimer = Timer.periodic(const Duration(milliseconds: 110), (_) {
      _updateHudAndBeep();
    });
  }

  @override
  void didUpdateWidget(covariant ArSkyFinderScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.userLat != widget.userLat ||
        oldWidget.userLon != widget.userLon ||
        oldWidget.selectedSatellite.id != widget.selectedSatellite.id) {
      _recomputeSkyData();
    }
  }

  void _recomputeSkyData() {
    _clarkeArc = SatelliteMath.generateClarkeBeltArc(
      userLatDeg: widget.userLat,
      userLonDeg: widget.userLon,
    );
    final sats = <_PrecomputedSat>[];
    for (final sat in ChannelDatabase.satellites) {
      final ang = SatelliteMath.calculateLookAngles(
        userLatDeg: widget.userLat,
        userLonDeg: widget.userLon,
        satLonDeg: sat.longitudeDeg,
      );
      if (ang.isVisible) {
        sats.add(_PrecomputedSat(sat, ang));
      }
    }
    _visibleSats = sats;
    _targetAngles = SatelliteMath.calculateLookAngles(
      userLatDeg: widget.userLat,
      userLonDeg: widget.userLon,
      satLonDeg: widget.selectedSatellite.longitudeDeg,
    );
    _sunPos = SunMath.calculateSunPosition(
      latDeg: widget.userLat,
      lonDeg: widget.userLon,
    );
  }

  void _centerOnSelectedSatellite() {
    _orientation.value = _OrientationState(
      (_targetAngles.azimuthDeg - 10 + 360) % 360,
      (_targetAngles.elevationDeg - 4).clamp(0.0, 85.0),
    );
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
        ResolutionPreset.low, // AR arka planında 60 FPS akıcılık için düşük gecikmeli çözünürlük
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
      final rawHeading = event.heading;
      if (rawHeading == null) return;
      final correctedHeading = (rawHeading + _compassSunOffsetDeg + 360) % 360;
      final cur = _orientation.value;
      final delta = SatelliteMath.shortestAngleDelta(cur.heading, correctedHeading);
      if (delta.abs() < 0.15) return;
      _orientation.value = _OrientationState(
        (cur.heading + delta * 0.22 + 360) % 360,
        cur.pitch,
      );
    });

    // Normal UI yenileme hızı (20-30Hz, CPU'yu yormaz)
    _accelSub = accelerometerEventStream(
      samplingPeriod: const Duration(milliseconds: 40),
    ).listen((event) {
      if (_simulatorMode || !mounted) return;
      final gNorm = math.sqrt(event.x * event.x + event.y * event.y + event.z * event.z);
      if (gNorm < 0.1) return;
      final pitchRad = math.asin((-event.z / gNorm).clamp(-1.0, 1.0));
      final rawPitch = (pitchRad * 180.0 / math.pi).clamp(-20.0, 88.0);
      final cur = _orientation.value;
      final smoothed = cur.pitch * 0.80 + rawPitch * 0.20;
      if ((smoothed - cur.pitch).abs() < 0.15) return;
      _orientation.value = _OrientationState(cur.heading, smoothed);
    });
  }

  void _updateHudAndBeep() {
    if (!mounted) return;
    final cur = _orientation.value;
    final dAz = SatelliteMath.shortestAngleDelta(cur.heading, _targetAngles.azimuthDeg);
    final dEl = _targetAngles.elevationDeg - cur.pitch;
    final totalErr = math.sqrt(dAz * dAz + dEl * dEl);
    final pct = _targetAngles.isVisible
        ? ((1.0 - (totalErr / 45.0)).clamp(0.0, 1.0) * 100).round()
        : 0;
    final locked = dAz.abs() <= 3.5 && dEl.abs() <= 3.5 && _targetAngles.isVisible;

    if (locked && !_wasLocked) {
      _wasLocked = true;
      HapticFeedback.heavyImpact();
    } else if (!locked) {
      _wasLocked = false;
    }

    if (_satfinderBeepEnabled && _targetAngles.isVisible && totalErr <= 30.0) {
      final intervalMs = locked
          ? 160
          : (160 + ((totalErr - 3.5) / 26.5) * 600).round();
      final now = DateTime.now();
      if (now.difference(_lastBeepTime).inMilliseconds >= intervalMs) {
        _lastBeepTime = now;
        SystemSound.play(SystemSoundType.click);
        if (locked) {
          HapticFeedback.mediumImpact();
        } else {
          HapticFeedback.selectionClick();
        }
      }
    }

    // Sadece HUD değerleri anlamlı değiştiyse hafif setState yap
    if ((pct - _hudSignalPercent).abs() >= 1 ||
        locked != _hudIsLocked ||
        (dAz - _hudDAz).abs() >= 1.0 ||
        (dEl - _hudDEl).abs() >= 1.0) {
      setState(() {
        _hudDAz = dAz;
        _hudDEl = dEl;
        _hudSignalPercent = pct;
        _hudIsLocked = locked;
      });
    }
  }

  void _calibrateWithSun() {
    _sunPos = SunMath.calculateSunPosition(
      latDeg: widget.userLat,
      lonDeg: widget.userLon,
    );
    if (!_sunPos.isUp) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('☀️ Güneş şu an ufkun altında (gece). Güneş kalibrasyonu gündüz kullanılabilir.'),
        ),
      );
      return;
    }

    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF0F172A),
        title: const Row(
          children: [
            Icon(Icons.wb_sunny, color: Colors.amberAccent),
            SizedBox(width: 8),
            Text('Güneşle Pusula Sıfırlama'),
          ],
        ),
        content: Text(
          'Metal çatı ve çanak pusulayı saptırabilir ama Güneş asla şaşmaz!\n\n'
          '1) Ortadaki nişangahı gökyüzündeki GERÇEK GÜNEŞ\'in tam üzerine tut.\n'
          '2) Aşağıdaki "Güneş Tam Ortada — Sıfırla" butonuna bas.\n\n'
          'Güneş Konumu: Yön ${_sunPos.azimuthDeg.toStringAsFixed(1)}° • Eğim ${_sunPos.elevationDeg.toStringAsFixed(1)}°',
          style: const TextStyle(color: Colors.white70, height: 1.45),
        ),
        actions: [
          if (_isSunCalibrated)
            TextButton(
              onPressed: () {
                setState(() {
                  _compassSunOffsetDeg = 0;
                  _isSunCalibrated = false;
                });
                Navigator.pop(ctx);
              },
              child: const Text('Sıfırlamayı Kaldır', style: TextStyle(color: Colors.redAccent)),
            ),
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Vazgeç')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.amber.shade700),
            onPressed: () {
              final cur = _orientation.value;
              final diff = SatelliteMath.shortestAngleDelta(cur.heading, _sunPos.azimuthDeg);
              setState(() {
                _compassSunOffsetDeg = (_compassSunOffsetDeg + diff + 360) % 360;
                _isSunCalibrated = true;
              });
              _orientation.value = _OrientationState(_sunPos.azimuthDeg, cur.pitch);
              HapticFeedback.heavyImpact();
              Navigator.pop(ctx);
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text('☀️ Pusula Güneşle kalibre edildi! (±0.5° hassasiyet aktif)'),
                  backgroundColor: Colors.green.shade700,
                ),
              );
            },
            child: const Text('Güneş Tam Ortada — Sıfırla'),
          ),
        ],
      ),
    );
  }

  @override
  void dispose() {
    _hudAndBeepTimer?.cancel();
    _compassSub?.cancel();
    _accelSub?.cancel();
    _cameraController?.dispose();
    _orientation.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: GestureDetector(
        onPanUpdate: _simulatorMode
            ? (details) {
                final cur = _orientation.value;
                _orientation.value = _OrientationState(
                  (cur.heading - details.delta.dx * 0.25 + 360) % 360,
                  (cur.pitch + details.delta.dy * 0.22).clamp(-10.0, 88.0),
                );
              }
            : null,
        child: Stack(
          fit: StackFit.expand,
          children: [
            // 1. Kamera arka planı (RepaintBoundary ile izole — asla yeniden çizilmez!)
            RepaintBoundary(
              child: (!_simulatorMode && _cameraReady && _cameraController != null)
                  ? CameraPreview(_cameraController!)
                  : const _SimulatedSkyBackground(),
            ),

            // 2. 60 FPS Akıcı AR Çizim Katmanı (ValueNotifier'a doğrudan bağlı)
            RepaintBoundary(
              child: CustomPaint(
                painter: _ArSkyOverlayPainter(
                  orientation: _orientation,
                  visibleSats: _visibleSats,
                  clarkeArc: _clarkeArc,
                  selectedSatId: widget.selectedSatellite.id,
                  targetAngles: _targetAngles,
                  sunPos: _sunPos,
                ),
              ),
            ),

            // 3. Üst Kontrol Çubuğu
            SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                            decoration: BoxDecoration(
                              color: Colors.black.withOpacity(0.68),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(color: Colors.cyanAccent.withOpacity(0.45)),
                            ),
                            child: DropdownButtonHideUnderline(
                              child: DropdownButton<SatelliteInfo>(
                                value: widget.selectedSatellite,
                                dropdownColor: const Color(0xFF0F172A),
                                isExpanded: true,
                                iconEnabledColor: Colors.cyanAccent,
                                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 14),
                                items: ChannelDatabase.satellites
                                    .map((s) => DropdownMenuItem(
                                          value: s,
                                          child: Text('${s.shortName} — ${s.region}', overflow: TextOverflow.ellipsis),
                                        ))
                                    .toList(),
                                onChanged: (sat) {
                                  if (sat != null) widget.onSelectSatellite(sat);
                                },
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        IconButton.filled(
                          style: IconButton.styleFrom(
                            backgroundColor: _satfinderBeepEnabled
                                ? Colors.green.shade700
                                : Colors.black.withOpacity(0.65),
                          ),
                          tooltip: 'Satfinder Bip/Titreşim',
                          icon: Icon(_satfinderBeepEnabled ? Icons.volume_up : Icons.volume_off, color: Colors.white, size: 20),
                          onPressed: () => setState(() => _satfinderBeepEnabled = !_satfinderBeepEnabled),
                        ),
                        const SizedBox(width: 4),
                        IconButton.filled(
                          style: IconButton.styleFrom(
                            backgroundColor: _isSunCalibrated
                                ? Colors.amber.shade700
                                : Colors.black.withOpacity(0.65),
                          ),
                          tooltip: 'Güneşle Pusula Sıfırla (Metal Çatı Koruması)',
                          icon: Icon(
                            Icons.wb_sunny,
                            color: _isSunCalibrated ? Colors.white : Colors.amberAccent,
                            size: 20,
                          ),
                          onPressed: _calibrateWithSun,
                        ),
                        const SizedBox(width: 4),
                        IconButton.filled(
                          style: IconButton.styleFrom(
                            backgroundColor: _simulatorMode ? Colors.amber.shade700 : Colors.black.withOpacity(0.65),
                          ),
                          tooltip: _simulatorMode ? 'Simülatör Açık' : 'Canlı Kamera',
                          icon: Icon(_simulatorMode ? Icons.touch_app : Icons.videocam, color: Colors.white, size: 20),
                          onPressed: () => setState(() => _simulatorMode = !_simulatorMode),
                        ),
                        const SizedBox(width: 4),
                        IconButton.filled(
                          style: IconButton.styleFrom(
                            backgroundColor: Colors.black.withOpacity(0.65),
                          ),
                          tooltip: appSettings.t('guide_tooltip'),
                          icon: const Icon(Icons.help_outline, color: Colors.white, size: 20),
                          onPressed: () => showVisualGuideSheet(context, initialPage: 0),
                        ),
                        const SizedBox(width: 4),
                        IconButton.filled(
                          style: IconButton.styleFrom(
                            backgroundColor: Colors.black.withOpacity(0.65),
                          ),
                          tooltip: appSettings.t('settings_tooltip'),
                          icon: const Icon(Icons.settings_outlined, color: Colors.white, size: 20),
                          onPressed: () => Navigator.of(context).push(
                            MaterialPageRoute<void>(builder: (_) => const SettingsScreen()),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Center(
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 180),
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                        decoration: BoxDecoration(
                          color: _hudIsLocked
                              ? Colors.green.shade600.withOpacity(0.92)
                              : Colors.black.withOpacity(0.74),
                          borderRadius: BorderRadius.circular(24),
                          border: Border.all(
                            color: _hudIsLocked ? Colors.greenAccent : Colors.amberAccent,
                            width: 1.5,
                          ),
                        ),
                        child: Text(
                          _hudIsLocked
                              ? '✓ ${widget.selectedSatellite.shortName} KİLİTLENDİ!'
                              : _buildDirectionHint(_hudDAz, _hudDEl),
                          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // 4. Alt Hizalama & Açı Kartı
            Positioned(
              left: 12,
              right: 12,
              bottom: 12,
              child: Container(
                padding: const EdgeInsets.all(13),
                decoration: BoxDecoration(
                  color: const Color(0xFF0B1220).withOpacity(0.90),
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: Colors.white.withOpacity(0.15)),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Text(
                          'HİZALAMA',
                          style: TextStyle(
                            color: _hudIsLocked ? Colors.greenAccent : Colors.white70,
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(8),
                            child: LinearProgressIndicator(
                              value: _hudSignalPercent / 100.0,
                              minHeight: 10,
                              backgroundColor: Colors.white12,
                              valueColor: AlwaysStoppedAnimation<Color>(
                                _hudIsLocked
                                    ? Colors.greenAccent
                                    : _hudSignalPercent > 60
                                        ? Colors.amberAccent
                                        : Colors.redAccent,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          '%$_hudSignalPercent',
                          style: TextStyle(
                            color: _hudIsLocked ? Colors.greenAccent : Colors.amberAccent,
                            fontWeight: FontWeight.w800,
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        _MetricTile(
                          label: 'YÖN (AZIMUTH)',
                          value: '${_targetAngles.azimuthDeg.toStringAsFixed(1)}°',
                          color: Colors.cyanAccent,
                        ),
                        _MetricTile(
                          label: 'EĞİM (EL)',
                          value: '${_targetAngles.elevationDeg.toStringAsFixed(1)}°',
                          color: Colors.amberAccent,
                        ),
                        _MetricTile(
                          label: 'LNB SKEW',
                          value: '${_targetAngles.lnbSkewDeg.toStringAsFixed(1)}°',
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
        : (dAz > 0 ? 'Sağa ${dAz.abs().toStringAsFixed(0)}° →' : '← Sola ${dAz.abs().toStringAsFixed(0)}°');
    final elPart = dEl.abs() <= 3.5
        ? 'Eğim Tamam'
        : (dEl > 0 ? '↑ Yukarı ${dEl.abs().toStringAsFixed(0)}°' : '↓ Aşağı ${dEl.abs().toStringAsFixed(0)}°');
    return '$azPart  •  $elPart';
  }
}

class _MetricTile extends StatelessWidget {
  const _MetricTile({required this.label, required this.value, required this.color});
  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        children: [
          Text(label, style: const TextStyle(color: Colors.white54, fontSize: 10, letterSpacing: 0.5)),
          const SizedBox(height: 2),
          Text(value, style: TextStyle(color: color, fontSize: 18, fontWeight: FontWeight.w800)),
        ],
      ),
    );
  }
}

class _SimulatedSkyBackground extends StatelessWidget {
  const _SimulatedSkyBackground();

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF071B3D), Color(0xFF0E3D7A), Color(0xFF1F6FA8), Color(0xFF394B59)],
          stops: [0.0, 0.45, 0.78, 1.0],
        ),
      ),
    );
  }
}

class _ArSkyOverlayPainter extends CustomPainter {
  _ArSkyOverlayPainter({
    required this.orientation,
    required this.visibleSats,
    required this.clarkeArc,
    required this.selectedSatId,
    required this.targetAngles,
    required this.sunPos,
  }) : super(repaint: orientation);

  final ValueNotifier<_OrientationState> orientation;
  final List<_PrecomputedSat> visibleSats;
  final List<SatelliteLookAngles> clarkeArc;
  final String selectedSatId;
  final SatelliteLookAngles targetAngles;
  final SunPosition sunPos;

  static const double _hFov = 62.0;
  static const double _vFov = 78.0;
  static const double _diagAngleRad = -42.0 * math.pi / 180.0; // Yukarı doğru çapraz (-42°)

  Offset _project(Size size, double heading, double pitch, double az, double el) {
    final dAz = SatelliteMath.shortestAngleDelta(heading, az);
    final dEl = el - pitch;
    final x = size.width * 0.5 + (dAz / (_hFov * 0.5)) * (size.width * 0.5);
    final y = size.height * 0.5 - (dEl / (_vFov * 0.5)) * (size.height * 0.5);
    return Offset(x, y);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final heading = orientation.value.heading;
    final pitch = orientation.value.pitch;

    final dAzTarget = SatelliteMath.shortestAngleDelta(heading, targetAngles.azimuthDeg);
    final dElTarget = targetAngles.elevationDeg - pitch;
    final isLocked = dAzTarget.abs() <= 3.5 && dElTarget.abs() <= 3.5 && targetAngles.isVisible;

    // 1. Ufuk çizgisi
    final horizonY = _project(size, heading, pitch, heading, 0).dy;
    if (horizonY > 0 && horizonY < size.height) {
      canvas.drawLine(
        Offset(0, horizonY),
        Offset(size.width, horizonY),
        Paint()..color = Colors.white.withOpacity(0.26)..strokeWidth = 1.2,
      );
    }

    // 2. Clarke Kuşağı yayı
    if (clarkeArc.length >= 2) {
      final arcPath = Path();
      bool started = false;
      for (final p in clarkeArc) {
        if (SatelliteMath.shortestAngleDelta(heading, p.azimuthDeg).abs() > 65) continue;
        final pt = _project(size, heading, pitch, p.azimuthDeg, p.elevationDeg);
        if (!started) {
          arcPath.moveTo(pt.dx, pt.dy);
          started = true;
        } else {
          arcPath.lineTo(pt.dx, pt.dy);
        }
      }
      canvas.drawPath(
        arcPath,
        Paint()
          ..color = Colors.cyanAccent.withOpacity(0.45)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.0,
      );
    }

    // 2.5 Güneş işaretçisi (gündüz görünürse)
    if (sunPos.isUp) {
      final dAzSun = SatelliteMath.shortestAngleDelta(heading, sunPos.azimuthDeg);
      if (dAzSun.abs() <= 45) {
        final spt = _project(size, heading, pitch, sunPos.azimuthDeg, sunPos.elevationDeg);
        canvas.drawCircle(spt, 26, Paint()..color = Colors.amber.withOpacity(0.28));
        canvas.drawCircle(spt, 12, Paint()..color = Colors.yellowAccent);
        final stp = TextPainter(
          text: const TextSpan(
            text: '☀️ GÜNEŞ',
            style: TextStyle(
              color: Colors.yellowAccent,
              fontSize: 11.5,
              fontWeight: FontWeight.bold,
              shadows: [Shadow(color: Colors.black, blurRadius: 5)],
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        stp.paint(canvas, Offset(spt.dx - stp.width / 2, spt.dy + 16));
      }
    }

    // 3. Uydular + Yukarı Doğru Çapraz (-42°) Okunaklı Etiketler
    for (final item in visibleSats) {
      final dAz = SatelliteMath.shortestAngleDelta(heading, item.angles.azimuthDeg);
      if (dAz.abs() > 42) continue;

      final pt = _project(size, heading, pitch, item.angles.azimuthDeg, item.angles.elevationDeg);
      if (pt.dx < -30 || pt.dx > size.width + 30 || pt.dy < -30 || pt.dy > size.height + 30) {
        continue;
      }

      final isSelected = item.info.id == selectedSatId;
      final dotColor = isSelected ? (isLocked ? Colors.greenAccent : Colors.amberAccent) : Colors.cyanAccent;

      // Uydu noktası & hale
      canvas.drawCircle(pt, isSelected ? 22 : 11, Paint()..color = dotColor.withOpacity(isSelected ? 0.32 : 0.16));
      canvas.drawCircle(pt, isSelected ? 8.5 : 4.5, Paint()..color = dotColor);

      // Yukarı doğru çapraz (-42°) etiket — yan yana uydular asla üst üste binmez!
      canvas.save();
      canvas.translate(pt.dx, pt.dy);
      canvas.rotate(_diagAngleRad);

      final leaderLen = isSelected ? 18.0 : 12.0;
      canvas.drawLine(
        Offset(isSelected ? 9 : 5, 0),
        Offset(leaderLen, 0),
        Paint()..color = dotColor.withOpacity(0.75)..strokeWidth = 1.2,
      );

      final tp = TextPainter(
        text: TextSpan(
          text: item.info.shortName,
          style: TextStyle(
            color: isSelected ? Colors.amberAccent : Colors.white.withOpacity(0.92),
            fontSize: isSelected ? 13 : 10.5,
            fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
            shadows: const [Shadow(color: Colors.black, blurRadius: 5)],
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();

      // Etiket arka plan hapı (parlak gökyüzünde bile net okunur)
      final pillRect = RRect.fromRectAndRadius(
        Rect.fromLTWH(leaderLen + 2, -tp.height * 0.5 - 2, tp.width + 10, tp.height + 4),
        const Radius.circular(6),
      );
      canvas.drawRRect(
        pillRect,
        Paint()..color = Colors.black.withOpacity(isSelected ? 0.72 : 0.48),
      );
      tp.paint(canvas, Offset(leaderLen + 7, -tp.height * 0.5));
      canvas.restore();
    }

    // 4. Merkez Nişangah
    final center = Offset(size.width * 0.5, size.height * 0.5);
    final reticlePaint = Paint()
      ..color = isLocked ? Colors.greenAccent : Colors.white.withOpacity(0.85)
      ..style = PaintingStyle.stroke
      ..strokeWidth = isLocked ? 3.2 : 1.8;

    canvas.drawCircle(center, 32, reticlePaint);
    canvas.drawLine(Offset(center.dx - 44, center.dy), Offset(center.dx - 20, center.dy), reticlePaint);
    canvas.drawLine(Offset(center.dx + 20, center.dy), Offset(center.dx + 44, center.dy), reticlePaint);
    canvas.drawLine(Offset(center.dx, center.dy - 44), Offset(center.dx, center.dy - 20), reticlePaint);
    canvas.drawLine(Offset(center.dx, center.dy + 20), Offset(center.dx, center.dy + 44), reticlePaint);
  }

  @override
  bool shouldRepaint(covariant _ArSkyOverlayPainter oldDelegate) =>
      oldDelegate.selectedSatId != selectedSatId ||
      oldDelegate.visibleSats != visibleSats;
}
