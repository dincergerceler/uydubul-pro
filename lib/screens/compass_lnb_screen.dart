import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_compass/flutter_compass.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart' hide Path;
import '../data/channel_database.dart';
import '../models/satellite.dart';
import '../services/app_settings.dart';
import '../services/satfinder_audio_service.dart';
import '../services/satellite_math.dart';
import '../widgets/visual_guide_sheet.dart';
import 'settings_screen.dart';

/// SatAlign Pro (DARG Studio) Özgün Havacılık/Radar HUD Pusula + Canlı Dönen Uydu Haritası:
/// - Şehir menüsünün en üstünde "📍 Mevcut Konum (GPS)" seçeneği
/// - Harita telefonun baktığı yöne göre canlı olarak döner (Heading-Up); üstteki sabit nişan oku ile uydu ışını üst üste gelince YEŞİL kilitlenir!
/// - Özgün DARG Studio Radar Pusula kadranı (iç içe radar halkaları, hedef ışın demeti, kilit yayı ve HUD telemetri şeridi)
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
    required this.isActive,
  });

  final double userLat;
  final double userLon;
  final String locationLabel;
  final SatelliteInfo selectedSatellite;
  final ValueChanged<SatelliteInfo> onSelectSatellite;
  final ValueChanged<CityPreset> onSelectCity;
  final VoidCallback onRequestGps;
  final bool isActive;

  @override
  State<CompassLnbScreen> createState() => _CompassLnbScreenState();
}

class _CompassLnbScreenState extends State<CompassLnbScreen> {
  final ValueNotifier<double> _headingNotifier = ValueNotifier(160.0);
  final MapController _mapController = MapController();
  StreamSubscription<CompassEvent>? _compassSub;

  bool _showMap = false;
  bool _satelliteTiles = true;
  bool _rotateMapWithCompass = true; // Harita mevcut yöne göre canlı dönsün!
  double _mapZoom = 17.5;
  bool _wasDirectionLocked = false;
  bool _mapReady = false;

