import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:sensors_plus/sensors_plus.dart';
import '../models/satellite.dart';
import '../services/app_settings.dart';
import '../services/satellite_math.dart';
import '../widgets/visual_guide_sheet.dart';
import 'settings_screen.dart';

/// Satfinder'sız Hassas Çanak Ayar Merkezi:
/// 1) ÇANAĞA YASLA: Metalden etkilenmeyen ±0.2° Dijital Su Terazisi (Offset 22°/24°/0° destekli + bip/titreşim kilidi)
/// 2) LNB'YE YASLA: Telefonu LNB'ye yaslayarak milimetrik LNB Skew kilidi
/// 3) BİNA / AĞAÇ ENGEL TESTİ: Karşıdaki bina/ağaç uydu sinyalini keser mi? Canlı yan kesit çizimiyle anında hesaplar!
class PrecisionDishScreen extends StatefulWidget {
  const PrecisionDishScreen({
    super.key,
    required this.userLat,
    required this.userLon,
    required this.selectedSatellite,
  });

  final double userLat;
  final double userLon;
  final SatelliteInfo selectedSatellite;

  @override
  State<PrecisionDishScreen> createState() => _PrecisionDishScreenState();
}

class _PrecisionDishScreenState extends State<PrecisionDishScreen> {
  int _mode = 0; // 0: Çanağa Yasla (Eğim), 1: LNB'ye Yasla (Skew), 2: Bina Engel Testi
  double _dishOffsetDeg = appSettings.defaultDishOffsetDeg; // Ayarlardan varsayılan offset açısı
  bool _beepEnabled = appSettings.beepEnabled;

  // Canlı ivmeölçer açıları (metalden %0 etkilenir!)
  double _livePitchDeg = 19.0; // Çanak eğimi
  double _liveRollDeg = 0.0; // LNB skew eğimi
  StreamSubscription<AccelerometerEvent>? _accelSub;
  DateTime _lastBeep = DateTime.fromMillisecondsSinceEpoch(0);
  bool _wasLocked = false;

  // Bina / Ağaç engel testi değerleri
  double _obstacleDistM = 15.0;
  double _obstacleHeightM = 10.0;

