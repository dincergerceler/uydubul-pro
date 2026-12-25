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
import 'services/frequency_sync_service.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const UyduBulProApp());
}

class UyduBulProApp extends StatelessWidget {
  const UyduBulProApp({super.key, this.showIntro = true});

  final bool showIntro;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'UyduBul Pro',
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark(useMaterial3: true).copyWith(
        scaffoldBackgroundColor: const Color(0xFF0A101E),
        colorScheme: ColorScheme.fromSeed(
          seedColor: Colors.cyanAccent,
          brightness: Brightness.dark,
        ),
      ),
      home: showIntro
          ? const SplashIntroScreen(nextScreen: MainHomeShell())
          : const MainHomeShell(),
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
  String _locationLabel = 'İstanbul (Hazır Konum)';

  SatelliteInfo _selectedSatellite = ChannelDatabase.satellites.first;
  List<ChannelFrequency> _channels = ChannelDatabase.defaultChannels;
  String _lastUpdatedText = 'Çevrimdışı Paket';

  @override
  void initState() {
    super.initState();
    _loadChannels();
    _tryFetchGpsLocation();
  }

  Future<SyncResult> _loadChannels({bool forceRemote = false}) async {
    final res = await FrequencySyncService.loadChannels(forceRemote: forceRemote);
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
        locationSettings: const LocationSettings(accuracy: LocationAccuracy.medium),
      );
      if (mounted) {
        setState(() {
          _userLat = pos.latitude;
          _userLon = pos.longitude;
          _locationLabel = 'GPS Konumun';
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
    final screens = [
      ArSkyFinderScreen(
        userLat: _userLat,
        userLon: _userLon,
        locationLabel: _locationLabel,
        selectedSatellite: _selectedSatellite,
        onSelectSatellite: (s) => setState(() => _selectedSatellite = s),
      ),
      CompassLnbScreen(
        userLat: _userLat,
        userLon: _userLon,
        locationLabel: _locationLabel,
        selectedSatellite: _selectedSatellite,
        onSelectSatellite: (s) => setState(() => _selectedSatellite = s),
        onSelectCity: _onSelectCity,
        onRequestGps: _tryFetchGpsLocation,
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
      ),
      const JobsLedgerScreen(),
    ];

    return Scaffold(
      body: IndexedStack(
        index: _tabIndex,
        children: screens,
      ),
      bottomNavigationBar: NavigationBar(
        backgroundColor: const Color(0xFF0F172A),
        indicatorColor: Colors.cyanAccent.withOpacity(0.22),
        selectedIndex: _tabIndex,
        onDestinationSelected: (idx) => setState(() => _tabIndex = idx),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.camera_outlined),
            selectedIcon: Icon(Icons.camera, color: Colors.cyanAccent),
            label: 'AR',
          ),
          NavigationDestination(
            icon: Icon(Icons.explore_outlined),
            selectedIcon: Icon(Icons.explore, color: Colors.cyanAccent),
            label: 'Pusula',
          ),
          NavigationDestination(
            icon: Icon(Icons.tv_outlined),
            selectedIcon: Icon(Icons.tv, color: Colors.cyanAccent),
            label: 'Frekans',
          ),
          NavigationDestination(
            icon: Icon(Icons.straighten_outlined),
            selectedIcon: Icon(Icons.straighten, color: Colors.cyanAccent),
            label: 'Hassas',
          ),
          NavigationDestination(
            icon: Icon(Icons.book_outlined),
            selectedIcon: Icon(Icons.book, color: Colors.cyanAccent),
            label: 'Defter',
          ),
        ],
      ),
    );
  }
}