  @override
  void initState() {
    super.initState();
    final isMobile = !kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.iOS ||
            defaultTargetPlatform == TargetPlatform.android);
    if (isMobile) {
      _compassSub = FlutterCompass.events?.listen((e) {
        if (!mounted || !widget.isActive || e.heading == null) return;
        final delta = SatelliteMath.shortestAngleDelta(_headingNotifier.value, e.heading!);
        if (delta.abs() < 0.4) return;
        final nextHeading = (_headingNotifier.value + delta * 0.25 + 360) % 360;
        _headingNotifier.value = nextHeading;

        // Canlı Harita telefonun baktığı yöne göre akıcı dönsün!
        if (_showMap && _rotateMapWithCompass && _mapReady) {
          try {
            _mapController.rotate(-nextHeading);
          } catch (_) {}
        }

        final targetAz = SatelliteMath.calculateLookAngles(
          userLatDeg: widget.userLat,
          userLonDeg: widget.userLon,
          satLonDeg: widget.selectedSatellite.longitudeDeg,
        ).azimuthDeg;
        final azErr = SatelliteMath.shortestAngleDelta(nextHeading, targetAz).abs();
        final locked = azErr <= 3.5;

        if (locked && !_wasDirectionLocked) {
          _wasDirectionLocked = true;
          SatfinderAudioService.instance.playLockConfirmed();
        } else if (!locked) {
          _wasDirectionLocked = false;
        }

        if (azErr <= 30.0) {
          SatfinderAudioService.instance.playProximityTone(
            errorDeg: azErr,
            lockThresholdDeg: 3.5,
            maxRangeDeg: 30.0,
          );
        }
      });
    }
  }

  @override
  void didUpdateWidget(covariant CompassLnbScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_showMap && _mapReady && (oldWidget.userLat != widget.userLat || oldWidget.userLon != widget.userLon)) {
      try {
        _mapController.move(LatLng(widget.userLat, widget.userLon), _mapZoom);
      } catch (_) {}
    }
  }

  @override
  void dispose() {
    _compassSub?.cancel();
    _headingNotifier.dispose();
    _mapController.dispose();
    super.dispose();
  }

  LatLng _destinationPoint(double latDeg, double lonDeg, double bearingDeg, double distanceMeters) {
    const earthR = 6371000.0;
    final lat1 = latDeg * math.pi / 180.0;
    final lon1 = lonDeg * math.pi / 180.0;
    final brng = bearingDeg * math.pi / 180.0;
    final angDist = distanceMeters / earthR;

    final lat2 = math.asin(
      math.sin(lat1) * math.cos(angDist) +
          math.cos(lat1) * math.sin(angDist) * math.cos(brng),
    );
    final lon2 = lon1 +
        math.atan2(
          math.sin(brng) * math.sin(angDist) * math.cos(lat1),
          math.cos(angDist) - math.sin(lat1) * math.sin(lat2),
        );
    return LatLng(lat2 * 180.0 / math.pi, lon2 * 180.0 / math.pi);
  }

  String _cardinalLabel(double deg) {
    final isTr = appSettings.effectiveLanguageCode == 'tr';
    final dirs = isTr
        ? ['K', 'KD', 'D', 'GD', 'G', 'GB', 'B', 'KB']
        : ['N', 'NE', 'E', 'SE', 'S', 'SW', 'W', 'NW'];
    final idx = (((deg % 360) + 22.5) ~/ 45) % 8;
    return dirs[idx];
  }

  String _clockPositionText(double skewDeg) {
    final totalMinutes = (360 + skewDeg * 2.0).round();
    final hours = (totalMinutes ~/ 60) % 12;
    final mins = totalMinutes % 60;
    final displayHour = hours == 0 ? 12 : hours;
    final minStr = mins.toString().padLeft(2, '0');
    return '${appSettings.t('compass_clock')} $displayHour:$minStr';
  }

  String _simpleLnbGuide(double skewDeg) {
    final absDeg = skewDeg.abs().toStringAsFixed(0);
    if (skewDeg.abs() < 1.5) return appSettings.t('lnb_straight');
    final clock = _clockPositionText(skewDeg);
    if (skewDeg < 0) return '${appSettings.t('lnb_turn_right')} ($clock, $absDeg°)';
    return '${appSettings.t('lnb_turn_left')} ($clock, $absDeg°)';
  }

  void _openSatellitePicker() {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => ListView.builder(
        itemCount: ChannelDatabase.satellites.length,
        itemBuilder: (_, i) {
          final sat = ChannelDatabase.satellites[i];
          final sel = sat.id == widget.selectedSatellite.id;
          return ListTile(
            leading: Icon(
              Icons.satellite_alt,
              color: sel ? Theme.of(context).colorScheme.primary : null,
            ),
            title: Text(sat.shortName, style: TextStyle(fontWeight: sel ? FontWeight.bold : FontWeight.w500)),
            subtitle: Text('${sat.name} • ${sat.region}'),
            trailing: sel ? Icon(Icons.check_circle, color: Theme.of(context).colorScheme.primary) : null,
            onTap: () {
              widget.onSelectSatellite(sat);
              Navigator.pop(ctx);
            },
          );
        },
      ),
    );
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
        final surfaceBg = isDark ? const Color(0xFF0E172A) : Colors.white;
        final radarBg = isDark ? const Color(0xFF070F1F) : const Color(0xFFF0F6FC);

        return Scaffold(
          appBar: AppBar(
            title: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(appSettings.t('compass_title'), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17.5)),
                Text(
                  widget.locationLabel,
                  style: TextStyle(fontSize: 11, color: accent),
                ),
              ],
            ),
            actions: [
              // Şehir Menüsü: EN ÜSTTE "📍 Mevcut Konum (GPS)"!
              PopupMenuButton<String>(
                tooltip: appSettings.t('city_select'),
                icon: const Icon(Icons.location_on_outlined),
                onSelected: (val) {
                  if (val == '__gps__') {
                    widget.onRequestGps();
                  } else {
                    final city = ChannelDatabase.cities.firstWhere((c) => c.name == val);
                    widget.onSelectCity(city);
                  }
                },
                itemBuilder: (_) => [
                  PopupMenuItem<String>(
                    value: '__gps__',
                    child: Row(
                      children: [
                        Icon(Icons.my_location, size: 18, color: accent),
                        const SizedBox(width: 8),
                        Text(
                          appSettings.t('current_location'),
                          style: TextStyle(fontWeight: FontWeight.bold, color: accent),
                        ),
                      ],
                    ),
                  ),
                  const PopupMenuDivider(),
                  ...ChannelDatabase.cities.map(
                    (c) => PopupMenuItem<String>(value: c.name, child: Text(c.name)),
                  ),
                ],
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
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 24),
            children: [
              // 1. ÖZGÜN DARG ORBITAL HEDEF BAR
              InkWell(
                borderRadius: BorderRadius.circular(16),
                onTap: _openSatellitePicker,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                  decoration: BoxDecoration(
                    color: surfaceBg,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: accent.withOpacity(0.32)),
                  ),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        decoration: BoxDecoration(
                          color: accent.withOpacity(0.16),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: accent.withOpacity(0.55)),
                        ),
                        child: Text(
                          '${widget.selectedSatellite.longitudeDeg.abs().toStringAsFixed(1)}°${widget.selectedSatellite.longitudeDeg >= 0 ? 'E' : 'W'}',
                          style: TextStyle(color: accent, fontWeight: FontWeight.w900, fontSize: 13),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              widget.selectedSatellite.shortName,
                              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15.5),
                            ),
                            Text(
                              widget.selectedSatellite.region,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 11.5, color: theme.colorScheme.onSurface.withOpacity(0.6)),
                            ),
                          ],
                        ),
                      ),
                      Icon(Icons.swap_horiz, color: accent),
                    ],
                  ),
                ),
              ),

              const SizedBox(height: 12),

              // 2. ÖZGÜN RADAR SEÇİCİ (Radar Pusula | Canlı Harita)
              Row(
                children: [
                  Expanded(
                    child: _radarTabBtn(
                      selected: !_showMap,
                      icon: Icons.radar,
                      label: appSettings.t('compass_mode'),
                      accent: accent,
                      isDark: isDark,
                      onTap: () => setState(() => _showMap = false),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _radarTabBtn(
                      selected: _showMap,
                      icon: Icons.public,
                      label: appSettings.t('map_mode'),
                      accent: accent,
                      isDark: isDark,
                      onTap: () {
                        setState(() => _showMap = true);
                        Future.delayed(const Duration(milliseconds: 120), () {
                          if (mounted && _showMap && _rotateMapWithCompass && _mapReady) {
                            try {
                              _mapController.rotate(-_headingNotifier.value);
                            } catch (_) {}
                          }
                        });
                      },
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 12),

              // 3. ANA RADAR PUSULA veya CANLI DÖNEN UYDU HARİTASI
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: radarBg,
                  borderRadius: BorderRadius.circular(22),
                  border: Border.all(color: accent.withOpacity(0.28)),
                ),
                child: !_showMap
                    ? ValueListenableBuilder<double>(
                        valueListenable: _headingNotifier,
                        builder: (_, heading, __) {
                          final diff = SatelliteMath.shortestAngleDelta(heading, angles.azimuthDeg);
                          final locked = diff.abs() <= 3.5;
                          return Column(
                            children: [
                              SizedBox(
                                width: 264,
                                height: 264,
                                child: CustomPaint(
                                  painter: _DargRadarCompassPainter(
                                    headingDeg: heading,
                                    targetAzimuthDeg: angles.azimuthDeg,
                                    locked: locked,
                                    isTr: appSettings.effectiveLanguageCode == 'tr',
                                    cardinalText: _cardinalLabel(heading),
                                    accent: accent,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 12),
                              _buildHudLockBanner(locked, diff, accent, isDark),
                            ],
                          );
                        },
                      )
                    : _buildLiveRotatingMap(angles, accent, isDark),
              ),

              const SizedBox(height: 12),

              // 4. ÖZGÜN HUD TELEMETRİ ŞERİDİ
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                decoration: BoxDecoration(
                  color: surfaceBg,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: accent.withOpacity(0.2)),
                ),
                child: Row(
                  children: [
                    _TelemetryStat(
                      label: appSettings.t('ar_azimuth').toUpperCase(),
                      value: '${angles.azimuthDeg.toStringAsFixed(1)}°',
                      sub: _cardinalLabel(angles.azimuthDeg),
                      color: accent,
                    ),
                    Container(width: 1, height: 42, color: theme.colorScheme.onSurface.withOpacity(0.12)),
                    _TelemetryStat(
                      label: appSettings.t('ar_elevation').toUpperCase(),
                      value: '${angles.elevationDeg.toStringAsFixed(1)}°',
                      sub: 'Offset ${(angles.elevationDeg - appSettings.defaultDishOffsetDeg).clamp(0, 85).toStringAsFixed(1)}°',
                      color: Colors.amberAccent,
                    ),
                    Container(width: 1, height: 42, color: theme.colorScheme.onSurface.withOpacity(0.12)),
                    _TelemetryStat(
                      label: appSettings.t('ar_skew').toUpperCase(),
                      value: '${angles.lnbSkewDeg >= 0 ? '+' : ''}${angles.lnbSkewDeg.toStringAsFixed(1)}°',
                      sub: _clockPositionText(angles.lnbSkewDeg),
                      color: Colors.greenAccent,
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 12),

              // 5. SAAT KADRANLI LNB KILAVUZU
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: surfaceBg,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: Colors.greenAccent.withOpacity(0.24)),
                ),
                child: Row(
                  children: [
                    SizedBox(
                      width: 108,
                      height: 108,
                      child: CustomPaint(
                        painter: _ClockLnbPainter(skewDeg: angles.lnbSkewDeg),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            appSettings.t('compass_skew').toUpperCase(),
                            style: const TextStyle(color: Colors.greenAccent, fontWeight: FontWeight.w800, fontSize: 12),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            _simpleLnbGuide(angles.lnbSkewDeg),
                            style: const TextStyle(fontSize: 13, height: 1.4, fontWeight: FontWeight.w500),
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
      },
    );
  }

  Widget _radarTabBtn({
    required bool selected,
    required IconData icon,
    required String label,
    required Color accent,
    required bool isDark,
    required VoidCallback onTap,
  }) {
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          color: selected ? accent.withOpacity(0.18) : (isDark ? const Color(0xFF0E172A) : Colors.white),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: selected ? accent : (isDark ? Colors.white12 : Colors.black12),
            width: selected ? 1.8 : 1.0,
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 17, color: selected ? accent : null),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: 13,
                color: selected ? accent : null,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHudLockBanner(bool locked, double diff, Color accent, bool isDark) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: locked ? Colors.green.shade800.withOpacity(0.85) : accent.withOpacity(0.12),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: locked ? Colors.greenAccent : accent.withOpacity(0.45),
          width: locked ? 1.8 : 1.0,
        ),
      ),
      child: Row(
        children: [
          Icon(
            locked ? Icons.gps_fixed : Icons.rotate_right,
            color: locked ? Colors.greenAccent : accent,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              locked
                  ? '${appSettings.t('aligned_title')} • ${appSettings.t('aligned_sub')}'
                  : (diff > 0
                      ? '${appSettings.t('ar_turn_right')} ${diff.abs().toStringAsFixed(0)}° →'
                      : '← ${appSettings.t('ar_turn_left')} ${diff.abs().toStringAsFixed(0)}°'),
              style: TextStyle(
                color: locked ? Colors.white : (isDark ? Colors.white : const Color(0xFF0F172A)),
                fontWeight: FontWeight.w800,
                fontSize: 13,
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// CANLI DÖNEN UYDU HARİTASI: Telefonu çevirdikçe harita anlık olarak döner!
  Widget _buildLiveRotatingMap(SatelliteLookAngles angles, Color accent, bool isDark) {
    final userPos = LatLng(widget.userLat, widget.userLon);
    final beamEnd = _destinationPoint(widget.userLat, widget.userLon, angles.azimuthDeg, 500);

    return ValueListenableBuilder<double>(
      valueListenable: _headingNotifier,
      builder: (_, heading, __) {
        final diff = SatelliteMath.shortestAngleDelta(heading, angles.azimuthDeg);
        final locked = diff.abs() <= 3.5;

        return Column(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(18),
              child: Container(
                height: 300,
                decoration: BoxDecoration(
                  border: Border.all(
                    color: locked ? Colors.greenAccent : accent,
                    width: 2.2,
                  ),
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Stack(
                  children: [
                    FlutterMap(
                      mapController: _mapController,
                      options: MapOptions(
                        initialCenter: userPos,
                        initialZoom: _mapZoom,
                        initialRotation: _rotateMapWithCompass ? -heading : 0.0,
                        minZoom: 5,
                        maxZoom: 19,
                        onMapReady: () {
                          _mapReady = true;
                          if (_rotateMapWithCompass) {
                            try {
                              _mapController.rotate(-_headingNotifier.value);
                            } catch (_) {}
                          }
                        },
                      ),
                      children: [
                        TileLayer(
                          urlTemplate: _satelliteTiles
                              ? 'https://server.arcgisonline.com/ArcGIS/rest/services/World_Imagery/MapServer/tile/{z}/{y}/{x}'
                              : 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                          userAgentPackageName: 'com.dargstudio.satalignpro',
                        ),
                        // Hedef uyduya uzanan parlak ışın çizgisi
                        PolylineLayer(
                          polylines: [
                            Polyline(
                              points: [userPos, beamEnd],
                              color: locked ? Colors.greenAccent : accent,
                              strokeWidth: 5.5,
                            ),
                          ],
                        ),
                        MarkerLayer(
                          markers: [
                            Marker(
                              point: userPos,
                              width: 26,
                              height: 26,
                              child: Container(
                                decoration: BoxDecoration(
                                  color: Colors.cyanAccent,
                                  shape: BoxShape.circle,
                                  border: Border.all(color: Colors.white, width: 3),
                                  boxShadow: [
                                    BoxShadow(color: accent.withOpacity(0.7), blurRadius: 10),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),

                    // Üst ortada sabit telefon yön nişangahı (harita döndüğünde ışın buraya hizalanır!)
                    Positioned(
                      top: 6,
                      left: 0,
                      right: 0,
                      child: Center(
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                          decoration: BoxDecoration(
                            color: locked ? Colors.green.shade700 : const Color(0xCC0F172A),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: locked ? Colors.greenAccent : accent),
                          ),
                          child: Text(
                            '▲ ${heading.round()}° ${_cardinalLabel(heading)}',
                            style: const TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.w800),
                          ),
                        ),
                      ),
                    ),

                    // Sağ üst harita kontrolleri (Canlı Dönüş, Uydu/Sokak, +, -)
                    Positioned(
                      right: 10,
                      top: 10,
                      child: Column(
                        children: [
                          _mapCtrlBtn(
                            icon: _rotateMapWithCompass ? Icons.explore : Icons.explore_off,
                            active: _rotateMapWithCompass,
                            accent: accent,
                            tooltip: _rotateMapWithCompass
                                ? appSettings.t('map_rotate_on')
                                : appSettings.t('map_rotate_off'),
                            onTap: () {
                              setState(() => _rotateMapWithCompass = !_rotateMapWithCompass);
                              if (_mapReady) {
                                try {
                                  _mapController.rotate(_rotateMapWithCompass ? -_headingNotifier.value : 0.0);
                                } catch (_) {}
                              }
                            },
                          ),
                          const SizedBox(height: 6),
                          _mapCtrlBtn(
                            icon: _satelliteTiles ? Icons.layers : Icons.satellite_alt,
                            active: false,
                            accent: accent,
                            tooltip: 'Layer',
                            onTap: () => setState(() => _satelliteTiles = !_satelliteTiles),
                          ),
                          const SizedBox(height: 6),
                          _mapCtrlBtn(
                            icon: Icons.add,
                            active: false,
                            accent: accent,
                            tooltip: '+',
                            onTap: () {
                              _mapZoom = (_mapZoom + 1).clamp(5.0, 19.0);
                              try {
                                _mapController.move(_mapController.camera.center, _mapZoom);
                              } catch (_) {}
                            },
                          ),
                          const SizedBox(height: 6),
                          _mapCtrlBtn(
                            icon: Icons.remove,
                            active: false,
                            accent: accent,
                            tooltip: '-',
                            onTap: () {
                              _mapZoom = (_mapZoom - 1).clamp(5.0, 19.0);
                              try {
                                _mapController.move(_mapController.camera.center, _mapZoom);
                              } catch (_) {}
                            },
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 10),
            _buildHudLockBanner(locked, diff, accent, isDark),
          ],
        );
      },
    );
  }

  Widget _mapCtrlBtn({
    required IconData icon,
    required bool active,
    required Color accent,
    required String tooltip,
    required VoidCallback onTap,
  }) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: active ? accent : const Color(0xCC0F172A),
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: Icon(icon, color: active ? Colors.black : Colors.white, size: 19),
          ),
        ),
      ),
    );
  }
}

class _TelemetryStat extends StatelessWidget {
  const _TelemetryStat({
    required this.label,
    required this.value,
    required this.sub,
    required this.color,
  });

  final String label;
  final String value;
  final String sub;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w700, color: color.withOpacity(0.9)),
          ),
          const SizedBox(height: 4),
          Text(value, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
          Text(
            sub,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 10.5, color: Theme.of(context).colorScheme.onSurface.withOpacity(0.55)),
          ),
        ],
      ),
    );
  }
}

/// Özgün DARG Studio Havacılık/Radar HUD Pusula Kadranı!
class _DargRadarCompassPainter extends CustomPainter {
  _DargRadarCompassPainter({
    required this.headingDeg,
    required this.targetAzimuthDeg,
    required this.locked,
    required this.isTr,
    required this.cardinalText,
    required this.accent,
  });

  final double headingDeg;
  final double targetAzimuthDeg;
  final bool locked;
  final bool isTr;
  final String cardinalText;
  final Color accent;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2 - 14;
    final hudColor = locked ? const Color(0xFF00E676) : accent;

    // Radar arka planı + iç içe menzil halkaları
    canvas.drawCircle(center, radius, Paint()..color = const Color(0xFF060E1D));
    for (final factor in [0.35, 0.62, 0.85, 1.0]) {
      canvas.drawCircle(
        center,
        radius * factor,
        Paint()
          ..color = hudColor.withOpacity(factor == 1.0 ? 0.85 : 0.16)
          ..style = PaintingStyle.stroke
          ..strokeWidth = factor == 1.0 ? (locked ? 3.2 : 2.0) : 1.0,
      );
    }

    // Sabit radar artı eksenleri
    canvas.drawLine(Offset(center.dx - radius, center.dy), Offset(center.dx + radius, center.dy), Paint()..color = Colors.white10..strokeWidth = 1);
    canvas.drawLine(Offset(center.dx, center.dy - radius), Offset(center.dx, center.dy + radius), Paint()..color = Colors.white10..strokeWidth = 1);

    // Dönen radar katmanı
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(-headingDeg * math.pi / 180.0);

    // Hedef uyduya uzanan radar ışın demeti (merkezden kenara)
    final targetRad = (targetAzimuthDeg - 90) * math.pi / 180.0;
    final beamEnd = Offset(math.cos(targetRad) * (radius - 10), math.sin(targetRad) * (radius - 10));
    canvas.drawLine(
      Offset.zero,
      beamEnd,
      Paint()
        ..color = hudColor.withOpacity(0.75)
        ..strokeWidth = 3.5
        ..strokeCap = StrokeCap.round,
    );

    // Derece çentikleri
    for (int deg = 0; deg < 360; deg += 10) {
      final rad = (deg - 90) * math.pi / 180.0;
      final isMajor = deg % 30 == 0;
      final inner = radius - (isMajor ? 12 : 6);
      canvas.drawLine(
        Offset(math.cos(rad) * inner, math.sin(rad) * inner),
        Offset(math.cos(rad) * radius, math.sin(rad) * radius),
        Paint()
          ..color = isMajor ? Colors.white54 : Colors.white24
          ..strokeWidth = isMajor ? 1.8 : 1.0,
      );
    }

    // Ana yön harfleri
    final cardinals = isTr
        ? [('K', 0.0, Colors.redAccent), ('D', 90.0, Colors.white70), ('G', 180.0, Colors.white70), ('B', 270.0, Colors.white70)]
        : [('N', 0.0, Colors.redAccent), ('E', 90.0, Colors.white70), ('S', 180.0, Colors.white70), ('W', 270.0, Colors.white70)];
    for (final (label, deg, col) in cardinals) {
      final rad = (deg - 90) * math.pi / 180.0;
      final cr = radius - 26;
      _drawText(canvas, label, Offset(math.cos(rad) * cr, math.sin(rad) * cr), col, 14, FontWeight.w900);
    }

    // Hedef uydu radar noktası
    canvas.drawCircle(beamEnd, 10, Paint()..color = hudColor);
    canvas.drawCircle(
      beamEnd,
      15,
      Paint()
        ..color = hudColor.withOpacity(0.4)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );

    canvas.restore();

    // Üst sabit radar nişangah oku
    final tri = Path()
      ..moveTo(center.dx, center.dy - radius - 4)
      ..lineTo(center.dx - 7, center.dy - radius - 16)
      ..lineTo(center.dx + 7, center.dy - radius - 16)
      ..close();
    canvas.drawPath(tri, Paint()..color = hudColor);

    // Merkez HUD dijital kapsül
    canvas.drawCircle(center, radius * 0.34, Paint()..color = const Color(0xFF0A1428));
    canvas.drawCircle(
      center,
      radius * 0.34,
      Paint()
        ..color = hudColor.withOpacity(0.75)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
    _drawText(canvas, '${headingDeg.round()}°', Offset(center.dx, center.dy - 7), Colors.white, 28, FontWeight.w900);
    _drawText(canvas, cardinalText, Offset(center.dx, center.dy + 17), hudColor, 14, FontWeight.w800);
  }

  void _drawText(Canvas canvas, String text, Offset pos, Color color, double size, FontWeight weight) {
    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(color: color, fontSize: size, fontWeight: weight),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, pos - Offset(tp.width / 2, tp.height / 2));
  }

  @override
  bool shouldRepaint(covariant _DargRadarCompassPainter oldDelegate) =>
      oldDelegate.headingDeg != headingDeg ||
      oldDelegate.targetAzimuthDeg != targetAzimuthDeg ||
      oldDelegate.locked != locked;
}

class _ClockLnbPainter extends CustomPainter {
  _ClockLnbPainter({required this.skewDeg});
  final double skewDeg;

  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(size.width / 2, size.height / 2);
    final r = size.width / 2 - 8;

    canvas.drawCircle(c, r, Paint()..color = const Color(0xFF070F1F));
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..color = Colors.white24
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );

    for (int h = 1; h <= 12; h++) {
      final rad = (h * 30 - 90) * math.pi / 180.0;
      canvas.drawLine(
        Offset(c.dx + math.cos(rad) * (r - 6), c.dy + math.sin(rad) * (r - 6)),
        Offset(c.dx + math.cos(rad) * r, c.dy + math.sin(rad) * r),
        Paint()..color = h == 6 ? Colors.greenAccent : Colors.white30..strokeWidth = h == 6 ? 2.5 : 1.2,
      );
    }

    canvas.save();
    canvas.translate(c.dx, c.dy);
    canvas.rotate(skewDeg * math.pi / 180.0);
    canvas.drawCircle(Offset.zero, 12, Paint()..color = Colors.greenAccent.withOpacity(0.22));
    canvas.drawCircle(
      Offset.zero,
      12,
      Paint()
        ..color = Colors.greenAccent
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2,
    );
    canvas.drawLine(
      const Offset(0, 12),
      Offset(0, r - 10),
      Paint()
        ..color = Colors.greenAccent
        ..strokeWidth = 4.5
        ..strokeCap = StrokeCap.round,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _ClockLnbPainter oldDelegate) => oldDelegate.skewDeg != skewDeg;
}
