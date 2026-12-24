import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../data/channel_database.dart';
import '../models/satellite.dart';

/// Kanal adı veya frekans yazarak Türksat ve diğer uyduların güncel frekanslarını bulan ekran.
class ChannelSearchScreen extends StatefulWidget {
  const ChannelSearchScreen({
    super.key,
    required this.channels,
    required this.onRefresh,
  });

  final List<ChannelFrequency> channels;
  final Future<void> Function() onRefresh;

  @override
  State<ChannelSearchScreen> createState() => _ChannelSearchScreenState();
}

class _ChannelSearchScreenState extends State<ChannelSearchScreen> {
  final TextEditingController _searchCtrl = TextEditingController();
  String _query = '';
  String _selectedSatId = 'all';
  bool _onlyFreeToAir = false;

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  List<ChannelFrequency> get _filteredChannels {
    final q = _query.trim().toLowerCase();
    return widget.channels.where((c) {
      if (_selectedSatId != 'all' && c.satelliteId != _selectedSatId) {
        return false;
      }
      if (_onlyFreeToAir && !c.isFreeToAir) {
        return false;
      }
      if (q.isEmpty) return true;
      return c.channelName.toLowerCase().contains(q) ||
          c.frequencyMhz.toString().contains(q) ||
          c.category.toLowerCase().contains(q) ||
          c.satelliteName.toLowerCase().contains(q) ||
          c.quality.toLowerCase().contains(q);
    }).toList();
  }

  void _copyFrequency(ChannelFrequency ch) {
    Clipboard.setData(ClipboardData(text: ch.toShareText()));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('${ch.channelName} frekansı kopyalandı! (WhatsApp\'a yapıştırabilirsin)'),
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 2),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final results = _filteredChannels;

    return Scaffold(
      backgroundColor: const Color(0xFF0A101E),
      appBar: AppBar(
        backgroundColor: const Color(0xFF0F172A),
        title: const Text('Güncel Kanal & Frekans Ara'),
        actions: [
          IconButton(
            tooltip: 'Frekansları Güncelle',
            icon: const Icon(Icons.sync, color: Colors.cyanAccent),
            onPressed: widget.onRefresh,
          ),
        ],
      ),
      body: Column(
        children: [
          // Arama Kutusu
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
            child: TextField(
              controller: _searchCtrl,
              onChanged: (val) => setState(() => _query = val),
              decoration: InputDecoration(
                hintText: 'Kanal adı veya frekans yaz (ör: TRT 1, ATV, 11794)...',
                prefixIcon: const Icon(Icons.search, color: Colors.cyanAccent),
                suffixIcon: _query.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear),
                        onPressed: () {
                          _searchCtrl.clear();
                          setState(() => _query = '');
                        },
                      )
                    : null,
                filled: true,
                fillColor: const Color(0xFF131C31),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
          ),

          // Uydu Filtre Çipleri + Şifresiz Filtresi
          SizedBox(
            height: 44,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              children: [
                _satChip('all', 'Tümü'),
                _satChip('turksat_42e', 'Türksat 42°E'),
                _satChip('hotbird_13e', 'Hotbird 13°E'),
                _satChip('eutelsat_7e', 'Eutelsat 7°E'),
                _satChip('azerspace_46e', 'Azerspace 46°E'),
                const SizedBox(width: 6),
                FilterChip(
                  label: const Text('Şifresiz (FTA)'),
                  selected: _onlyFreeToAir,
                  selectedColor: Colors.green.shade700,
                  onSelected: (v) => setState(() => _onlyFreeToAir = v),
                ),
              ],
            ),
          ),

          // Türksat Şebeke (Otomatik Arama) Bilgi Şeridi
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 8, 14, 4),
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: const Color(0xFF172554).withOpacity(0.65),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.cyanAccent.withOpacity(0.25)),
              ),
              child: const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '📡 Türksat 42°E Otomatik Şebeke Tarama (TKGS)',
                    style: TextStyle(color: Colors.cyanAccent, fontWeight: FontWeight.bold, fontSize: 12.5),
                  ),
                  SizedBox(height: 2),
                  Text(
                    '12380 MHz • Dikey (V) • SR 27500 • Şebeke Arama: Açık',
                    style: TextStyle(color: Colors.white70, fontSize: 12),
                  ),
                ],
              ),
            ),
          ),

          // Sonuç Listesi
          Expanded(
            child: results.isEmpty
                ? const Center(
                    child: Text(
                      'Aradığın kriterde kanal bulunamadı.',
                      style: TextStyle(color: Colors.white54),
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.fromLTRB(14, 6, 14, 20),
                    itemCount: results.length,
                    itemBuilder: (context, index) {
                      final ch = results[index];
                      return Card(
                        color: const Color(0xFF131C31),
                        margin: const EdgeInsets.only(bottom: 10),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                          side: BorderSide(color: Colors.white.withOpacity(0.08)),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(13),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      ch.channelName,
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontWeight: FontWeight.bold,
                                        fontSize: 16,
                                      ),
                                    ),
                                  ),
                                  _Badge(ch.quality, ch.quality == '4K' ? Colors.purple : Colors.blue.shade700),
                                  const SizedBox(width: 6),
                                  _Badge(
                                    ch.isFreeToAir ? 'Şifresiz' : 'Şifreli',
                                    ch.isFreeToAir ? Colors.green.shade700 : Colors.orange.shade800,
                                  ),
                                  IconButton(
                                    tooltip: 'Frekansı Kopyala',
                                    icon: const Icon(Icons.copy, size: 18, color: Colors.cyanAccent),
                                    onPressed: () => _copyFrequency(ch),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              Wrap(
                                spacing: 14,
                                runSpacing: 6,
                                children: [
                                  _InfoPair('Uydu', ch.satelliteName),
                                  _InfoPair('Frekans', '${ch.frequencyMhz} MHz'),
                                  _InfoPair('Pol', ch.polarizationLabel),
                                  _InfoPair('SR', '${ch.symbolRate}'),
                                  _InfoPair('FEC', '${ch.fec} (${ch.modulation})'),
                                ],
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  Widget _satChip(String id, String label) {
    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: ChoiceChip(
        label: Text(label),
        selected: _selectedSatId == id,
        selectedColor: const Color(0xFF0284C7),
        onSelected: (_) => setState(() => _selectedSatId = id),
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge(this.text, this.color);
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        text,
        style: const TextStyle(color: Colors.white, fontSize: 10.5, fontWeight: FontWeight.bold),
      ),
    );
  }
}

class _InfoPair extends StatelessWidget {
  const _InfoPair(this.label, this.value);
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return RichText(
      text: TextSpan(
        style: const TextStyle(fontSize: 12.5),
        children: [
          TextSpan(text: '$label: ', style: const TextStyle(color: Colors.white54)),
          TextSpan(text: value, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }
}
