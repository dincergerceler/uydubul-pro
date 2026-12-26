import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../data/channel_database.dart';
import '../models/satellite.dart';
import '../services/app_settings.dart';
import '../services/frequency_sync_service.dart';
import '../widgets/visual_guide_sheet.dart';
import 'settings_screen.dart';

/// 8.800+ Kanallı, Logolu, 33 Uydulu Global Frekans Arama Ekranı.
/// Sağ üstteki Yenile (↻) butonu internetten tüm uyduların en güncel frekanslarını anlık çeker ve telefona kaydeder.
class ChannelSearchScreen extends StatefulWidget {
  const ChannelSearchScreen({
    super.key,
    required this.channels,
    required this.lastUpdatedText,
    required this.onRefresh,
  });

  final List<ChannelFrequency> channels;
  final String lastUpdatedText;
  final Future<SyncResult> Function() onRefresh;

  @override
  State<ChannelSearchScreen> createState() => _ChannelSearchScreenState();
}

class _ChannelSearchScreenState extends State<ChannelSearchScreen> {
  static const _favKey = 'uydubul_fav_channels';

  final TextEditingController _searchCtrl = TextEditingController();
  String _query = '';
  String _selectedSatId = 'all';
  bool _onlyFreeToAir = false;
  bool _onlyFavorites = false;
  bool _isRefreshing = false;

  Set<String> _favorites = {};

  @override
  void initState() {
    super.initState();
    _loadFavorites();
  }

  Future<void> _loadFavorites() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      // Eski "deneme" özel kanal kaydını tamamen sil
      if (prefs.containsKey('uydubul_custom_channels')) {
        await prefs.remove('uydubul_custom_channels');
      }
      final favList = prefs.getStringList(_favKey) ?? [];
      if (mounted) {
        setState(() => _favorites = favList.toSet());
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

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  static String _compact(String s) => s.toLowerCase().replaceAll(RegExp(r'[\s\-\.,_]+'), '');

  List<ChannelFrequency> get _filteredChannels {
    final q = _query.trim().toLowerCase();
    final qCompact = _compact(q);

    return widget.channels.where((c) {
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
        content: Text('${ch.channelName} (${ch.satelliteName}) ${appSettings.t('freq_copied')}'),
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 2),
      ),
    );
  }

  Future<void> _handleLiveRefresh() async {
    setState(() => _isRefreshing = true);
    final res = await widget.onRefresh();
    if (!mounted) return;
    setState(() => _isRefreshing = false);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        backgroundColor: res.fromInternet ? Colors.green.shade700 : Colors.orange.shade800,
        content: Text(
          res.fromInternet
              ? '✓ ${res.channels.length} ${appSettings.t('freq_synced')} (${res.updatedAtText})'
              : appSettings.t('freq_sync_fail'),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: appSettings,
      builder: (context, _) {
        final results = _filteredChannels;

        return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('${appSettings.t('tab_freq')} (${results.length})', style: const TextStyle(fontSize: 17)),
            Text(
              widget.lastUpdatedText,
              style: TextStyle(fontSize: 11, color: Theme.of(context).colorScheme.onSurface.withOpacity(0.6)),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Sync',
            icon: _isRefreshing
                ? SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2, color: Theme.of(context).colorScheme.primary),
                  )
                : Icon(Icons.sync, color: Theme.of(context).colorScheme.primary),
            onPressed: _isRefreshing ? null : _handleLiveRefresh,
          ),
          IconButton(
            tooltip: appSettings.t('guide_tooltip'),
            icon: const Icon(Icons.help_outline),
            onPressed: () => showVisualGuideSheet(context, initialPage: 4),
          ),
          IconButton(
            tooltip: appSettings.t('settings_tooltip'),
            icon: const Icon(Icons.settings_outlined),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const SettingsScreen()),
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 6),
            child: TextField(
              controller: _searchCtrl,
              keyboardType: TextInputType.text,
              textCapitalization: TextCapitalization.words,
              onChanged: (val) => setState(() => _query = val),
              decoration: InputDecoration(
                hintText: appSettings.t('freq_search_hint'),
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
                          DropdownMenuItem(value: 'all', child: Text('🌍 ${appSettings.t('freq_all_sats')}')),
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
          Expanded(
            child: results.isEmpty
                ? Center(
                    child: Text(appSettings.t('freq_empty'), style: const TextStyle(color: Colors.white54)),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.fromLTRB(14, 6, 14, 24),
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
      },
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
                  style: const TextStyle(color: Color(0xFF0F172A), fontWeight: FontWeight.w900, fontSize: 15),
                ),
              ),
            )
          : Center(
              child: Text(
                initials,
                style: const TextStyle(color: Colors.cyanAccent, fontWeight: FontWeight.w900, fontSize: 15),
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
