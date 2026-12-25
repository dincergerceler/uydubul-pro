import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:sensors_plus/sensors_plus.dart';
import '../data/channel_database.dart';
import '../models/satellite.dart';
import '../services/app_settings.dart';
import '../services/satfinder_audio_service.dart';
import '../services/satellite_math.dart';
import '../widgets/visual_guide_sheet.dart';
import 'settings_screen.dart';

/// Satfinder'sız Hassas Çanak Ayar Merkezi:
/// 0) ÇANAĞA YASLA: Metalden etkilenmeyen ±0.2° Dijital Eğim Terazisi
/// 1) LNB TERAZİSİ: Canlı LNB Skew Terazisi
/// 2) İNCE AYAR (JİROSKOP): ±0.05° Mikro Tarama + Sol/Sağ Sınır Çift Kenar Ortalaması!
/// 3) ENGEL TESTİ: Bina / Ağaç Sinyal Kesim Testi
class PrecisionDishScreen extends StatefulWidget {
  const PrecisionDishScreen({
    super.key,
    required this.userLat,
    required this.userLon,
    required this.selectedSatellite,
    required this.onSelectSatellite,
    required this.isActive,
  });

  final double userLat;
  final double userLon;
  final SatelliteInfo selectedSatellite;
  final ValueChanged<SatelliteInfo> onSelectSatellite;
  final bool isActive;

  @override
  State<PrecisionDishScreen> createState() => _PrecisionDishScreenState();
}

class _PrecisionDishScreenState extends State<PrecisionDishScreen> {
  int _mode = 0; // 0: Dish Tilt, 1: LNB Level, 2: Gyro Fine-Tune, 3: Obstacle Test
  double _dishOffsetDeg = appSettings.defaultDishOffsetDeg;
  bool _beepEnabled = appSettings.beepEnabled;

  // İvmeölçer (Eğim & LNB & yerçekimi vektörü)
  double _livePitchDeg = 19.0;
  double _liveRollDeg = 0.0;
  double _gx = 0.0, _gy = 9.81, _gz = 0.0;
  StreamSubscription<AccelerometerEvent>? _accelSub;

  // Jiroskop İnce Ayar (Metalden %0 etkilenen yerçekimi izdüşümlü yatay dönüş)
  StreamSubscription<GyroscopeEvent>? _gyroSub;
  DateTime? _lastGyroTime;
  double _gyroYawDeg = 0.0;
  double? _leftEdgeDeg;
  double? _rightEdgeDeg;

  bool _wasLocked = false;

  // Engel Testi
  double _obstacleDistM = 15.0;
  double _obstacleHeightM = 10.0;

  @override
  void initState() {
    super.initState();
    _syncSensorSubscriptions();
  }

