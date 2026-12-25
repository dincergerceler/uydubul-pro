import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../data/channel_database.dart';
import '../models/satellite.dart';

/// Uydu Ustası Araç Kutusu:
/// 1) Uyduya göre Çanak Çapı Önerici
/// 2) Koaksiyel Kablo (RG6/RG11) Sinyal Kaybı Hesaplayıcı
/// 3) DiSEqC 4'lü Switch Port Bağlantı Rehberi
/// 4) Türksat TKGS & Şebeke Tarama Hızlı Kopyalama
class InstallerToolsScreen extends StatefulWidget {
  const InstallerToolsScreen({
    super.key,
    required this.selectedSatellite,
  });

  final SatelliteInfo selectedSatellite;

  @override
  State<InstallerToolsScreen> createState() => _InstallerToolsScreenState();
}

class _InstallerToolsScreenState extends State<InstallerToolsScreen> {
  double _cableLengthM = 25.0;
  String _cableType = 'RG6 U6 (Tam Bakır)';

  // 2150 MHz (L-band üst sınır) yaklaşık 100m başına dB kaybı
  static const Map<String, double> _lossPer100m = {
    'RG6 U6 (Tam Bakır)': 28.5,
    'RG6 U4 (CCS / Çelik)': 34.0,
    'RG11 (Kalın Hat)': 19.5,
  };

  Map<String, String> _dishRecommendation(String satId) {
    switch (satId) {
      case 'turksat_42e':
        return {'min': '60 cm', 'ideal': '75–80 cm', 'note': 'Yağmurlu havalarda kesintisiz HD/4K için 80 cm önerilir.'};
      case 'hotbird_13e':
        return {'min': '80 cm', 'ideal': '90 cm', 'note': 'Türkiye geneli temiz sinyal için 90 cm idealdir.'};
      case 'eutelsat_7e':
        return {'min': '60 cm', 'ideal': '75–80 cm', 'note': 'Digiturk yayınları için 75–80 cm yeterlidir.'};
      case 'astra_19e':
        return {'min': '90 cm', 'ideal': '120 cm', 'note': 'Batı illerinde 90 cm, doğuya gidildikçe 120 cm gerekir.'};
      case 'azerspace_46e':
        return {'min': '60 cm', 'ideal': '80 cm', 'note': 'Türksat 42°E yanına aparatla (multifeed) da takılabilir.'};
      default:
        return {'min': '80 cm', 'ideal': '90–100 cm', 'note': 'Bölgesel kapsama göre 90 cm üstü önerilir.'};
    }
  }

  @override
  Widget build(BuildContext context) {
    final dish = _dishRecommendation(widget.selectedSatellite.id);
    final lossDb = (_cableLengthM / 100.0) * (_lossPer100m[_cableType] ?? 28.5);
    final needsAmp = lossDb > 18.0;

    return Scaffold(
      backgroundColor: const Color(0xFF0A101E),
      appBar: AppBar(
        backgroundColor: const Color(0xFF0F172A),
        title: const Text('Usta Araçları'),
      ),
      body: ListView(
        padding: const EdgeInsets.all(14),
        children: [
          // 1. Çanak Çapı Önerici
          _ToolCard(
            icon: Icons.satellite_alt,
            title: 'Çanak Çapı Önerisi (${widget.selectedSatellite.shortName})',
            accent: Colors.cyanAccent,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    _MiniStat('Minimum Çap', dish['min']!, Colors.amberAccent),
                    const SizedBox(width: 12),
                    _MiniStat('Önerilen (Yağmur Marjı)', dish['ideal']!, Colors.greenAccent),
                  ],
                ),
                const SizedBox(height: 8),
                Text(dish['note']!, style: const TextStyle(color: Colors.white70, fontSize: 12.5)),
              ],
            ),
          ),

          const SizedBox(height: 14),

