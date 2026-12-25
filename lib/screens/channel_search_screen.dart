import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/satellite.dart';

/// Genişletilmiş Kanal & Frekans Arama Ekranı:
/// - 60+ hazır Türksat/Hotbird/Astra/Eutelsat/Azerspace kanalı
/// - Favori Kanallar (★)
/// - Usta için "+ Yeni Frekans / Kanal Ekle" (telefonda kalıcı saklanır)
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
  static const _favKey = 'uydubul_fav_channels';
  static const _customKey = 'uydubul_custom_channels';

  final TextEditingController _searchCtrl = TextEditingController();
  String _query = '';
  String _selectedSatId = 'all';
  bool _onlyFreeToAir = false;
  bool _onlyFavorites = false;

  Set<String> _favorites = {};
  List<ChannelFrequency> _customChannels = [];

  @override
  void initState() {
    super.initState();
    _loadLocalPrefs();
  }

  Future<void> _loadLocalPrefs() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final favList = prefs.getStringList(_favKey) ?? [];
      final rawCustom = prefs.getString(_customKey);
      final parsedCustom = <ChannelFrequency>[];
      if (rawCustom != null && rawCustom.isNotEmpty) {
        final decoded = jsonDecode(rawCustom) as List<dynamic>;
        for (final item in decoded) {
          parsedCustom.add(ChannelFrequency.fromJson(item as Map<String, dynamic>));
        }
      }
      if (mounted) {
        setState(() {
          _favorites = favList.toSet();
          _customChannels = parsedCustom;
        });
      }
    } catch (_) {}
  }

  Future<void> _toggleFavorite(String channelName) async {
    setState(() {
      if (_favorites.contains(channelName)) {
        _favorites.remove(channelName);
      } else {
        _favorites.add(channelName);
      }
    });
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(_favKey, _favorites.toList());
    } catch (_) {}
  }

  Future<void> _saveCustomChannel(ChannelFrequency ch) async {
    setState(() => _customChannels.insert(0, ch));
    try {
      final prefs = await SharedPreferences.getInstance();
      final encoded = jsonEncode(_customChannels.map((e) => e.toJson()).toList());
      await prefs.setString(_customKey, encoded);
    } catch (_) {}
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  List<ChannelFrequency> get _allChannels => [..._customChannels, ...widget.channels];

  List<ChannelFrequency> get _filteredChannels {
    final q = _query.trim().toLowerCase();
    return _allChannels.where((c) {
      if (_selectedSatId != 'all' && c.satelliteId != _selectedSatId) return false;
      if (_onlyFreeToAir && !c.isFreeToAir) return false;
      if (_onlyFavorites && !_favorites.contains(c.channelName)) return false;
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
        content: Text('${ch.channelName} frekansı kopyalandı!'),
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 2),
      ),
    );
  }

  void _openAddChannelDialog() {
    final nameCtrl = TextEditingController();
    final freqCtrl = TextEditingController(text: '12380');
    final srCtrl = TextEditingController(text: '27500');
    String pol = 'V';
    String satId = 'turksat_42e';

    showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          backgroundColor: const Color(0xFF0F172A),
          title: const Text('Yeni Kanal / Frekans Ekle'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(labelText: 'Kanal Adı (ör: TRT 1 HD)'),
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  value: satId,
                  dropdownColor: const Color(0xFF1E293B),
                  decoration: const InputDecoration(labelText: 'Uydu'),
                  items: const [
                    DropdownMenuItem(value: 'turksat_42e', child: Text('Türksat 42°E')),
                    DropdownMenuItem(value: 'hotbird_13e', child: Text('Hotbird 13°E')),
                    DropdownMenuItem(value: 'eutelsat_7e', child: Text('Eutelsat 7°E')),
                    DropdownMenuItem(value: 'astra_19e', child: Text('Astra 19.2°E')),
                    DropdownMenuItem(value: 'azerspace_46e', child: Text('Azerspace 46°E')),
                  ],
                  onChanged: (v) => setDialogState(() => satId = v ?? 'turksat_42e'),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: freqCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(labelText: 'Frekans (MHz)'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: srCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(labelText: 'Sembol (SR)'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                SegmentedButton<String>(
                  segments: const [
                    ButtonSegment(value: 'V', label: Text('Dikey (V)')),
                    ButtonSegment(value: 'H', label: Text('Yatay (H)')),
                  ],
                  selected: {pol},
                  onSelectionChanged: (s) => setDialogState(() => pol = s.first),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('İptal')),
            FilledButton(
              onPressed: () {
                final name = nameCtrl.text.trim();
                final freq = int.tryParse(freqCtrl.text.trim()) ?? 0;
                final sr = int.tryParse(srCtrl.text.trim()) ?? 30000;
                if (name.isEmpty || freq <= 0) return;

                final satNames = {
                  'turksat_42e': 'Türksat 42°E',
                  'hotbird_13e': 'Hotbird 13°E',
                  'eutelsat_7e': 'Eutelsat 7°E',
                  'astra_19e': 'Astra 19.2°E',
                  'azerspace_46e': 'Azerspace 46°E',
                };

                _saveCustomChannel(ChannelFrequency(
                  satelliteId: satId,
                  satelliteName: satNames[satId] ?? 'Türksat 42°E',
                  channelName: name,
                  frequencyMhz: freq,
                  polarization: pol,
                  symbolRate: sr,
                  fec: '3/4',
                  modulation: 'DVB-S2',
                  quality: 'HD',
                  isFreeToAir: true,
                  category: 'Özel',
                ));
                Navigator.pop(ctx);
              },
              child: const Text('Kaydet'),
            ),
          ],
        ),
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
        title: Text('Frekans Ara (${results.length})'),
        actions: [
          IconButton(
            tooltip: 'Frekansları Güncelle',
            icon: const Icon(Icons.sync, color: Colors.cyanAccent),
            onPressed: widget.onRefresh,
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'fab_add_channel',
        backgroundColor: const Color(0xFF0284C7),
        foregroundColor: Colors.white,
        onPressed: _openAddChannelDialog,
        icon: const Icon(Icons.add),
        label: const Text('Kanal Ekle'),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 8),
            child: TextField(
              controller: _searchCtrl,
              onChanged: (val) => setState(() => _query = val),
              decoration: InputDecoration(
                hintText: 'Kanal adı veya frekans (TRT, ATV, 11794, Spor)...',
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
          SizedBox(
            height: 44,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              children: [
                FilterChip(
                  avatar: Icon(Icons.star, size: 16, color: _onlyFavorites ? Colors.amber : Colors.white54),
                  label: const Text('Favoriler'),
                  selected: _onlyFavorites,
                  selectedColor: Colors.amber.shade900,
                  onSelected: (v) => setState(() => _onlyFavorites = v),
                ),
                const SizedBox(width: 6),
                _satChip('all', 'Tümü'),
                _satChip('turksat_42e', 'Türksat 42°E'),
                _satChip('hotbird_13e', 'Hotbird 13°E'),
                _satChip('eutelsat_7e', 'Eutelsat 7°E'),
                _satChip('astra_19e', 'Astra 19.2°E'),
                _satChip('azerspace_46e', 'Azerspace 46°E'),
                const SizedBox(width: 4),
                FilterChip(
                  label: const Text('Şifresiz (FTA)'),
                  selected: _onlyFreeToAir,
                  selectedColor: Colors.green.shade700,
                  onSelected: (v) => setState(() => _onlyFreeToAir = v),
                ),
              ],
            ),
          ),
          Expanded(
            child: results.isEmpty
                ? const Center(
                    child: Text('Aradığın kriterde kanal bulunamadı.', style: TextStyle(color: Colors.white54)),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.fromLTRB(14, 8, 14, 84),
                    itemCount: results.length,
                    itemBuilder: (context, index) {
                      final ch = results[index];
                      final isFav = _favorites.contains(ch.channelName);
                      return Card(
                        color: const Color(0xFF131C31),
                        margin: const EdgeInsets.only(bottom: 10),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                          side: BorderSide(color: Colors.white.withOpacity(0.08)),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  IconButton(
                                    padding: EdgeInsets.zero,
                                    constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                                    icon: Icon(
                                      isFav ? Icons.star : Icons.star_border,
                                      color: isFav ? Colors.amberAccent : Colors.white38,
                                      size: 21,
                                    ),
                                    onPressed: () => _toggleFavorite(ch.channelName),
                                  ),
                                  Expanded(
                                    child: Text(
                                      ch.channelName,
                                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15.5),
                                    ),
                                  ),
                                  _Badge(ch.quality, ch.quality == '4K' ? Colors.purple : Colors.blue.shade700),
                                  const SizedBox(width: 5),
                                  _Badge(ch.isFreeToAir ? 'Şifresiz' : 'Şifreli', ch.isFreeToAir ? Colors.green.shade700 : Colors.orange.shade800),
                                  IconButton(
                                    tooltip: 'Kopyala',
                                    icon: const Icon(Icons.copy, size: 18, color: Colors.cyanAccent),
                                    onPressed: () => _copyFrequency(ch),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 5),
                              Wrap(
                                spacing: 12,
                                runSpacing: 5,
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
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
      decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(6)),
      child: Text(text, style: const TextStyle(color: Colors.white, fontSize: 10.5, fontWeight: FontWeight.bold)),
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
        style: const TextStyle(fontSize: 12.2),
        children: [
          TextSpan(text: '$label: ', style: const TextStyle(color: Colors.white54)),
          TextSpan(text: value, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }
}