  @override
  void didUpdateWidget(covariant PrecisionDishScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.isActive != widget.isActive) {
      _syncSensorSubscriptions();
    }
  }

  void _syncSensorSubscriptions() {
    final isMobile = !kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.iOS ||
            defaultTargetPlatform == TargetPlatform.android);
    if (!isMobile) return;

    if (widget.isActive) {
      _accelSub ??= accelerometerEventStream(
        samplingPeriod: const Duration(milliseconds: 50),
      ).listen(_onAccel);

      if (_mode == 2) {
        _lastGyroTime = null;
        _gyroSub ??= gyroscopeEventStream(
          samplingPeriod: const Duration(milliseconds: 25),
        ).listen(_onGyro);
      } else {
        _gyroSub?.cancel();
        _gyroSub = null;
        _lastGyroTime = null;
      }
    } else {
      _accelSub?.cancel();
      _accelSub = null;
      _gyroSub?.cancel();
      _gyroSub = null;
      _lastGyroTime = null;
      _wasLocked = false;
    }
  }

  void _onAccel(AccelerometerEvent e) {
    if (!mounted || !widget.isActive) return;
    final norm = math.sqrt(e.x * e.x + e.y * e.y + e.z * e.z);
    if (norm < 0.1) return;

    _gx = _gx * 0.75 + e.x * 0.25;
    _gy = _gy * 0.75 + e.y * 0.25;
    _gz = _gz * 0.75 + e.z * 0.25;

    final pitch = math.atan2(e.z, e.y) * 180.0 / math.pi;
    final roll = math.atan2(-e.x, e.y) * 180.0 / math.pi;

    setState(() {
      _livePitchDeg = _livePitchDeg * 0.78 + pitch.clamp(-10.0, 90.0) * 0.22;
      _liveRollDeg = _liveRollDeg * 0.78 + roll.clamp(-60.0, 60.0) * 0.22;
    });

    if (_mode == 0 || _mode == 1) {
      _checkTiltOrLnbBeep();
    }
  }

  void _onGyro(GyroscopeEvent e) {
    if (!mounted || !widget.isActive || _mode != 2) return;
    final now = DateTime.now();
    if (_lastGyroTime == null) {
      _lastGyroTime = now;
      return;
    }
    final dt = now.difference(_lastGyroTime!).inMicroseconds / 1000000.0;
    _lastGyroTime = now;
    if (dt <= 0 || dt > 0.25) return;

    // Yerçekimi birim vektörü üzerine jiroskop izdüşümü = telefon nasıl durursa dursun gerçek yatay çanak dönüşü!
    final gNorm = math.sqrt(_gx * _gx + _gy * _gy + _gz * _gz);
    if (gNorm < 0.5) return;
    final yawRadPerSec = (e.x * _gx + e.y * _gy + e.z * _gz) / gNorm;

    // Mikro sensör gürültü filtresi (drift engelleme)
    if (yawRadPerSec.abs() < 0.006) return;

    final deltaDeg = -yawRadPerSec * dt * 180.0 / math.pi;
    setState(() {
      _gyroYawDeg = (_gyroYawDeg + deltaDeg).clamp(-35.0, 35.0);
    });

    _checkFineTuneBeep();
  }

  void _checkTiltOrLnbBeep() {
    if (!widget.isActive || !_beepEnabled) return;
    final angles = SatelliteMath.calculateLookAngles(
      userLatDeg: widget.userLat,
      userLonDeg: widget.userLon,
      satLonDeg: widget.selectedSatellite.longitudeDeg,
    );

    final target = _mode == 0 ? (angles.elevationDeg - _dishOffsetDeg) : angles.lnbSkewDeg;
    final current = _mode == 0 ? _livePitchDeg : _liveRollDeg;
    final err = (target - current).abs();
    final lockThreshold = _mode == 0 ? 0.7 : 1.0;
    final locked = err <= lockThreshold;

    if (locked && !_wasLocked) {
      _wasLocked = true;
      SatfinderAudioService.instance.playLockConfirmed();
    } else if (!locked) {
      _wasLocked = false;
    }

    SatfinderAudioService.instance.playProximityTone(
      errorDeg: err,
      lockThresholdDeg: lockThreshold,
      maxRangeDeg: 25.0,
    );
  }

  void _checkFineTuneBeep() {
    if (!widget.isActive || !_beepEnabled) return;
    if (_leftEdgeDeg == null || _rightEdgeDeg == null) return;

    final targetCenter = (_leftEdgeDeg! + _rightEdgeDeg!) / 2.0;
    final err = (targetCenter - _gyroYawDeg).abs();
    final locked = err <= 0.18;

    if (locked && !_wasLocked) {
      _wasLocked = true;
      SatfinderAudioService.instance.playLockConfirmed();
    } else if (!locked) {
      _wasLocked = false;
    }

    SatfinderAudioService.instance.playProximityTone(
      errorDeg: err,
      lockThresholdDeg: 0.18,
      maxRangeDeg: 4.0,
    );
  }

  @override
  void dispose() {
    _accelSub?.cancel();
    _gyroSub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: appSettings,
      builder: (context, _) {
        final angles = SatelliteMath.calculateLookAngles(
          userLatDeg: widget.userLat,
          userLonDeg: widget.userLon,
          satLonDeg: widget.selectedSatellite.longitudeDeg,
        );
        final theme = Theme.of(context);
        final accent = theme.colorScheme.primary;
        final isDark = theme.brightness == Brightness.dark;
        final cardBg = isDark ? const Color(0xFF131C31) : Colors.white;
        final borderCol = accent.withOpacity(isDark ? 0.22 : 0.25);

        return Scaffold(
          appBar: AppBar(
            title: Text('${appSettings.t('tab_align')} • ${widget.selectedSatellite.shortName}'),
            actions: [
              if (_mode != 3)
                IconButton(
                  tooltip: appSettings.t('beep_sound'),
                  icon: Icon(
                    _beepEnabled ? Icons.volume_up : Icons.volume_off,
                    color: _beepEnabled ? Colors.greenAccent : null,
                  ),
                  onPressed: () {
                    setState(() => _beepEnabled = !_beepEnabled);
                    appSettings.setBeepEnabled(_beepEnabled);
                    if (_beepEnabled) {
                      SatfinderAudioService.instance.playLockConfirmed();
                    }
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
              // Uydu Seçici
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
                  decoration: BoxDecoration(
                    color: cardBg,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: borderCol),
                  ),
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<SatelliteInfo>(
                      value: widget.selectedSatellite,
                      isExpanded: true,
                      iconEnabledColor: accent,
                      items: ChannelDatabase.satellites
                          .map((s) => DropdownMenuItem(
                                value: s,
                                child: Text(
                                  '${s.shortName} — ${s.region}',
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5),
                                ),
                              ))
                          .toList(),
                      onChanged: (sat) {
                        if (sat != null) widget.onSelectSatellite(sat);
                      },
                    ),
                  ),
                ),
              ),

              // 4 Mod Seçici (Çanağa Yasla, LNB, İnce Ayar, Engel Testi)
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 6, 10, 6),
                child: SegmentedButton<int>(
                  showSelectedIcon: false,
                  segments: [
                    ButtonSegment(value: 0, label: Text(appSettings.t('align_dish_back'), style: const TextStyle(fontSize: 11))),
                    ButtonSegment(value: 1, label: Text(appSettings.t('align_lnb'), style: const TextStyle(fontSize: 11))),
                    ButtonSegment(value: 2, label: Text('🎯 ${appSettings.t('align_fine')}', style: const TextStyle(fontSize: 11))),
                    ButtonSegment(value: 3, label: Text(appSettings.t('align_obstacle'), style: const TextStyle(fontSize: 11))),
                  ],
                  selected: {_mode},
                  onSelectionChanged: (s) {
                    setState(() => _mode = s.first);
                    _syncSensorSubscriptions();
                  },
                ),
              ),

              Expanded(
                child: _mode == 0
                    ? _buildDishTiltMode(angles, cardBg, borderCol, accent, isDark)
                    : _mode == 1
                        ? _buildLnbTiltMode(angles, cardBg, borderCol, accent, isDark)
                        : _mode == 2
                            ? _buildGyroFineTuneMode(angles, cardBg, borderCol, accent, isDark)
                            : _buildObstacleTestMode(angles, cardBg, borderCol, accent, isDark),
              ),
            ],
          ),
        );
      },
    );
  }

  /// MOD 2: 🎯 JİROSKOP MİKRO İNCE AYAR & ÇİFT KENAR ORTALAMASI
  Widget _buildGyroFineTuneMode(
    SatelliteLookAngles angles,
    Color cardBg,
    Color borderCol,
    Color accent,
    bool isDark,
  ) {
    final hasBothEdges = _leftEdgeDeg != null && _rightEdgeDeg != null;
    final targetCenter = hasBothEdges ? (_leftEdgeDeg! + _rightEdgeDeg!) / 2.0 : 0.0;
    final diffToCenter = targetCenter - _gyroYawDeg;
    final locked = hasBothEdges && diffToCenter.abs() <= 0.18;
    final beamWidth = hasBothEdges ? (_rightEdgeDeg! - _leftEdgeDeg!).abs() : 0.0;

    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        // 10x Zoomed Micro Crosshair Kartı
        AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: locked
                ? (isDark ? Colors.green.shade900.withOpacity(0.55) : Colors.green.shade50)
                : cardBg,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: locked ? Colors.green : accent.withOpacity(0.45),
              width: locked ? 2.5 : 1.2,
            ),
          ),
          child: Column(
            children: [
              Text(
                appSettings.t('fine_title'),
                textAlign: TextAlign.center,
                style: TextStyle(color: accent, fontWeight: FontWeight.bold, fontSize: 13),
              ),
              const SizedBox(height: 8),
              Text(
                locked
                    ? appSettings.t('fine_center_locked')
                    : hasBothEdges
                        ? (diffToCenter > 0
                            ? '${appSettings.t('fine_go_right')} (${diffToCenter.abs().toStringAsFixed(2)}°)'
                            : '${appSettings.t('fine_go_left')} (${diffToCenter.abs().toStringAsFixed(2)}°)')
                        : appSettings.t('fine_mark_both'),
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: locked
                      ? (isDark ? Colors.greenAccent : Colors.green.shade800)
                      : Colors.amber.shade700,
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 14),

              // 10x Mikro Nişangah Ölçeği (±5.0°)
              SizedBox(
                height: 76,
                width: double.infinity,
                child: CustomPaint(
                  painter: _MicroCrosshairPainter(
                    currentYawDeg: _gyroYawDeg,
                    leftEdgeDeg: _leftEdgeDeg,
                    rightEdgeDeg: _rightEdgeDeg,
                    locked: locked,
                    accent: accent,
                  ),
                ),
              ),

              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  Column(
                    children: [
                      Text(appSettings.t('fine_gyro_angle'), style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w600)),
                      Text(
                        '${_gyroYawDeg >= 0 ? '+' : ''}${_gyroYawDeg.toStringAsFixed(2)}°',
                        style: TextStyle(
                          color: locked ? Colors.greenAccent : accent,
                          fontSize: 26,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ],
                  ),
                  if (hasBothEdges)
                    Column(
                      children: [
                        Text(appSettings.t('fine_beam_width'), style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w600)),
                        Text(
                          '${beamWidth.toStringAsFixed(2)}°',
                          style: const TextStyle(
                            color: Colors.amberAccent,
                            fontSize: 26,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ],
                    ),
                ],
              ),
              const SizedBox(height: 16),

              // 3 Büyük Çatı Dostu Buton: Sol Sınır | 0.0° Sıfırla | Sağ Sınır
              Row(
                children: [
                  Expanded(
                    child: FilledButton.tonal(
                      style: FilledButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        backgroundColor: _leftEdgeDeg != null ? Colors.amber.withOpacity(0.25) : null,
                      ),
                      onPressed: () {
                        if (appSettings.hapticEnabled) HapticFeedback.mediumImpact();
                        setState(() => _leftEdgeDeg = _gyroYawDeg);
                      },
                      child: Column(
                        children: [
                          Text(appSettings.t('fine_left_edge'), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                          if (_leftEdgeDeg != null)
                            Text('${_leftEdgeDeg!.toStringAsFixed(2)}°', style: const TextStyle(fontSize: 11)),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: FilledButton(
                      style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 12)),
                      onPressed: () {
                        if (appSettings.hapticEnabled) HapticFeedback.lightImpact();
                        setState(() {
                          _gyroYawDeg = 0.0;
                          _leftEdgeDeg = null;
                          _rightEdgeDeg = null;
                          _wasLocked = false;
                        });
                      },
                      child: Text(appSettings.t('fine_zero'), textAlign: TextAlign.center, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: FilledButton.tonal(
                      style: FilledButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        backgroundColor: _rightEdgeDeg != null ? Colors.amber.withOpacity(0.25) : null,
                      ),
                      onPressed: () {
                        if (appSettings.hapticEnabled) HapticFeedback.mediumImpact();
                        setState(() => _rightEdgeDeg = _gyroYawDeg);
                      },
                      child: Column(
                        children: [
                          Text(appSettings.t('fine_right_edge'), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                          if (_rightEdgeDeg != null)
                            Text('${_rightEdgeDeg!.toStringAsFixed(2)}°', style: const TextStyle(fontSize: 11)),
                        ],
                      ),
                    ),
                  ),
                ],
              ),

              if (_leftEdgeDeg != null || _rightEdgeDeg != null) ...[
                const SizedBox(height: 8),
                TextButton.icon(
                  onPressed: () => setState(() {
                    _leftEdgeDeg = null;
                    _rightEdgeDeg = null;
                    _wasLocked = false;
                  }),
                  icon: const Icon(Icons.refresh, size: 16),
                  label: Text(appSettings.t('fine_clear_edges'), style: const TextStyle(fontSize: 12)),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: cardBg,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: borderCol),
          ),
          child: Text(
            appSettings.t('fine_step1'),
            textAlign: TextAlign.center,
            style: TextStyle(
              color: Theme.of(context).colorScheme.onSurface.withOpacity(0.75),
              fontSize: 12.5,
              height: 1.45,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildDishTiltMode(
    SatelliteLookAngles angles,
    Color cardBg,
    Color borderCol,
    Color accent,
    bool isDark,
  ) {
    final targetDishFace = (angles.elevationDeg - _dishOffsetDeg).clamp(0.0, 85.0);
    final diff = targetDishFace - _livePitchDeg;
    final locked = diff.abs() <= 0.7;

    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: cardBg,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: borderCol),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                appSettings.t('dish_type_title'),
                style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurface.withOpacity(0.7)),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: [
                  _offsetChip(appSettings.t('offset_22'), 22.0),
                  _offsetChip(appSettings.t('offset_24'), 24.0),
                  _offsetChip(appSettings.t('offset_0'), 0.0),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        DishPlacementDiagram(
          isLnbMode: false,
          dishOffsetDeg: _dishOffsetDeg,
        ),
        const SizedBox(height: 12),

        AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: locked
                ? (isDark ? Colors.green.shade900.withOpacity(0.55) : Colors.green.shade50)
                : cardBg,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: locked ? Colors.green : accent.withOpacity(0.45),
              width: locked ? 2.5 : 1.2,
            ),
          ),
          child: Column(
            children: [
              Text(
                locked
                    ? appSettings.t('tilt_locked')
                    : (diff > 0
                        ? '${appSettings.t('tilt_raise')} (${diff.abs().toStringAsFixed(1)}°)'
                        : '${appSettings.t('tilt_lower')} (${diff.abs().toStringAsFixed(1)}°)'),
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: locked ? (isDark ? Colors.greenAccent : Colors.green.shade800) : Colors.amber.shade700,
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
                      Text(appSettings.t('target_tilt'), style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600)),
                      Text(
                        '${targetDishFace.toStringAsFixed(1)}°',
                        style: TextStyle(color: accent, fontSize: 30, fontWeight: FontWeight.w900),
                      ),
                    ],
                  ),
                  Column(
                    children: [
                      Text(appSettings.t('live_measure'), style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600)),
                      Text(
                        '${_livePitchDeg.toStringAsFixed(1)}°',
                        style: TextStyle(
                          color: locked ? (isDark ? Colors.greenAccent : Colors.green.shade700) : null,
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
                  painter: _BubbleLevelPainter(errorDeg: diff, maxRangeDeg: 20.0, locked: locked),
                ),
              ),
              const SizedBox(height: 12),
              Text(
                appSettings.t('tilt_how'),
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurface.withOpacity(0.68),
                  fontSize: 12,
                  height: 1.4,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildLnbTiltMode(
    SatelliteLookAngles angles,
    Color cardBg,
    Color borderCol,
    Color accent,
    bool isDark,
  ) {
    final targetSkew = angles.lnbSkewDeg;
    final diff = targetSkew - _liveRollDeg;
    final locked = diff.abs() <= 1.0;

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
            color: locked
                ? (isDark ? Colors.green.shade900.withOpacity(0.55) : Colors.green.shade50)
                : cardBg,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: locked ? Colors.green : Colors.amber.withOpacity(0.5),
              width: locked ? 2.5 : 1.2,
            ),
          ),
          child: Column(
            children: [
              Text(
                locked
                    ? appSettings.t('lnb_locked')
                    : (diff < 0
                        ? '${appSettings.t('lnb_ccw')} (${diff.abs().toStringAsFixed(1)}°)'
                        : '${appSettings.t('lnb_cw')} (${diff.abs().toStringAsFixed(1)}°)'),
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: locked ? (isDark ? Colors.greenAccent : Colors.green.shade800) : Colors.amber.shade700,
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
                      Text(appSettings.t('target_skew'), style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600)),
                      Text(
                        '${targetSkew.toStringAsFixed(1)}°',
                        style: TextStyle(color: accent, fontSize: 30, fontWeight: FontWeight.w900),
                      ),
                    ],
                  ),
                  Column(
                    children: [
                      Text(appSettings.t('live_angle'), style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600)),
                      Text(
                        '${_liveRollDeg.toStringAsFixed(1)}°',
                        style: TextStyle(
                          color: locked ? (isDark ? Colors.greenAccent : Colors.green.shade700) : null,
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
              Text(
                appSettings.t('lnb_how'),
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurface.withOpacity(0.68),
                  fontSize: 12,
                  height: 1.4,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildObstacleTestMode(
    SatelliteLookAngles angles,
    Color cardBg,
    Color borderCol,
    Color accent,
    bool isDark,
  ) {
    final elRad = angles.elevationDeg * math.pi / 180.0;
    final rayHeightAtObstacle = _obstacleDistM * math.tan(elRad);
    final clearance = rayHeightAtObstacle - _obstacleHeightM;
    final isClear = clearance >= 0.3;

    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: (isClear ? Colors.green : Colors.redAccent).withOpacity(0.14),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: isClear ? Colors.green : Colors.redAccent, width: 1.6),
          ),
          child: Row(
            children: [
              Icon(
                isClear ? Icons.check_circle : Icons.block,
                color: isClear ? Colors.green : Colors.redAccent,
                size: 36,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      isClear ? appSettings.t('obs_clear') : appSettings.t('obs_blocked'),
                      style: TextStyle(
                        color: isClear ? (isDark ? Colors.greenAccent : Colors.green.shade800) : Colors.redAccent,
                        fontWeight: FontWeight.w800,
                        fontSize: 14.5,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      isClear
                          ? '${appSettings.t('obs_margin_ok')} (+${clearance.toStringAsFixed(1)} m)'
                          : '${appSettings.t('obs_margin_bad')} (-${clearance.abs().toStringAsFixed(1)} m)',
                      style: const TextStyle(fontSize: 12.5, height: 1.35),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Container(
          height: 170,
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: cardBg,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: borderCol),
          ),
          child: CustomPaint(
            painter: _ObstacleDiagramPainter(
              distM: _obstacleDistM,
              obstacleHeightM: _obstacleHeightM,
              rayHeightM: rayHeightAtObstacle,
              isClear: isClear,
              isDark: isDark,
              accent: accent,
            ),
          ),
        ),
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: cardBg,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: borderCol),
          ),
          child: Column(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(appSettings.t('obs_dist'), style: const TextStyle(fontSize: 13)),
                  Text('${_obstacleDistM.toStringAsFixed(0)} m', style: TextStyle(color: accent, fontWeight: FontWeight.bold, fontSize: 15)),
                ],
              ),
              Slider(
                value: _obstacleDistM,
                min: 2,
                max: 60,
                divisions: 58,
                onChanged: (v) => setState(() => _obstacleDistM = v),
              ),
              const SizedBox(height: 6),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(appSettings.t('obs_height'), style: const TextStyle(fontSize: 13)),
                  Text('${_obstacleHeightM.toStringAsFixed(0)} m', style: TextStyle(color: Colors.amber.shade700, fontWeight: FontWeight.bold, fontSize: 15)),
                ],
              ),
              Slider(
                value: _obstacleHeightM,
                min: 1,
                max: 45,
                divisions: 44,
                activeColor: Colors.amber.shade700,
                onChanged: (v) => setState(() => _obstacleHeightM = v),
              ),
              Text(
                appSettings.t('obs_floor_tip'),
                style: TextStyle(color: Theme.of(context).colorScheme.onSurface.withOpacity(0.6), fontSize: 11.5),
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
      onSelected: (_) => setState(() => _dishOffsetDeg = val),
    );
  }
}

/// 10x Yakınlaştırılmış Jiroskop Mikro Nişangahı (±5.0° ölçek + Sol/Sağ Sınır + Tam Merkez).
class _MicroCrosshairPainter extends CustomPainter {
  _MicroCrosshairPainter({
    required this.currentYawDeg,
    required this.leftEdgeDeg,
    required this.rightEdgeDeg,
    required this.locked,
    required this.accent,
  });

  final double currentYawDeg;
  final double? leftEdgeDeg;
  final double? rightEdgeDeg;
  final bool locked;
  final Color accent;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(16));
    canvas.drawRRect(rect, Paint()..color = const Color(0xFF070D19));
    canvas.drawRRect(
      rect,
      Paint()
        ..color = locked ? Colors.greenAccent : Colors.white24
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );

    final cx = size.width * 0.5;
    final cy = size.height * 0.5;
    const rangeDeg = 5.0; // ±5° tam mikro ölçek

    double degToX(double deg) => cx + (deg / rangeDeg).clamp(-1.0, 1.0) * (size.width * 0.44);

    // Derece çizgileri (-5°..+5°)
    for (int d = -4; d <= 4; d++) {
      final x = degToX(d.toDouble());
      final isZero = d == 0;
      canvas.drawLine(
        Offset(x, isZero ? 8 : 22),
        Offset(x, size.height - (isZero ? 8 : 22)),
        Paint()
          ..color = isZero ? Colors.white38 : Colors.white12
          ..strokeWidth = isZero ? 2 : 1,
      );
    }

    // Sol & Sağ Sınır bantları + Tam Merkez hedefi
    if (leftEdgeDeg != null && rightEdgeDeg != null) {
      final lx = degToX(leftEdgeDeg!);
      final rx = degToX(rightEdgeDeg!);
      final minX = math.min(lx, rx);
      final maxX = math.max(lx, rx);
      canvas.drawRect(
        Rect.fromLTRB(minX, 12, maxX, size.height - 12),
        Paint()..color = Colors.greenAccent.withOpacity(0.16),
      );
      final centerX = (lx + rx) / 2.0;
      canvas.drawLine(
        Offset(centerX, 6),
        Offset(centerX, size.height - 6),
        Paint()
          ..color = Colors.greenAccent
          ..strokeWidth = 3,
      );
    }

    if (leftEdgeDeg != null) {
      final lx = degToX(leftEdgeDeg!);
      canvas.drawLine(Offset(lx, 10), Offset(lx, size.height - 10), Paint()..color = Colors.amberAccent..strokeWidth = 2.5);
    }
    if (rightEdgeDeg != null) {
      final rx = degToX(rightEdgeDeg!);
      canvas.drawLine(Offset(rx, 10), Offset(rx, size.height - 10), Paint()..color = Colors.amberAccent..strokeWidth = 2.5);
    }

    // Canlı Jiroskop İmleci
    final curX = degToX(currentYawDeg);
    canvas.drawCircle(
      Offset(curX, cy),
      13,
      Paint()..color = locked ? Colors.greenAccent : accent,
    );
    canvas.drawCircle(
      Offset(curX, cy),
      5,
      Paint()..color = Colors.black,
    );
  }

  @override
  bool shouldRepaint(covariant _MicroCrosshairPainter oldDelegate) =>
      oldDelegate.currentYawDeg != currentYawDeg ||
      oldDelegate.leftEdgeDeg != leftEdgeDeg ||
      oldDelegate.rightEdgeDeg != rightEdgeDeg ||
      oldDelegate.locked != locked;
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
      Paint()
        ..color = locked ? Colors.greenAccent : Colors.white24
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );

    final cx = size.width * 0.5;
    canvas.drawLine(Offset(cx - 18, 4), Offset(cx - 18, size.height - 4), Paint()..color = Colors.white30..strokeWidth = 1.5);
    canvas.drawLine(Offset(cx + 18, 4), Offset(cx + 18, size.height - 4), Paint()..color = Colors.white30..strokeWidth = 1.5);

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
    required this.isDark,
    required this.accent,
  });

  final double distM;
  final double obstacleHeightM;
  final double rayHeightM;
  final bool isClear;
  final bool isDark;
  final Color accent;

  @override
  void paint(Canvas canvas, Size size) {
    final groundY = size.height - 18.0;
    final dishX = 28.0;
    final buildingX = size.width * 0.68;
    final lineCol = isDark ? Colors.white24 : Colors.black26;

    canvas.drawLine(Offset(8, groundY), Offset(size.width - 8, groundY), Paint()..color = lineCol..strokeWidth = 1.5);

    final maxH = math.max(obstacleHeightM, math.max(rayHeightM, 10.0)) * 1.15;
    final scaleY = (groundY - 18.0) / maxH;

    final dishPos = Offset(dishX, groundY - 8);
    canvas.drawCircle(dishPos, 8, Paint()..color = accent);

    final bHeightPx = obstacleHeightM * scaleY;
    final bRect = Rect.fromLTWH(buildingX - 18, groundY - bHeightPx, 36, bHeightPx);
    canvas.drawRect(bRect, Paint()..color = isDark ? Colors.white12 : Colors.black12);
    canvas.drawRect(bRect, Paint()..color = isDark ? Colors.white54 : Colors.black45..style = PaintingStyle.stroke..strokeWidth = 1.5);

    final rayYAtBuilding = groundY - (rayHeightM * scaleY).clamp(0.0, groundY - 10);
    final endX = size.width - 14.0;
    final slope = (rayYAtBuilding - dishPos.dy) / (buildingX - dishX);
    final endY = (dishPos.dy + slope * (endX - dishX)).clamp(8.0, groundY);

    canvas.drawLine(
      dishPos,
      Offset(endX, endY),
      Paint()
        ..color = isClear ? Colors.greenAccent : Colors.redAccent
        ..strokeWidth = 3
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(covariant _ObstacleDiagramPainter oldDelegate) =>
      oldDelegate.distM != distM ||
      oldDelegate.obstacleHeightM != obstacleHeightM ||
      oldDelegate.rayHeightM != rayHeightM ||
      oldDelegate.isClear != isClear;
}
