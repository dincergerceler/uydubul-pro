import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'data/channel_database.dart';
import 'models/satellite.dart';
import 'screens/ar_sky_finder_screen.dart';
import 'screens/channel_search_screen.dart';
import 'screens/compass_lnb_screen.dart';
import 'screens/jobs_ledger_screen.dart';
import 'screens/precision_dish_screen.dart';
import 'screens/splash_intro_screen.dart';
import 'services/app_settings.dart';
import 'services/frequency_sync_service.dart';
import 'services/satfinder_audio_service.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await appSettings.load();
  SatfinderAudioService.instance.init();
  runApp(const UyduBulProApp());
}

class UyduBulProApp extends StatelessWidget {
  const UyduBulProApp({super.key, this.showIntro = true});

  final bool showIntro;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: appSettings,
      builder: (context, _) {
        return MaterialApp(
          title: appSettings.t('app_name'),
          debugShowCheckedModeBanner: false,
          theme: appSettings.buildLightTheme(),
          darkTheme: appSettings.buildDarkTheme(),
          themeMode: appSettings.themeMode,
          builder: (context, child) {
            return Directionality(
              textDirection:
                  appSettings.isRtl ? TextDirection.rtl : TextDirection.ltr,
              child: child ?? const SizedBox.shrink(),
            );
          },
          home: showIntro
              ? const SplashIntroScreen(nextScreen: MainHomeShell())
              : const MainHomeShell(),
        );
      },
    );
  }
}

class MainHomeShell extends StatefulWidget {
  const MainHomeShell({super.key});

  @override
  State<MainHomeShell> createState() => _MainHomeShellState();
}

class _MainHomeShellState extends State<MainHomeShell> {
  int _tabIndex = 0;

  double _userLat = 41.0082;
  double _userLon = 28.9784;
  String _locationLabel = 'İstanbul (GPS)';

  SatelliteInfo _selectedSatellite = ChannelDatabase.satellites.first;
  List<ChannelFrequency> _channels = ChannelDatabase.defaultChannels;
  String _lastUpdatedText = 'Offline';

  @override
  void initState() {
    super.initState();
    _loadChannels();
    _tryFetchGpsLocation();
  }

  Future<SyncResult> _loadChannels({bool forceRemote = false}) async {
    final res =
        await FrequencySyncService.loadChannels(forceRemote: forceRemote);
    if (mounted) {
      setState(() {
        _channels = res.channels;
        _lastUpdatedText = res.updatedAtText;
      });
    }
    return res;
  }

  Future<void> _tryFetchGpsLocation() async {
    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) return;

      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        return;
      }

      final pos = await Geolocator.getCurrentPosition(
        locationSettings:
            const LocationSettings(accuracy: LocationAccuracy.medium),
      );
      if (mounted) {
        setState(() {
          _userLat = pos.latitude;
          _userLon = pos.longitude;
          _locationLabel = 'GPS';
        });
      }
    } catch (_) {}
  }

  void _onSelectCity(CityPreset city) {
    setState(() {
      _userLat = city.latitude;
      _userLon = city.longitude;
      _locationLabel = city.name;
    });
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: appSettings,
      builder: (context, _) {
        final accent = Theme.of(context).colorScheme.primary;
        final screens = [
          ArSkyFinderScreen(
            userLat: _userLat,
            userLon: _userLon,
            locationLabel: _locationLabel,
            selectedSatellite: _selectedSatellite,
            onSelectSatellite: (s) => setState(() => _selectedSatellite = s),
            isActive: _tabIndex == 0,
          ),
          CompassLnbScreen(
            userLat: _userLat,
            userLon: _userLon,
            locationLabel: _locationLabel,
            selectedSatellite: _selectedSatellite,
            onSelectSatellite: (s) => setState(() => _selectedSatellite = s),
            onSelectCity: _onSelectCity,
            onRequestGps: _tryFetchGpsLocation,
            isActive: _tabIndex == 1,
          ),
          ChannelSearchScreen(
            channels: _channels,
            lastUpdatedText: _lastUpdatedText,
            onRefresh: () => _loadChannels(forceRemote: true),
          ),
          PrecisionDishScreen(
            userLat: _userLat,
            userLon: _userLon,
            selectedSatellite: _selectedSatellite,
            onSelectSatellite: (s) => setState(() => _selectedSatellite = s),
            isActive: _tabIndex == 3,
          ),
          const JobsLedgerScreen(),
        ];

        return Scaffold(
          body: IndexedStack(
            index: _tabIndex,
            children: screens,
          ),
          bottomNavigationBar: NavigationBar(
            selectedIndex: _tabIndex,
            onDestinationSelected: (idx) => setState(() => _tabIndex = idx),
            destinations: [
              NavigationDestination(
                icon: const Icon(Icons.camera_outlined),
                selectedIcon: Icon(Icons.camera, color: accent),
                label: appSettings.t('tab_ar'),
              ),
              NavigationDestination(
                icon: const Icon(Icons.explore_outlined),
                selectedIcon: Icon(Icons.explore, color: accent),
                label: appSettings.t('tab_compass'),
              ),
              NavigationDestination(
                icon: const Icon(Icons.tv_outlined),
                selectedIcon: Icon(Icons.tv, color: accent),
                label: appSettings.t('tab_freq'),
              ),
              NavigationDestination(
                icon: const Icon(Icons.straighten_outlined),
                selectedIcon: Icon(Icons.straighten, color: accent),
                label: appSettings.t('tab_align'),
              ),
              NavigationDestination(
                icon: const Icon(Icons.book_outlined),
                selectedIcon: Icon(Icons.book, color: accent),
                label: appSettings.t('tab_ledger'),
              ),
            ],
          ),
        );
      },
    );
  }
}