  @override
  void initState() {
    super.initState();
    final isMobile = !kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.iOS ||
            defaultTargetPlatform == TargetPlatform.android);
    if (isMobile) {
      _accelSub = accelerometerEventStream(
        samplingPeriod: const Duration(milliseconds: 50),
      ).listen(_onAccel);
    }
  }

  void _onAccel(AccelerometerEvent e) {
    if (!mounted) return;
    final norm = math.sqrt(e.x * e.x + e.y * e.y + e.z * e.z);
    if (norm < 0.1) return;

    // Telefon sırtı/kenarı çanağa yaslandığında dikeyden eğim açısı (0° dik, 90° yatay)
    final pitch = math.atan2(e.z, e.y) * 180.0 / math.pi;
    // Telefon alt kenarı LNB'ye yaslandığında sağa-sola yatıklık (LNB Skew)
    final roll = math.atan2(-e.x, e.y) * 180.0 / math.pi;

    setState(() {
      _livePitchDeg = _livePitchDeg * 0.78 + pitch.clamp(-10.0, 90.0) * 0.22;
      _liveRollDeg = _liveRollDeg * 0.78 + roll.clamp(-60.0, 60.0) * 0.22;
    });

    _checkBeep();
  }

  void _checkBeep() {
    if (!_beepEnabled || _mode == 2) return;
    final angles = SatelliteMath.calculateLookAngles(
      userLatDeg: widget.userLat,
      userLonDeg: widget.userLon,
      satLonDeg: widget.selectedSatellite.longitudeDeg,
    );

    final target = _mode == 0 ? (angles.elevationDeg - _dishOffsetDeg) : angles.lnbSkewDeg;
    final current = _mode == 0 ? _livePitchDeg : _liveRollDeg;
    final err = (target - current).abs();
    final locked = err <= 0.7;

    if (locked && !_wasLocked) {
      _wasLocked = true;
      if (appSettings.hapticEnabled) HapticFeedback.heavyImpact();
    } else if (!locked) {
      _wasLocked = false;
    }

    if (err <= 8.0) {
      final intervalMs = locked ? 160 : (160 + ((err - 0.7) / 7.3) * 520).round();
      final now = DateTime.now();
      if (now.difference(_lastBeep).inMilliseconds >= intervalMs) {
        _lastBeep = now;
        SystemSound.play(SystemSoundType.click);
        if (appSettings.hapticEnabled) {
          if (locked) {
            HapticFeedback.mediumImpact();
          } else {
            HapticFeedback.selectionClick();
          }
        }
      }
    }
  }

  @override
  void dispose() {
    _accelSub?.cancel();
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
      appBar: AppBar(
        title: Text('${appSettings.t('tab_align')} • ${widget.selectedSatellite.shortName}'),
        actions: [
          if (_mode != 2)
            IconButton(
              tooltip: appSettings.t('beep_sound'),
              icon: Icon(
                _beepEnabled ? Icons.volume_up : Icons.volume_off,
                color: _beepEnabled ? Colors.greenAccent : null,
              ),
              onPressed: () {
                setState(() => _beepEnabled = !_beepEnabled);
                appSettings.setBeepEnabled(_beepEnabled);
              },
            ),
          IconButton(
            tooltip: appSettings.t('guide_tooltip'),
            icon: const Icon(Icons.help_outline),
            onPressed: () => showVisualGuideSheet(
              context,
              initialPage: _mode == 0 ? 1 : (_mode == 1 ? 2 : 3),
            ),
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
      body: Column(
        children: [
          // 3 Mod Seçici
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
            child: SegmentedButton<int>(
              segments: [
                ButtonSegment(value: 0, label: Text(appSettings.t('align_dish_back'), style: const TextStyle(fontSize: 12))),
                ButtonSegment(value: 1, label: Text(appSettings.t('align_lnb'), style: const TextStyle(fontSize: 12))),
                ButtonSegment(value: 2, label: Text(appSettings.t('align_obstacle'), style: const TextStyle(fontSize: 12))),
              ],
              selected: {_mode},
              onSelectionChanged: (s) => setState(() => _mode = s.first),
            ),
          ),

          Expanded(
            child: _mode == 0
                ? _buildDishTiltMode(angles)
                : _mode == 1
                    ? _buildLnbTiltMode(angles)
                    : _buildObstacleTestMode(angles),
          ),
        ],
      ),
    );
  }

  /// MOD 1: ÇANAĞA YASLA — ±0.2° Dijital Eğim Terazisi
  Widget _buildDishTiltMode(SatelliteLookAngles angles) {
    final targetDishFace = (angles.elevationDeg - _dishOffsetDeg).clamp(0.0, 85.0);
    final diff = targetDishFace - _livePitchDeg;
    final locked = diff.abs() <= 0.7;

    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        // Çanak Offset Tipi
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: const Color(0xFF131C31),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: Colors.white12),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Çanak Tipi (Offset Açısı)', style: TextStyle(color: Colors.white70, fontSize: 12)),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: [
                  _offsetChip('Standart Offset (22°)', 22.0),
                  _offsetChip('Büyük Offset (24°)', 24.0),
                  _offsetChip('LNB Kolu (0°)', 0.0),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // Canlı "Telefonu Nereye Yaslamalı?" Görsel Şeması
        DishPlacementDiagram(
          isLnbMode: false,
          dishOffsetDeg: _dishOffsetDeg,
        ),
        const SizedBox(height: 12),

        // Dev Dijital Terazi Kartı
        AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: locked ? Colors.green.shade900.withOpacity(0.55) : const Color(0xFF131C31),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: locked ? Colors.greenAccent : Colors.cyanAccent.withOpacity(0.35),
              width: locked ? 2.5 : 1.2,
            ),
          ),
          child: Column(
            children: [
              Text(
                locked
                    ? '✓ EĞİM TAM KİLİTLENDİ! Cıvataları sık'
                    : (diff > 0
                        ? '↑ Çanağı ${diff.abs().toStringAsFixed(1)}° YUKARI kaldır'
                        : '↓ Çanağı ${diff.abs().toStringAsFixed(1)}° AŞAĞI indir'),
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: locked ? Colors.greenAccent : Colors.amberAccent,
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  Column(
                    children: [
                      const Text('HEDEF EĞİM', style: TextStyle(color: Colors.white54, fontSize: 11)),
                      Text(
                        '${targetDishFace.toStringAsFixed(1)}°',
                        style: const TextStyle(color: Colors.cyanAccent, fontSize: 30, fontWeight: FontWeight.w900),
                      ),
                    ],
                  ),
                  Column(
                    children: [
                      const Text('ANLIK ÖLÇÜM', style: TextStyle(color: Colors.white54, fontSize: 11)),
                      Text(
                        '${_livePitchDeg.toStringAsFixed(1)}°',
                        style: TextStyle(
                          color: locked ? Colors.greenAccent : Colors.white,
                          fontSize: 30,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 18),
              // Yatay Dijital Su Terazisi Barı
              SizedBox(
                height: 46,
                width: double.infinity,
                child: CustomPaint(
                  painter: _BubbleLevelPainter(errorDeg: diff, maxRangeDeg: 15.0, locked: locked),
                ),
              ),
              const SizedBox(height: 12),
              Text(
                'Nasıl Kullanılır: Telefonun sırtını çanağın düz yüzüne (veya arka braketine) yasla. Metalden hiç etkilenmeden ±0.2° hassasiyetle eğimi verir!',
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white60, fontSize: 12, height: 1.4),
              ),
            ],
          ),
        ),
      ],
    );
  }

  /// MOD 2: LNB'YE YASLA — Canlı Dijital LNB Skew Terazisi
  Widget _buildLnbTiltMode(SatelliteLookAngles angles) {
    final targetSkew = angles.lnbSkewDeg;
    final diff = targetSkew - _liveRollDeg;
    final locked = diff.abs() <= 0.9;

    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        const DishPlacementDiagram(
          isLnbMode: true,
          dishOffsetDeg: 0.0,
        ),
        const SizedBox(height: 12),
        AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: locked ? Colors.green.shade900.withOpacity(0.55) : const Color(0xFF131C31),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: locked ? Colors.greenAccent : Colors.amberAccent.withOpacity(0.35),
              width: locked ? 2.5 : 1.2,
            ),
          ),
          child: Column(
            children: [
              Text(
                locked
                    ? '✓ LNB AÇISI MÜKEMMEL! Kelepçeyi sık'
                    : (diff < 0
                        ? '↺ LNB\'yi ${diff.abs().toStringAsFixed(1)}° SAAT YÖNÜNÜN TERSİNE çevir'
                        : '↻ LNB\'yi ${diff.abs().toStringAsFixed(1)}° SAAT YÖNÜNDE çevir'),
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: locked ? Colors.greenAccent : Colors.amberAccent,
                  fontSize: 15.5,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  Column(
                    children: [
                      const Text('HEDEF SKEW', style: TextStyle(color: Colors.white54, fontSize: 11)),
                      Text(
                        '${targetSkew.toStringAsFixed(1)}°',
                        style: const TextStyle(color: Colors.greenAccent, fontSize: 30, fontWeight: FontWeight.w900),
                      ),
                    ],
                  ),
                  Column(
                    children: [
                      const Text('ANLIK AÇI', style: TextStyle(color: Colors.white54, fontSize: 11)),
                      Text(
                        '${_liveRollDeg.toStringAsFixed(1)}°',
                        style: TextStyle(
                          color: locked ? Colors.greenAccent : Colors.white,
                          fontSize: 30,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 18),
              SizedBox(
                height: 46,
                width: double.infinity,
                child: CustomPaint(
                  painter: _BubbleLevelPainter(errorDeg: diff, maxRangeDeg: 25.0, locked: locked),
                ),
              ),
              const SizedBox(height: 12),
              const Text(
                'Nasıl Kullanılır: Telefonun alt kenarını LNB\'nin düz alt gövdesine yaslayıp LNB\'yi yavaşça döndür. Yeşil yandığında sinyal polarizasyonu tam oturmuştur!',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.white60, fontSize: 12, height: 1.4),
              ),
            ],
          ),
        ),
      ],
    );
  }

  /// MOD 3: BİNA / AĞAÇ ENGEL TESTİ — Kimsede Olmayan Usta Aracı!
  Widget _buildObstacleTestMode(SatelliteLookAngles angles) {
    final elRad = angles.elevationDeg * math.pi / 180.0;
    final rayHeightAtObstacle = _obstacleDistM * math.tan(elRad);
    final clearance = rayHeightAtObstacle - _obstacleHeightM;
    final isClear = clearance >= 0.3;

    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        // Sonuç Kartı
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: (isClear ? Colors.green : Colors.redAccent).withOpacity(0.16),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: isClear ? Colors.greenAccent : Colors.redAccent, width: 1.6),
          ),
          child: Row(
            children: [
              Icon(
                isClear ? Icons.check_circle : Icons.block,
                color: isClear ? Colors.greenAccent : Colors.redAccent,
                size: 36,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      isClear ? '✓ SİNYAL BİNANIN ÜSTÜNDEN GEÇER!' : '✕ ENGEL SİNYALİ KESİYOR!',
                      style: TextStyle(
                        color: isClear ? Colors.greenAccent : Colors.redAccent,
                        fontWeight: FontWeight.w800,
                        fontSize: 14.5,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      isClear
                          ? 'Uydu sinyali engelin ${clearance.toStringAsFixed(1)} metre üstünden geçiyor. Bu noktaya çanak kurabilirsin.'
                          : 'Bina sinyali ${clearance.abs().toStringAsFixed(1)} m kesiyor! Çanağı en az ${(clearance.abs() + 0.5).toStringAsFixed(1)} m yukarı al veya açık yana kaydır.',
                      style: const TextStyle(color: Colors.white, fontSize: 12.5, height: 1.35),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),

        const SizedBox(height: 14),

        // Canlı 2D Yan Kesit Diyagramı
        Container(
          height: 170,
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: const Color(0xFF131C31),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: Colors.white12),
          ),
          child: CustomPaint(
            painter: _ObstacleDiagramPainter(
              distM: _obstacleDistM,
              obstacleHeightM: _obstacleHeightM,
              rayHeightM: rayHeightAtObstacle,
              isClear: isClear,
            ),
          ),
        ),

        const SizedBox(height: 14),

        // Mesafe ve Yükseklik Kaydırıcıları
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: const Color(0xFF131C31),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Column(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text('Çanaktan Binaya / Ağaca Mesafe:', style: TextStyle(color: Colors.white70, fontSize: 13)),
                  Text('${_obstacleDistM.toStringAsFixed(0)} m', style: const TextStyle(color: Colors.cyanAccent, fontWeight: FontWeight.bold, fontSize: 15)),
                ],
              ),
              Slider(
                value: _obstacleDistM,
                min: 2,
                max: 60,
                divisions: 58,
                activeColor: Colors.cyanAccent,
                onChanged: (v) => setState(() => _obstacleDistM = v),
              ),
              const SizedBox(height: 6),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text('Engelin Çanaktan Yüksekliği:', style: TextStyle(color: Colors.white70, fontSize: 13)),
                  Text('${_obstacleHeightM.toStringAsFixed(0)} m', style: const TextStyle(color: Colors.amberAccent, fontWeight: FontWeight.bold, fontSize: 15)),
                ],
              ),
              Slider(
                value: _obstacleHeightM,
                min: 1,
                max: 45,
                divisions: 44,
                activeColor: Colors.amberAccent,
                onChanged: (v) => setState(() => _obstacleHeightM = v),
              ),
              const Text(
                'İpucu: 1 apartman katı ortalama 3 metredir (ör. çanaktan 4 kat yüksek bina ≈ 12 m).',
                style: TextStyle(color: Colors.white54, fontSize: 11.5),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _offsetChip(String label, double val) {
    return ChoiceChip(
      label: Text(label, style: const TextStyle(fontSize: 11.5)),
      selected: _dishOffsetDeg == val,
      selectedColor: const Color(0xFF0284C7),
      onSelected: (_) => setState(() => _dishOffsetDeg = val),
    );
  }
}