          // 2. Kablo Sinyal Kaybı Hesaplayıcı
          _ToolCard(
            icon: Icons.cable,
            title: 'Kablo Sinyal Kaybı Hesaplayıcı (2150 MHz)',
            accent: Colors.amberAccent,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                DropdownButtonFormField<String>(
                  value: _cableType,
                  dropdownColor: const Color(0xFF1E293B),
                  decoration: InputDecoration(
                    labelText: 'Kablo Tipi',
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  ),
                  items: _lossPer100m.keys
                      .map((k) => DropdownMenuItem(value: k, child: Text(k)))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setState(() => _cableType = v);
                  },
                ),
                const SizedBox(height: 10),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text('Kablo Uzunluğu:', style: TextStyle(color: Colors.white70)),
                    Text(
                      '${_cableLengthM.round()} metre',
                      style: const TextStyle(color: Colors.cyanAccent, fontWeight: FontWeight.bold, fontSize: 15),
                    ),
                  ],
                ),
                Slider(
                  value: _cableLengthM,
                  min: 5,
                  max: 120,
                  divisions: 23,
                  activeColor: Colors.amberAccent,
                  onChanged: (v) => setState(() => _cableLengthM = v),
                ),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: (needsAmp ? Colors.red : Colors.green).withOpacity(0.16),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: needsAmp ? Colors.redAccent : Colors.greenAccent),
                  ),
                  child: Text(
                    'Tahmini Kayıp: -${lossDb.toStringAsFixed(1)} dB\n'
                    '${needsAmp ? '⚠️ Yüksek kayıp! RG11 kablo veya hat yükseltici (In-Line Amp) önerilir.' : '✓ Sinyal kaybı güvenli aralıkta, ek yükseltici gerekmez.'}',
                    style: const TextStyle(color: Colors.white, fontSize: 12.5, height: 1.4),
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 14),

          // 3. DiSEqC 4'lü Switch Standart Bağlantı Şeması
          _ToolCard(
            icon: Icons.hub,
            title: 'DiSEqC 1.0 (4\'lü Switch) Standart Port Dizilimi',
            accent: Colors.greenAccent,
            child: Column(
              children: const [
                _DiseqcRow('Port 1 (A / AA)', 'Türksat 42°E (Ana Uydu)', Colors.amberAccent),
                _DiseqcRow('Port 2 (B / AB)', 'Hotbird 13°E', Colors.cyanAccent),
                _DiseqcRow('Port 3 (C / BA)', 'Eutelsat 7°E (Digiturk)', Colors.lightGreenAccent),
                _DiseqcRow('Port 4 (D / BB)', 'Astra 19.2°E veya Azerspace 46°E', Colors.purpleAccent),
              ],
            ),
          ),

          const SizedBox(height: 14),

          // 4. Türksat Şebeke & TKGS Hızlı Kopyala Kartları
          _ToolCard(
            icon: Icons.settings_input_antenna,
            title: 'Türksat 42°E Otomatik Şebeke Tarama',
            accent: Colors.purpleAccent,
            child: Column(
              children: ChannelDatabase.turksatNetworkScan.map((item) {
                return ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(item['title']!, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.bold)),
                  subtitle: Text(item['freq']!, style: const TextStyle(color: Colors.white70, fontSize: 12)),
                  trailing: IconButton(
                    icon: const Icon(Icons.copy, color: Colors.cyanAccent, size: 19),
                    onPressed: () {
                      Clipboard.setData(ClipboardData(text: '${item['title']}\n${item['freq']}\nŞebeke Arama: Açık'));
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Şebeke tarama frekansı kopyalandı!'), duration: Duration(seconds: 2)),
                      );
                    },
                  ),
                );
              }).toList(),
            ),
          ),
        ],
      ),
    );
  }
}

class _ToolCard extends StatelessWidget {
  const _ToolCard({
    required this.icon,
    required this.title,
    required this.accent,
    required this.child,
  });

  final IconData icon;
  final String title;
  final Color accent;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFF131C31),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: accent.withOpacity(0.28)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: accent, size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Text(title, style: TextStyle(color: accent, fontWeight: FontWeight.bold, fontSize: 14)),
              ),
            ],
          ),
          const SizedBox(height: 12),
          child,
        ],
      ),
    );
  }
}

class _MiniStat extends StatelessWidget {
  const _MiniStat(this.label, this.val, this.color);
  final String label;
  final String val;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: Colors.white.withOpacity(0.05),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: const TextStyle(color: Colors.white54, fontSize: 11)),
            const SizedBox(height: 3),
            Text(val, style: TextStyle(color: color, fontSize: 17, fontWeight: FontWeight.w800)),
          ],
        ),
      ),
    );
  }
}

class _DiseqcRow extends StatelessWidget {
  const _DiseqcRow(this.port, this.sat, this.color);
  final String port;
  final String sat;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          Container(
            width: 116,
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: color.withOpacity(0.18),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(port, style: TextStyle(color: color, fontWeight: FontWeight.bold, fontSize: 11.5)),
          ),
          const SizedBox(width: 10),
          Expanded(child: Text(sat, style: const TextStyle(color: Colors.white, fontSize: 13))),
        ],
      ),
    );
  }
}
