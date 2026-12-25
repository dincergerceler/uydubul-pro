import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../data/channel_database.dart';
import '../models/satellite.dart';

List<ChannelFrequency> _parseChannelJsonList(String rawJson) {
  final decoded = jsonDecode(rawJson) as List<dynamic>;
  return decoded
      .map((e) => ChannelFrequency.fromJson(e as Map<String, dynamic>))
      .toList(growable: false);
}

class SyncResult {
  const SyncResult({
    required this.channels,
    required this.fromInternet,
    required this.updatedAtText,
  });

  final List<ChannelFrequency> channels;
  final bool fromInternet;
  final String updatedAtText;
}

/// 8.800+ kanallı tüm uydu veritabanı yöneticisi:
/// - Açılışta telefonda önbellekteki en son güncel listeyi (yoksa gömülü çevrimdışı paketi) anında yükler.
/// - Sağ üstteki Yenile (↻) butonuna basıldığında internetten anlık en güncel listeyi indirip telefona kaydeder!
class FrequencySyncService {
  static const String remoteJsonUrl =
      'https://raw.githubusercontent.com/dincergerceler/uydubul-pro/main/assets/data/channels_all.json';

  static const _cachedJsonKey = 'uydubul_cached_channels_json_v1';
  static const _cachedTimeKey = 'uydubul_cached_channels_time_v1';

  static Future<SyncResult> loadChannels({bool forceRemote = false}) async {
    SharedPreferences? prefs;
    try {
      prefs = await SharedPreferences.getInstance();
      // Eski "deneme" özel kanal kaydını temizle
      if (prefs.containsKey('uydubul_custom_channels')) {
        await prefs.remove('uydubul_custom_channels');
      }
    } catch (_) {}

    // 1. Kullanıcı Yenile'ye bastıysa internetten anlık çek ve önbelleğe kaydet
    if (forceRemote) {
      try {
        final uri = Uri.parse('$remoteJsonUrl?t=${DateTime.now().millisecondsSinceEpoch}');
        final response = await http.get(uri).timeout(const Duration(seconds: 15));
        if (response.statusCode == 200 && response.body.length > 1000) {
          final list = await compute(_parseChannelJsonList, response.body);
          if (list.isNotEmpty) {
            final now = DateTime.now();
            final stamp =
                '${now.day.toString().padLeft(2, '0')}.${now.month.toString().padLeft(2, '0')}.${now.year} '
                '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';
            try {
              await prefs?.setString(_cachedJsonKey, response.body);
              await prefs?.setString(_cachedTimeKey, stamp);
            } catch (_) {}
            return SyncResult(channels: list, fromInternet: true, updatedAtText: stamp);
          }
        }
      } catch (_) {}
    }

    // 2. Daha önce internetten güncellenmiş önbellek varsa onu yükle
    try {
      final cachedRaw = prefs?.getString(_cachedJsonKey);
      if (cachedRaw != null && cachedRaw.length > 1000) {
        final list = await compute(_parseChannelJsonList, cachedRaw);
        if (list.isNotEmpty) {
          return SyncResult(
            channels: list,
            fromInternet: false,
            updatedAtText: prefs?.getString(_cachedTimeKey) ?? 'Güncel',
          );
        }
      }
    } catch (_) {}

    // 3. Çevrimdışı gömülü 8.824 kanallı paketi yükle
    try {
      final raw = await rootBundle.loadString('assets/data/channels_all.json');
      final list = await compute(_parseChannelJsonList, raw);
      if (list.isNotEmpty) {
        return SyncResult(channels: list, fromInternet: false, updatedAtText: 'Çevrimdışı Paket');
      }
    } catch (_) {}

    return const SyncResult(
      channels: ChannelDatabase.defaultChannels,
      fromInternet: false,
      updatedAtText: 'Yerleşik Liste',
    );
  }
}
