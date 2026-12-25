import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import '../data/channel_database.dart';
import '../models/satellite.dart';

List<ChannelFrequency> _parseChannelJsonList(String rawJson) {
  final decoded = jsonDecode(rawJson) as List<dynamic>;
  return decoded
      .map((e) => ChannelFrequency.fromJson(e as Map<String, dynamic>))
      .toList(growable: false);
}

/// 8.800+ kanallı tüm uydu veritabanını önce uygulama içindeki çevrimdışı asset'ten anında yükler;
/// internet varsa GitHub'daki güncel JSON'dan tek tuşla yenileyebilir.
class FrequencySyncService {
  static const String remoteJsonUrl =
      'https://raw.githubusercontent.com/dincergerceler/uydubul-pro/main/assets/data/channels_all.json';

  /// Çevrimdışı (offline) 8.800+ kanallı yerel paketi yükler.
  static Future<List<ChannelFrequency>> loadBundledChannels() async {
    try {
      final raw = await rootBundle.loadString('assets/data/channels_all.json');
      final list = await compute(_parseChannelJsonList, raw);
      if (list.isNotEmpty) return list;
    } catch (_) {}
    return ChannelDatabase.defaultChannels;
  }

  /// İnternetten güncel kanalları çeker, hata olursa çevrimdışı paketi döndürür.
  static Future<List<ChannelFrequency>> loadChannels({bool forceRemote = false}) async {
    if (forceRemote) {
      try {
        final response = await http
            .get(Uri.parse(remoteJsonUrl))
            .timeout(const Duration(seconds: 12));
        if (response.statusCode == 200 && response.body.length > 1000) {
          final list = await compute(_parseChannelJsonList, response.body);
          if (list.isNotEmpty) return list;
        }
      } catch (_) {}
    }
    return loadBundledChannels();
  }
}
