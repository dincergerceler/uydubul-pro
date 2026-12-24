import 'dart:convert';
import 'package:http/http.dart' as http;
import '../data/channel_database.dart';
import '../models/satellite.dart';

/// İleride kendi Supabase veya GitHub JSON adresini bağladığında
/// App Store güncellemesi gerekmeden tüm kullanıcıların frekanslarını uzaktan günceller.
class FrequencySyncService {
  /// Kendi JSON dosya URL'ni buraya ekleyebilirsin (boşsa yerleşik çevrimdışı liste kullanılır).
  static const String remoteJsonUrl = '';

  static Future<List<ChannelFrequency>> loadChannels() async {
    if (remoteJsonUrl.isEmpty) {
      return ChannelDatabase.defaultChannels;
    }

    try {
      final response = await http
          .get(Uri.parse(remoteJsonUrl))
          .timeout(const Duration(seconds: 8));
      if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body) as List<dynamic>;
        final list = decoded
            .map((e) => ChannelFrequency.fromJson(e as Map<String, dynamic>))
            .toList();
        if (list.isNotEmpty) return list;
      }
    } catch (_) {
      // Çatıda internet yoksa sessizce çevrimdışı veritabanına dön
    }

    return ChannelDatabase.defaultChannels;
  }
}
