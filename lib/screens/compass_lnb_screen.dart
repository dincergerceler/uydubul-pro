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

/// Modern, App-Store Seviyesinde Pusula + Uydu Haritası + LNB Ayar Ekranı:
/// - Üstte şık [ Pusula | Harita ] geçişi
/// - Pusula modunda dev parlak derece ekranı + hizalanınca yeşil neon halka + sesli/titreşimli kilit
/// - Harita modunda kendi çatınız üzerinde canlı uydu görüntüsü + hedef uyduya giden turuncu ışın çizgisi
/// - Alt kısımda 3 şık metrik kartı (Azimut, Yükseklik, LNB Açısı) + Saat Kadranlı LNB rehberi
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

  bool _showMap = false; // false = Pusula, true = Uydu Haritası
  bool _satelliteTiles = true; // true = Uydu görüntüsü, false = Standart sokak haritası
  double _mapZoom = 17.5;
  bool _wasDirectionLocked = false;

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
    if (_showMap && (oldWidget.userLat != widget.userLat || oldWidget.userLon != widget.userLon)) {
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

  /// Verilen GPS noktasından belirli bir azimut açısında distanceMeters metre ilerideki hedef noktayı hesaplar.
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
        final cardBg = isDark ? const Color(0xFF131B2E) : Colors.white;
        final panelBg = isDark ? const Color(0xFF0C1430) : const Color(0xFFEEF4FB);

        return Scaffold(
          appBar: AppBar(
            title: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(appSettings.t('compass_title'), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
                Row(
                  children: [
                    Icon(Icons.near_me, size: 12, color: accent),
                    const SizedBox(width: 4),
                    Text(
                      widget.locationLabel,
                      style: TextStyle(fontSize: 11.5, color: theme.colorScheme.onSurface.withOpacity(0.65)),
                    ),
                  ],
                ),
              ],
            ),
            actions: [
              PopupMenuButton<CityPreset>(
                tooltip: appSettings.t('city_select'),
                icon: const Icon(Icons.location_city_outlined),
                onSelected: widget.onSelectCity,
                itemBuilder: (_) => ChannelDatabase.cities
                    .map((c) => PopupMenuItem(value: c, child: Text(c.name)))
                    .toList(),
              ),
              IconButton(
                tooltip: 'GPS',
                icon: Icon(Icons.my_location, color: accent),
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
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 24),
            children: [
              // 1. ŞIK UYDU KARTI (Değiştir Butonlu)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                decoration: BoxDecoration(
                  color: cardBg,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: accent.withOpacity(0.22)),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 46,
                      height: 46,
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [accent, accent.withOpacity(0.55)],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(Icons.sensors, color: Colors.white, size: 24),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            appSettings.t('sat_select').toUpperCase(),
                            style: TextStyle(
                              fontSize: 10,
                              letterSpacing: 1.0,
                              fontWeight: FontWeight.w700,
                              color: theme.colorScheme.onSurface.withOpacity(0.55),
                            ),
                          ),
                          Text(
                            widget.selectedSatellite.shortName,
                            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                          ),
                          Text(
                            widget.selectedSatellite.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 11.5, color: theme.colorScheme.onSurface.withOpacity(0.6)),
                          ),
                        ],
                      ),
                    ),
                    FilledButton.tonal(
                      style: FilledButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                      ),
                      onPressed: _openSatellitePicker,
                      child: Text(appSettings.t('change_sat'), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12.5)),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 14),

              // 2. ANA PUSULA / HARİTA PANELİ
              Container(
                padding: const EdgeInsets.fromLTRB(14, 14, 14, 16),
                decoration: BoxDecoration(
                  color: panelBg,
                  borderRadius: BorderRadius.circular(26),
                  border: Border.all(color: accent.withOpacity(0.24)),
                ),
                child: Column(
                  children: [
                    // [ Pusula | Harita ] Şık Hap Seçici
                    Container(
                      padding: const EdgeInsets.all(4),
                      decoration: BoxDecoration(
                        color: isDark ? Colors.white.withOpacity(0.08) : Colors.black.withOpacity(0.06),
                        borderRadius: BorderRadius.circular(28),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _modePill(
                            selected: !_showMap,
                            icon: Icons.explore,
                            label: appSettings.t('compass_mode'),
                            onTap: () => setState(() => _showMap = false),
                          ),
                          _modePill(
                            selected: _showMap,
                            icon: Icons.map_outlined,
                            label: appSettings.t('map_mode'),
                            onTap: () => setState(() => _showMap = true),
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 16),

                    // PUSULA GÖRÜNÜMÜ veya CANLI UYDU HARİTASI
                    if (!_showMap)
                      ValueListenableBuilder<double>(
                        valueListenable: _headingNotifier,
                        builder: (_, heading, __) {
                          final diff = SatelliteMath.shortestAngleDelta(heading, angles.azimuthDeg);
                          final locked = diff.abs() <= 3.5;
                          return Column(
                            children: [
                              SizedBox(
                                width: 268,
                                height: 268,
                                child: CustomPaint(
                                  painter: _ProCompassDialPainter(
                                    headingDeg: heading,
                                    targetAzimuthDeg: angles.azimuthDeg,
                                    locked: locked,
                                    isTr: appSettings.effectiveLanguageCode == 'tr',
                                    cardinalText: _cardinalLabel(heading),
                                    accent: accent,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 16),
                              _buildAlignmentStatusCard(locked, diff, isDark),
                            ],
                          );
                        },
                      )
                    else
                      _buildSatelliteMapView(angles, isDark),
                  ],
                ),
              ),

              const SizedBox(height: 14),

              // 3. ÜÇLÜ METRİK KARTLARI (Azimut • Yükseklik • LNB Açısı)
              Row(
                children: [
                  _ProMetricCard(
                    icon: Icons.navigation_outlined,
                    title: appSettings.t('ar_azimuth'),
                    value: '${angles.azimuthDeg.toStringAsFixed(0)}°',
                    sub: '${_cardinalLabel(angles.azimuthDeg)} • ${appSettings.t('compass_mode')}',
                    color: accent,
                    bg: cardBg,
                  ),
                  const SizedBox(width: 8),
                  _ProMetricCard(
                    icon: Icons.vertical_align_top,
                    title: appSettings.t('ar_elevation'),
                    value: '${angles.elevationDeg.toStringAsFixed(1)}°',
                    sub: appSettings.t('compass_elev'),
                    color: Colors.amberAccent,
                    bg: cardBg,
                  ),
                  const SizedBox(width: 8),
                  _ProMetricCard(
                    icon: Icons.rotate_right,
                    title: appSettings.t('ar_skew'),
                    value: '${angles.lnbSkewDeg >= 0 ? '+' : ''}${angles.lnbSkewDeg.toStringAsFixed(1)}°',
                    sub: _clockPositionText(angles.lnbSkewDeg),
                    color: Colors.greenAccent,
                    bg: cardBg,
                  ),
                ],
              ),

              const SizedBox(height: 14),

              // 4. SAAT KADRANLI LNB DURUŞU
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: cardBg,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: Colors.greenAccent.withOpacity(0.28)),
                ),
                child: Column(
                  children: [
                    Text(
                      appSettings.t('compass_skew').toUpperCase(),
                      style: const TextStyle(color: Colors.greenAccent, fontWeight: FontWeight.bold, fontSize: 12.5),
                    ),
                    const SizedBox(height: 12),
                    SizedBox(
                      width: 155,
                      height: 155,
                      child: CustomPaint(
                        painter: _ClockLnbPainter(skewDeg: angles.lnbSkewDeg),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      _simpleLnbGuide(angles.lnbSkewDeg),
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 13, height: 1.35, fontWeight: FontWeight.w500),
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

  Widget _modePill({
    required bool selected,
    required IconData icon,
    required String label,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
        decoration: BoxDecoration(
          color: selected ? Colors.white : Colors.transparent,
          borderRadius: BorderRadius.circular(24),
        ),
        child: Row(
          children: [
            Icon(
              icon,
              size: 16,
              color: selected ? const Color(0xFF0F172A) : Colors.white70,
            ),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                color: selected ? const Color(0xFF0F172A) : Colors.white70,
                fontWeight: FontWeight.bold,
                fontSize: 13,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAlignmentStatusCard(bool locked, double diff, bool isDark) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: locked
            ? const Color(0xFF0F3D34)
            : (isDark ? Colors.white.withOpacity(0.06) : Colors.amber.shade50),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: locked ? Colors.greenAccent.withOpacity(0.65) : Colors.amberAccent.withOpacity(0.45),
        ),
      ),
      child: Row(
        children: [
          Icon(
            locked ? Icons.check_circle : Icons.explore,
            color: locked ? Colors.greenAccent : Colors.amberAccent,
            size: 28,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  locked
                      ? appSettings.t('aligned_title')
                      : (diff > 0
                          ? '${appSettings.t('ar_turn_right')} ${diff.abs().toStringAsFixed(0)}° →'
                          : '← ${appSettings.t('ar_turn_left')} ${diff.abs().toStringAsFixed(0)}°'),
                  style: TextStyle(
                    color: locked ? Colors.white : Colors.amberAccent,
                    fontWeight: FontWeight.w800,
                    fontSize: 15,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  appSettings.t('aligned_sub'),
                  style: TextStyle(
                    color: locked ? Colors.white70 : Theme.of(context).colorScheme.onSurface.withOpacity(0.65),
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// CANLI UYDU HARİTASI GÖRÜNÜMÜ (Çatı Üstü Turuncu Sinyal Işını + Zoom + Uydu/Sokak Katmanı)
  Widget _buildSatelliteMapView(SatelliteLookAngles angles, bool isDark) {
    final userPos = LatLng(widget.userLat, widget.userLon);
    final beamEnd = _destinationPoint(widget.userLat, widget.userLon, angles.azimuthDeg, 450);

    return ValueListenableBuilder<double>(
      valueListenable: _headingNotifier,
      builder: (_, heading, __) {
        final diff = SatelliteMath.shortestAngleDelta(heading, angles.azimuthDeg);
        final locked = diff.abs() <= 3.5;

        return Column(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(20),
              child: Container(
                height: 300,
                decoration: BoxDecoration(
                  border: Border.all(
                    color: locked ? Colors.greenAccent : Colors.orangeAccent,
                    width: 2.5,
                  ),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Stack(
                  children: [
                    FlutterMap(
                      mapController: _mapController,
                      options: MapOptions(
                        initialCenter: userPos,
                        initialZoom: _mapZoom,
                        minZoom: 5,
                        maxZoom: 19,
                      ),
                      children: [
                        TileLayer(
                          urlTemplate: _satelliteTiles
                              ? 'https://server.arcgisonline.com/ArcGIS/rest/services/World_Imagery/MapServer/tile/{z}/{y}/{x}'
                              : 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                          userAgentPackageName: 'com.dargstudio.satalignpro',
                        ),
                        // Çatıdan uydu yönüne uzanan parlak turuncu sinyal çizgisi
                        PolylineLayer(
                          polylines: [
                            Polyline(
                              points: [userPos, beamEnd],
                              color: locked ? Colors.greenAccent : const Color(0xFFFF8C00),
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
                                  color: Colors.blueAccent,
                                  shape: BoxShape.circle,
                                  border: Border.all(color: Colors.white, width: 3.5),
                                  boxShadow: [
                                    BoxShadow(
                                      color: Colors.blueAccent.withOpacity(0.6),
                                      blurRadius: 10,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                    // Sağ üst harita kontrolleri (Katman değiştir, +, -)
                    Positioned(
                      right: 10,
                      top: 10,
                      child: Column(
                        children: [
                          _mapCtrlBtn(
                            icon: _satelliteTiles ? Icons.layers : Icons.satellite_alt,
                            onTap: () => setState(() => _satelliteTiles = !_satelliteTiles),
                          ),
                          const SizedBox(height: 6),
                          _mapCtrlBtn(
                            icon: Icons.add,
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
            Text(
              appSettings.t('map_beam_tip'),
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 11.5, color: Theme.of(context).colorScheme.onSurface.withOpacity(0.72)),
            ),
            const SizedBox(height: 10),
            _buildAlignmentStatusCard(locked, diff, isDark),
          ],
        );
      },
    );
  }

  Widget _mapCtrlBtn({required IconData icon, required VoidCallback onTap}) {
    return Material(
      color: const Color(0xCC1E293B),
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: Icon(icon, color: Colors.white, size: 20),
        ),
      ),
    );
  }
}

class _ProMetricCard extends StatelessWidget {
  const _ProMetricCard({
    required this.icon,
    required this.title,
    required this.value,
    required this.sub,
    required this.color,
    required this.bg,
  });

  final IconData icon;
  final String title;
  final String value;
  final String sub;
  final Color color;
  final Color bg;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: color.withOpacity(0.22)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, size: 14, color: color),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: color, fontSize: 11.5, fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              value,
              style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w900),
            ),
            const SizedBox(height: 2),
            Text(
              sub,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 10.5,
                color: Theme.of(context).colorScheme.onSurface.withOpacity(0.58),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Ekran görüntüsündeki gibi neon yeşil kilit halkalı, dev merkez dereceli Pro Pusula Kadranı!
class _ProCompassDialPainter extends CustomPainter {
  _ProCompassDialPainter({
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
    final radius = size.width / 2 - 12;
    final ringColor = locked ? const Color(0xFF10E875) : accent;

    // Dış neon parıltı halkası
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..color = ringColor.withOpacity(locked ? 0.25 : 0.12)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 12),
    );
    canvas.drawCircle(center, radius, Paint()..color = const Color(0xFF0A1228));
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..color = ringColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = locked ? 3.5 : 2.2,
    );

    // Dönen kadran (derece çizgileri + K/D/G/B + hedef uydu rozeti)
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(-headingDeg * math.pi / 180.0);

    for (int deg = 0; deg < 360; deg += 5) {
      final rad = (deg - 90) * math.pi / 180.0;
      final isMajor = deg % 30 == 0;
      final inner = radius - (isMajor ? 14 : 7);
      canvas.drawLine(
        Offset(math.cos(rad) * inner, math.sin(rad) * inner),
        Offset(math.cos(rad) * (radius - 2), math.sin(rad) * (radius - 2)),
        Paint()
          ..color = isMajor ? Colors.white60 : Colors.white24
          ..strokeWidth = isMajor ? 1.8 : 1.0,
      );

      if (isMajor && deg % 90 != 0) {
        final tr = radius - 30;
        _drawText(
          canvas,
          '$deg',
          Offset(math.cos(rad) * tr, math.sin(rad) * tr),
          Colors.white54,
          11,
          FontWeight.w600,
        );
      }
    }

    // K / D / G / B (veya N / E / S / W)
    final cardinals = isTr
        ? [('K', 0.0, Colors.redAccent), ('D', 90.0, Colors.white), ('G', 180.0, Colors.white), ('B', 270.0, Colors.white)]
        : [('N', 0.0, Colors.redAccent), ('E', 90.0, Colors.white), ('S', 180.0, Colors.white), ('W', 270.0, Colors.white)];
    for (final (label, deg, col) in cardinals) {
      final rad = (deg - 90) * math.pi / 180.0;
      final cr = radius - 34;
      _drawText(
        canvas,
        label,
        Offset(math.cos(rad) * cr, math.sin(rad) * cr),
        col,
        15,
        FontWeight.w900,
      );
    }

    // Hedef uydu yeşil rozeti
    final targetRad = (targetAzimuthDeg - 90) * math.pi / 180.0;
    final badgePos = Offset(math.cos(targetRad) * (radius - 16), math.sin(targetRad) * (radius - 16));
    canvas.drawCircle(badgePos, 15, Paint()..color = const Color(0xFF10E875));
    canvas.drawCircle(
      badgePos,
      15,
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
    _drawText(canvas, '📡', badgePos, Colors.white, 13, FontWeight.bold);

    canvas.restore();

    // Üst sabit yeşil üçgen ibre
    final tri = Path()
      ..moveTo(center.dx, center.dy - radius - 8)
      ..lineTo(center.dx - 7, center.dy - radius - 20)
      ..lineTo(center.dx + 7, center.dy - radius - 20)
      ..close();
    canvas.drawPath(tri, Paint()..color = ringColor);

    // İç çember + Dev Derece + Yön Harfi
    canvas.drawCircle(
      center,
      radius * 0.48,
      Paint()
        ..color = ringColor.withOpacity(0.55)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6,
    );

    _drawText(
      canvas,
      '${headingDeg.round()}°',
      Offset(center.dx, center.dy - 10),
      Colors.white,
      40,
      FontWeight.w900,
    );
    _drawText(
      canvas,
      cardinalText,
      Offset(center.dx, center.dy + 26),
      ringColor,
      18,
      FontWeight.w800,
    );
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
  bool shouldRepaint(covariant _ProCompassDialPainter oldDelegate) =>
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
    final r = size.width / 2 - 12;

    canvas.drawCircle(c, r, Paint()..color = const Color(0xFF0A101E));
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
      final pOuter = Offset(c.dx + math.cos(rad) * r, c.dy + math.sin(rad) * r);
      final pInner = Offset(c.dx + math.cos(rad) * (r - 8), c.dy + math.sin(rad) * (r - 8));
      canvas.drawLine(pInner, pOuter, Paint()..color = h == 6 ? Colors.greenAccent : Colors.white30..strokeWidth = h == 6 ? 2.5 : 1.5);
    }

    // LNB dönüş kolu
    canvas.save();
    canvas.translate(c.dx, c.dy);
    canvas.rotate(skewDeg * math.pi / 180.0);
    canvas.drawCircle(Offset.zero, 16, Paint()..color = Colors.greenAccent.withOpacity(0.22));
    canvas.drawCircle(
      Offset.zero,
      16,
      Paint()
        ..color = Colors.greenAccent
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4,
    );
    canvas.drawLine(
      const Offset(0, 16),
      Offset(0, r - 14),
      Paint()
        ..color = Colors.greenAccent
        ..strokeWidth = 5
        ..strokeCap = StrokeCap.round,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _ClockLnbPainter oldDelegate) => oldDelegate.skewDeg != skewDeg;
}