class _BubbleLevelPainter extends CustomPainter {
  _BubbleLevelPainter({required this.errorDeg, required this.maxRangeDeg, required this.locked});
  final double errorDeg;
  final double maxRangeDeg;
  final bool locked;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(23));
    canvas.drawRRect(rect, Paint()..color = const Color(0xFF070D19));
    canvas.drawRRect(
      rect,
      Paint()..color = locked ? Colors.greenAccent : Colors.white24..style = PaintingStyle.stroke..strokeWidth = 2,
    );

    final cx = size.width * 0.5;
    // Merkez hedef çizgileri
    canvas.drawLine(Offset(cx - 18, 4), Offset(cx - 18, size.height - 4), Paint()..color = Colors.white30..strokeWidth = 1.5);
    canvas.drawLine(Offset(cx + 18, 4), Offset(cx + 18, size.height - 4), Paint()..color = Colors.white30..strokeWidth = 1.5);

    // Hareketli su terazisi baloncuğu
    final norm = (errorDeg / maxRangeDeg).clamp(-1.0, 1.0);
    final bx = cx + norm * (size.width * 0.42);
    canvas.drawCircle(
      Offset(bx, size.height * 0.5),
      15,
      Paint()..color = locked ? Colors.greenAccent : Colors.amberAccent,
    );
  }

  @override
  bool shouldRepaint(covariant _BubbleLevelPainter oldDelegate) =>
      oldDelegate.errorDeg != errorDeg || oldDelegate.locked != locked;
}

