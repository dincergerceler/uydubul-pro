/// Jeosenkron (GEO) uydu temel veri modeli.
class SatelliteInfo {
  const SatelliteInfo({
    required this.id,
    required this.name,
    required this.shortName,
    required this.longitudeDeg,
    required this.region,
    required this.isFeatured,
  });

  final String id;
  final String name;
  final String shortName;

  /// Doğu boylamı pozitif (+42.0 = 42.0°E), Batı boylamı negatif (-7.0 = 7.0°W).
  final double longitudeDeg;
  final String region;
  final bool isFeatured;

  String get orbitalPositionLabel {
    final absVal = longitudeDeg.abs().toStringAsFixed(1);
    return longitudeDeg >= 0 ? '$absVal°E' : '$absVal°W';
  }
}

/// Bir TV/Radyo kanalının güncel uydu frekans bilgileri.
class ChannelFrequency {
  const ChannelFrequency({
    required this.satelliteId,
    required this.satelliteName,
    required this.channelName,
    required this.frequencyMhz,
    required this.polarization,
    required this.symbolRate,
    required this.fec,
    required this.modulation,
    required this.quality,
    required this.isFreeToAir,
    required this.category,
    this.logoUrl = '',
  });

  final String satelliteId;
  final String satelliteName;
  final String channelName;
  final int frequencyMhz;
  final String polarization; // 'H' (Yatay) veya 'V' (Dikey)
  final int symbolRate;
  final String fec;
  final String modulation; // 'DVB-S2' veya 'DVB-S'
  final String quality; // '4K', 'HD', 'SD'
  final bool isFreeToAir;
  final String category;
  final String logoUrl;

  String get polarizationLabel => polarization == 'H' ? 'Yatay (H)' : 'Dikey (V)';

  /// Müşteriye veya WhatsApp'a tek tuşla kopyalanabilir özet metin.
  String toShareText() {
    return '$channelName ($quality)\n'
        'Uydu: $satelliteName\n'
        'Frekans: $frequencyMhz MHz\n'
        'Polarizasyon: $polarizationLabel\n'
        'Sembol Oranı: $symbolRate\n'
        'FEC: $fec ($modulation)';
  }

  Map<String, dynamic> toJson() => {
        'satelliteId': satelliteId,
        'satelliteName': satelliteName,
        'channelName': channelName,
        'frequencyMhz': frequencyMhz,
        'polarization': polarization,
        'symbolRate': symbolRate,
        'fec': fec,
        'modulation': modulation,
        'quality': quality,
        'isFreeToAir': isFreeToAir,
        'category': category,
        'logoUrl': logoUrl,
      };

  factory ChannelFrequency.fromJson(Map<String, dynamic> json) {
    // Hem kompakt (channels_all.json) hem uzun anahtarları destekler
    return ChannelFrequency(
      satelliteId: (json['s'] ?? json['satelliteId'] ?? 'turksat_42e') as String,
      satelliteName: (json['sn'] ?? json['satelliteName'] ?? 'Türksat 42°E') as String,
      channelName: (json['n'] ?? json['channelName'] ?? '') as String,
      frequencyMhz: ((json['f'] ?? json['frequencyMhz'] ?? 0) as num).toInt(),
      polarization: (json['p'] ?? json['polarization'] ?? 'V') as String,
      symbolRate: ((json['sr'] ?? json['symbolRate'] ?? 30000) as num).toInt(),
      fec: (json['fec'] ?? '3/4') as String,
      modulation: (json['m'] ?? json['modulation'] ?? 'DVB-S2') as String,
      quality: (json['q'] ?? json['quality'] ?? 'HD') as String,
      isFreeToAir: (json['fta'] ?? json['isFreeToAir'] ?? true) as bool,
      category: (json['c'] ?? json['category'] ?? 'Genel') as String,
      logoUrl: (json['l'] ?? json['logoUrl'] ?? '') as String,
    );
  }
}

/// Şehir hazır koordinatı (GPS kapalıyken veya ön hesaplama için).
class CityPreset {
  const CityPreset(this.name, this.latitude, this.longitude);
  final String name;
  final double latitude;
  final double longitude;
}
