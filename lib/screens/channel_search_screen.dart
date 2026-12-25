import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../data/channel_database.dart';
import '../models/satellite.dart';

/// 8.800+ Kanallı, Logolu, 33 Uydulu Global Frekans Arama Ekranı:
/// - "tv8" yazıldığında Türksat, Hotbird (İtalya), Hellas Sat, Thor (İsveç) dahil TÜM uydulardaki
///   eşleşen kanalları logoları, uydusu ve frekansıyla anında listeler!
/// - Favori Kanallar (★) ve "+ Kanal Ekle" (kalıcı yerel kayıt) destekli.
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
  bool _isRefreshing = false;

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

  Future<void> _toggleFavorite(String favKey) async {
    setState(() {
      if (_favorites.contains(favKey)) {
        _favorites.remove(favKey);
      } else {
        _favorites.add(favKey);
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

  static String _compact(String s) => s.toLowerCase().replaceAll(RegExp(r'[\s\-\.,_]+'), '');

  List<ChannelFrequency> get _allChannels => [..._customChannels, ...widget.channels];

  List<ChannelFrequency> get _filteredChannels {
    final q = _query.trim().toLowerCase();
    final qCompact = _compact(q);

    // Kullanıcı arama yaparken tüm uydularda arasın (özel bir uydu seçmediyse)
    return _allChannels.where((c) {
      if (_selectedSatId != 'all' && c.satelliteId != _selectedSatId) return false;
      if (_onlyFreeToAir && !c.isFreeToAir) return false;
      final favId = '${c.satelliteId}|${c.channelName}';
      if (_onlyFavorites && !_favorites.contains(favId) && !_favorites.contains(c.channelName)) {
        return false;
      }
      if (q.isEmpty) return true;

      if (c.channelName.toLowerCase().contains(q)) return true;
      if (qCompact.isNotEmpty && _compact(c.channelName).contains(qCompact)) return true;
      if (c.frequencyMhz.toString().contains(q)) return true;
      if (c.satelliteName.toLowerCase().contains(q)) return true;
      if (c.category.toLowerCase().contains(q)) return true;
      if (c.quality.toLowerCase() == q) return true;
      return false;
    }).toList();
  }

  void _copyFrequency(ChannelFrequency ch) {
    Clipboard.setData(ClipboardData(text: ch.toShareText()));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('${ch.channelName} (${ch.satelliteName}) frekansı kopyalandı!'),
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
                  items: ChannelDatabase.satellites
                      .map((s) => DropdownMenuItem(value: s.id, child: Text(s.shortName)))
                      .toList(),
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

                final sat = ChannelDatabase.satellites.firstWhere(
                  (s) => s.id == satId,
                  orElse: () => ChannelDatabase.satellites.first,
                );

                _saveCustomChannel(ChannelFrequency(
                  satelliteId: sat.id,
                  satelliteName: sat.shortName,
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
            tooltip: 'İnternetten Güncel Kanalları Çek',
            icon: _isRefreshing
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.cyanAccent),
                  )
                : const Icon(Icons.sync, color: Colors.cyanAccent),
            onPressed: _isRefreshing
                ? null
                : () async {
                    setState(() => _isRefreshing = true);
                    await widget.onRefresh();
                    if (mounted) {
                      setState(() => _isRefreshing = false);
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text('Kanal listesi güncel (${widget.channels.length} kanal)!')),
                      );
                    }
                  },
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
          // Arama Kutusu
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 6),
            child: TextField(
              controller: _searchCtrl,
              onChanged: (val) => setState(() => _query = val),
              decoration: InputDecoration(
                hintText: 'Tüm uydularda kanal ara (ör: TV8, TRT, BBC, 11794)...',
                hintStyle: const TextStyle(fontSize: 13, color: Colors.white38),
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
                isDense: true,
                filled: true,
                fillColor: const Color(0xFF131C31),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
          ),

          // Tüm 33 Uydu Seçici + Favoriler + Şifresiz Filtresi
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
            child: Row(
              children: [
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    decoration: BoxDecoration(
                      color: const Color(0xFF131C31),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: Colors.white12),
                    ),
                    child: DropdownButtonHideUnderline(
                      child: DropdownButton<String>(
                        value: _selectedSatId,
                        dropdownColor: const Color(0xFF0F172A),
                        isExpanded: true,
                        style: const TextStyle(color: Colors.white, fontSize: 13),
                        items: [
                          const DropdownMenuItem(value: 'all', child: Text('🌍 Tüm Uydular (Tümü)')),
                          ...ChannelDatabase.satellites.map(
                            (s) => DropdownMenuItem(value: s.id, child: Text('🛰️ ${s.shortName}')),
                          ),
                        ],
                        onChanged: (v) => setState(() => _selectedSatId = v ?? 'all'),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                FilterChip(
                  visualDensity: VisualDensity.compact,
                  label: const Icon(Icons.star, size: 17),
                  selected: _onlyFavorites,
                  selectedColor: Colors.amber.shade800,
                  onSelected: (v) => setState(() => _onlyFavorites = v),
                ),
                const SizedBox(width: 4),
                FilterChip(
                  visualDensity: VisualDensity.compact,
                  label: const Text('FTA', style: TextStyle(fontSize: 11.5)),
                  selected: _onlyFreeToAir,
                  selectedColor: Colors.green.shade700,
                  onSelected: (v) => setState(() => _onlyFreeToAir = v),
                ),
              ],
            ),
          ),

          // Kanal Sonuç Listesi (Logolu)
          Expanded(
            child: results.isEmpty
                ? const Center(
                    child: Text('Aradığın kriterde kanal bulunamadı.', style: TextStyle(color: Colors.white54)),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.fromLTRB(14, 6, 14, 84),
                    itemCount: results.length,
                    itemBuilder: (context, index) {
                      final ch = results[index];
                      final favKey = '${ch.satelliteId}|${ch.channelName}';
                      final isFav = _favorites.contains(favKey) || _favorites.contains(ch.channelName);

                      return Card(
                        color: const Color(0xFF131C31),
                        margin: const EdgeInsets.only(bottom: 9),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                          side: BorderSide(color: Colors.white.withOpacity(0.08)),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(11),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: [
                              // Gerçek Kanal Logosu (çevrimdışıyken veya logo yoksa şık baş harf kutusu)
                              _ChannelLogoBox(name: ch.channelName, logoUrl: ch.logoUrl),
                              const SizedBox(width: 11),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Expanded(
                                          child: Text(
                                            ch.channelName,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              color: Colors.white,
                                              fontWeight: FontWeight.bold,
                                              fontSize: 15,
                                            ),
                                          ),
                                        ),
                                        _Badge(ch.quality, ch.quality == '4K' ? Colors.purple : Colors.blue.shade700),
                                        const SizedBox(width: 4),
                                        _Badge(
                                          ch.isFreeToAir ? 'FTA' : 'Şifreli',
                                          ch.isFreeToAir ? Colors.green.shade700 : Colors.orange.shade800,
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      '🛰️ ${ch.satelliteName}  •  ${ch.frequencyMhz} MHz ${ch.polarization}  •  SR ${ch.symbolRate}',
                                      style: const TextStyle(
                                        color: Colors.cyanAccent,
                                        fontWeight: FontWeight.w600,
                                        fontSize: 12.2,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      'FEC ${ch.fec} (${ch.modulation})  •  ${ch.category}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(color: Colors.white54, fontSize: 11.2),
                                    ),
                                  ],
                                ),
                              ),
                              Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  IconButton(
                                    padding: EdgeInsets.zero,
                                    constraints: const BoxConstraints(minWidth: 30, minHeight: 30),
                                    icon: Icon(
                                      isFav ? Icons.star : Icons.star_border,
                                      color: isFav ? Colors.amberAccent : Colors.white38,
                                      size: 20,
                                    ),
                                    onPressed: () => _toggleFavorite(favKey),
                                  ),
                                  IconButton(
                                    padding: EdgeInsets.zero,
                                    constraints: const BoxConstraints(minWidth: 30, minHeight: 30),
                                    tooltip: 'Frekansı Kopyala',
                                    icon: const Icon(Icons.copy, size: 17, color: Colors.cyanAccent),
                                    onPressed: () => _copyFrequency(ch),
                                  ),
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
}

class _ChannelLogoBox extends StatelessWidget {
  const _ChannelLogoBox({required this.name, required this.logoUrl});
  final String name;
  final String logoUrl;

  @override
  Widget build(BuildContext context) {
    final initials = name.trim().isNotEmpty
        ? name.trim().substring(0, name.trim().length >= 2 ? 2 : 1).toUpperCase()
        : 'TV';

    return Container(
      width: 50,
      height: 50,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: logoUrl.isNotEmpty ? Colors.white.withOpacity(0.94) : const Color(0xFF1E293B),
        borderRadius: BorderRadius.circular(11),
        border: Border.all(color: Colors.white12),
      ),
      child: logoUrl.isNotEmpty
          ? Image.network(
              logoUrl,
              fit: BoxFit.contain,
              errorBuilder: (_, __, ___) => Center(
                child: Text(
                  initials,
                  style: const TextStyle(
                    color: Color(0xFF0F172A),
                    fontWeight: FontWeight.w900,
                    fontSize: 15,
                  ),
                ),
              ),
            )
          : Center(
              child: Text(
                initials,
                style: const TextStyle(
                  color: Colors.cyanAccent,
                  fontWeight: FontWeight.w900,
                  fontSize: 15,
                ),
              ),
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
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
      decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(5)),
      child: Text(text, style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold)),
    );
  }
}