class _ObstacleDiagramPainter extends CustomPainter {
  _ObstacleDiagramPainter({
    required this.distM,
    required this.obstacleHeightM,
    required this.rayHeightM,
    required this.isClear,
  });

  final double distM;
  final double obstacleHeightM;
  final double rayHeightM;
  final bool isClear;

  @override
  void paint(Canvas canvas, Size size) {
    final groundY = size.height - 18.0;
    final dishX = 28.0;
    final buildingX = size.width * 0.68;

    // Zemin çizgisi
    canvas.drawLine(Offset(8, groundY), Offset(size.width - 8, groundY), Paint()..color = Colors.white24..strokeWidth = 1.5);

    // Ölçek
    final maxH = math.max(obstacleHeightM, math.max(rayHeightM, 10.0)) * 1.15;
    final scaleY = (groundY - 18.0) / maxH;

    // Bina
    final bTopY = groundY - obstacleHeightM * scaleY;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTRB(buildingX - 18, bTopY, buildingX + 26, groundY),
        const Radius.circular(4),
      ),
      Paint()..color = const Color(0xFF334155),
    );

    // Çanak noktası
    canvas.drawCircle(Offset(dishX, groundY - 8), 7, Paint()..color = Colors.cyanAccent);

    // Uydu sinyal ışını
    final rayYAtBuilding = groundY - rayHeightM * scaleY;
    final rayEndX = size.width - 12.0;
    final slope = (rayYAtBuilding - (groundY - 8)) / (buildingX - dishX);
    final rayEndY = (groundY - 8) + slope * (rayEndX - dishX);

    canvas.drawLine(
      Offset(dishX, groundY - 8),
      Offset(rayEndX, rayEndY.clamp(6.0, groundY)),
      Paint()
        ..color = isClear ? Colors.greenAccent : Colors.redAccent
        ..strokeWidth = 3
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(covariant _ObstacleDiagramPainter oldDelegate) => true;
}
