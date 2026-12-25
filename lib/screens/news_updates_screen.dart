import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;

class FrequencyAnnouncement {
  const FrequencyAnnouncement({
    required this.title,
    required this.date,
    required this.tag,
    required this.satellite,
    required this.frequency,
    required this.summary,
  });

  final String title;
  final String date;
  final String tag;
  final String satellite;
  final String frequency;
  final String summary;

  factory FrequencyAnnouncement.fromJson(Map<String, dynamic> j) => FrequencyAnnouncement(
        title: j['title'] as String? ?? '',
        date: j['date'] as String? ?? '',
        tag: j['tag'] as String? ?? 'DUYURU',
        satellite: j['satellite'] as String? ?? 'Türksat 42°E',
        frequency: j['frequency'] as String? ?? '',
        summary: j['summary'] as String? ?? '',
      );
}

/// Frekansı yeni değişen kanallar ve uydu duyuruları ekranı.
/// İnternet varsa GitHub'daki announcements.json dosyasından güncel duyuruları tek tıkla çeker!
class NewsUpdatesScreen extends StatefulWidget {
  const NewsUpdatesScreen({super.key});

  @override
  State<NewsUpdatesScreen> createState() => _NewsUpdatesScreenState();
}

class _NewsUpdatesScreenState extends State<NewsUpdatesScreen> {
  static const _remoteUrl =
      'https://raw.githubusercontent.com/dincergerceler/uydubul-pro/main/assets/data/announcements.json';

  List<FrequencyAnnouncement> _items = const [];
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    _loadLocal();
  }

  Future<void> _loadLocal() async {
    try {
      final raw = await rootBundle.loadString('assets/data/announcements.json');
      final list = (jsonDecode(raw) as List<dynamic>)
          .map((e) => FrequencyAnnouncement.fromJson(e as Map<String, dynamic>))
          .toList();
      if (mounted) setState(() => _items = list);
    } catch (_) {}
  }

  Future<void> _refreshRemote() async {
    setState(() => _loading = true);
    try {
      final res = await http.get(Uri.parse(_remoteUrl)).timeout(const Duration(seconds: 10));
      if (res.statusCode == 200) {
        final list = (jsonDecode(res.body) as List<dynamic>)
            .map((e) => FrequencyAnnouncement.fromJson(e as Map<String, dynamic>))
            .toList();
        if (list.isNotEmpty && mounted) {
          setState(() => _items = list);
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Duyurular ve yeni frekanslar güncellendi!')),
          );
        }
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Çevrimdışı duyurular gösteriliyor.')),
        );
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Color _tagColor(String tag) {
    switch (tag.toUpperCase()) {
      case 'ÖNEMLİ':
        return Colors.redAccent;
      case 'FREKANS':
        return Colors.cyanAccent;
      case 'SPOR':
        return Colors.greenAccent;
      default:
        return Colors.amberAccent;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0A101E),
      appBar: AppBar(
        backgroundColor: const Color(0xFF0F172A),
        title: const Text('Duyurular & Yeni Frekanslar'),
        actions: [
          IconButton(
            tooltip: 'Duyuruları Yenile',
            icon: _loading
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.cyanAccent),
                  )
                : const Icon(Icons.sync, color: Colors.cyanAccent),
            onPressed: _loading ? null : _refreshRemote,
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _refreshRemote,
        child: ListView.builder(
          padding: const EdgeInsets.all(14),
          itemCount: _items.length,
          itemBuilder: (context, index) {
            final item = _items[index];
            final color = _tagColor(item.tag);

            return Card(
              color: const Color(0xFF131C31),
              margin: const EdgeInsets.only(bottom: 12),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(15),
                side: BorderSide(color: color.withOpacity(0.28)),
              ),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: color.withOpacity(0.18),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            item.tag,
                            style: TextStyle(color: color, fontWeight: FontWeight.bold, fontSize: 10.5),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          '🛰️ ${item.satellite}',
                          style: const TextStyle(color: Colors.white70, fontSize: 12),
                        ),
                        const Spacer(),
                        Text(item.date, style: const TextStyle(color: Colors.white38, fontSize: 11.5)),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      item.title,
                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15.5),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      item.summary,
                      style: const TextStyle(color: Colors.white70, fontSize: 13, height: 1.4),
                    ),
                    if (item.frequency.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                        decoration: BoxDecoration(
                          color: Colors.black26,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                item.frequency,
                                style: const TextStyle(
                                  color: Colors.cyanAccent,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 12.5,
                                ),
                              ),
                            ),
                            IconButton(
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints(minWidth: 30, minHeight: 30),
                              tooltip: 'Kopyala',
                              icon: const Icon(Icons.copy, size: 17, color: Colors.amberAccent),
                              onPressed: () {
                                Clipboard.setData(
                                  ClipboardData(text: '${item.title}\n${item.satellite}\n${item.frequency}'),
                                );
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(content: Text('Duyuru frekansı kopyalandı!')),
                                );
                              },
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
