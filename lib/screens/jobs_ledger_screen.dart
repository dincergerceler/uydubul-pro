import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

class ServiceJob {
  ServiceJob({
    required this.id,
    required this.customerName,
    required this.phone,
    required this.address,
    required this.satellite,
    required this.dishSize,
    required this.priceTl,
    required this.note,
    required this.dateStr,
    this.isCompleted = true,
  });

  final String id;
  final String customerName;
  final String phone;
  final String address;
  final String satellite;
  final String dishSize;
  final double priceTl;
  final String note;
  final String dateStr;
  bool isCompleted;

  Map<String, dynamic> toJson() => {
        'id': id,
        'customerName': customerName,
        'phone': phone,
        'address': address,
        'satellite': satellite,
        'dishSize': dishSize,
        'priceTl': priceTl,
        'note': note,
        'dateStr': dateStr,
        'isCompleted': isCompleted,
      };

  factory ServiceJob.fromJson(Map<String, dynamic> j) => ServiceJob(
        id: j['id'] as String? ?? '',
        customerName: j['customerName'] as String? ?? '',
        phone: j['phone'] as String? ?? '',
        address: j['address'] as String? ?? '',
        satellite: j['satellite'] as String? ?? 'Türksat 42°E',
        dishSize: j['dishSize'] as String? ?? '80 cm',
        priceTl: (j['priceTl'] as num?)?.toDouble() ?? 0,
        note: j['note'] as String? ?? '',
        dateStr: j['dateStr'] as String? ?? '',
        isCompleted: j['isCompleted'] as bool? ?? true,
      );

  String toWhatsAppSummary() {
    return '📡 Uydu Servis Özeti\n'
        'Müşteri: $customerName\n'
        'Uydu / Çanak: $satellite ($dishSize)\n'
        'Tarih: $dateStr\n'
        'Tutar: ${priceTl.toStringAsFixed(0)} TL\n'
        '${note.isNotEmpty ? 'Not: $note' : ''}';
  }
}

/// Uydu Ustası İş & Müşteri Defteri (Kalıcı kayıt + toplam gelir + tek tuşla WhatsApp özeti kopyalama).
class JobsLedgerScreen extends StatefulWidget {
  const JobsLedgerScreen({super.key});

  @override
  State<JobsLedgerScreen> createState() => _JobsLedgerScreenState();
}

class _JobsLedgerScreenState extends State<JobsLedgerScreen> {
  static const _jobsKey = 'uydubul_service_jobs';
  List<ServiceJob> _jobs = [];

  @override
  void initState() {
    super.initState();
    _loadJobs();
  }

  Future<void> _loadJobs() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_jobsKey);
      if (raw != null && raw.isNotEmpty) {
        final list = (jsonDecode(raw) as List<dynamic>)
            .map((e) => ServiceJob.fromJson(e as Map<String, dynamic>))
            .toList();
        if (mounted) setState(() => _jobs = list);
      }
    } catch (_) {}
  }

  Future<void> _persistJobs() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_jobsKey, jsonEncode(_jobs.map((e) => e.toJson()).toList()));
    } catch (_) {}
  }

  void _openAddJobDialog() {
    final nameCtrl = TextEditingController();
    final phoneCtrl = TextEditingController();
    final addrCtrl = TextEditingController();
    final priceCtrl = TextEditingController(text: '1000');
    final noteCtrl = TextEditingController();
    String sat = 'Türksat 42°E';
    String dish = '80 cm';

    showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          backgroundColor: const Color(0xFF0F172A),
          title: const Text('Yeni Servis / Müşteri Kaydı'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: 'Müşteri Adı')),
                TextField(controller: phoneCtrl, keyboardType: TextInputType.phone, decoration: const InputDecoration(labelText: 'Telefon')),
                TextField(controller: addrCtrl, decoration: const InputDecoration(labelText: 'Adres / Mahalle')),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        value: sat,
                        dropdownColor: const Color(0xFF1E293B),
                        decoration: const InputDecoration(labelText: 'Uydu'),
                        items: const [
                          DropdownMenuItem(value: 'Türksat 42°E', child: Text('Türksat 42°E')),
                          DropdownMenuItem(value: 'Hotbird 13°E', child: Text('Hotbird 13°E')),
                          DropdownMenuItem(value: 'Eutelsat 7°E', child: Text('Eutelsat 7°E')),
                          DropdownMenuItem(value: 'Merkezi Sistem', child: Text('Merkezi Sistem')),
                        ],
                        onChanged: (v) => setDialogState(() => sat = v ?? sat),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        value: dish,
                        dropdownColor: const Color(0xFF1E293B),
                        decoration: const InputDecoration(labelText: 'Çanak'),
                        items: const [
                          DropdownMenuItem(value: '60 cm', child: Text('60 cm')),
                          DropdownMenuItem(value: '80 cm', child: Text('80 cm')),
                          DropdownMenuItem(value: '90 cm', child: Text('90 cm')),
                          DropdownMenuItem(value: '120 cm', child: Text('120 cm')),
                        ],
                        onChanged: (v) => setDialogState(() => dish = v ?? dish),
                      ),
                    ),
                  ],
                ),
                TextField(controller: priceCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Servis Ücreti (TL)')),
                TextField(controller: noteCtrl, decoration: const InputDecoration(labelText: 'İş Notu (LNB değişti, kablo vb.)')),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('İptal')),
            FilledButton(
              onPressed: () {
                if (nameCtrl.text.trim().isEmpty) return;
                final now = DateTime.now();
                final job = ServiceJob(
                  id: now.millisecondsSinceEpoch.toString(),
                  customerName: nameCtrl.text.trim(),
                  phone: phoneCtrl.text.trim(),
                  address: addrCtrl.text.trim(),
                  satellite: sat,
                  dishSize: dish,
                  priceTl: double.tryParse(priceCtrl.text.trim()) ?? 0,
                  note: noteCtrl.text.trim(),
                  dateStr: '${now.day.toString().padLeft(2, '0')}.${now.month.toString().padLeft(2, '0')}.${now.year}',
                );
                setState(() => _jobs.insert(0, job));
                _persistJobs();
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
    final totalIncome = _jobs.fold<double>(0, (sum, j) => sum + j.priceTl);

    return Scaffold(
      backgroundColor: const Color(0xFF0A101E),
      appBar: AppBar(
        backgroundColor: const Color(0xFF0F172A),
        title: const Text('Usta İş & Müşteri Defteri'),
      ),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: Colors.green.shade600,
        foregroundColor: Colors.white,
        onPressed: _openAddJobDialog,
        icon: const Icon(Icons.add),
        label: const Text('Yeni İş Ekle'),
      ),
      body: Column(
        children: [
          // Özet Kartı
          Padding(
            padding: const EdgeInsets.all(14),
            child: Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: const Color(0xFF131C31),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: Colors.greenAccent.withOpacity(0.3)),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  Column(
                    children: [
                      const Text('KAYITLI İŞ', style: TextStyle(color: Colors.white54, fontSize: 11)),
                      const SizedBox(height: 3),
                      Text('${_jobs.length}', style: const TextStyle(color: Colors.cyanAccent, fontSize: 22, fontWeight: FontWeight.w800)),
                    ],
                  ),
                  Column(
                    children: [
                      const Text('TOPLAM TUTAR', style: TextStyle(color: Colors.white54, fontSize: 11)),
                      const SizedBox(height: 3),
                      Text('${totalIncome.toStringAsFixed(0)} ₺', style: const TextStyle(color: Colors.greenAccent, fontSize: 22, fontWeight: FontWeight.w800)),
                    ],
                  ),
                ],
              ),
            ),
          ),

          Expanded(
            child: _jobs.isEmpty
                ? const Center(
                    child: Padding(
                      padding: EdgeInsets.all(24),
                      child: Text(
                        'Henüz servis kaydı yok.\nSağ alttaki "+ Yeni İş Ekle" ile müşteri, çanak ve servis tutarını kaydedebilirsin.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: Colors.white54, height: 1.5),
                      ),
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.fromLTRB(14, 0, 14, 84),
                    itemCount: _jobs.length,
                    itemBuilder: (context, index) {
                      final job = _jobs[index];
                      return Card(
                        color: const Color(0xFF131C31),
                        margin: const EdgeInsets.only(bottom: 10),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                        child: ListTile(
                          title: Row(
                            children: [
                              Expanded(
                                child: Text(job.customerName, style: const TextStyle(fontWeight: FontWeight.bold)),
                              ),
                              Text(
                                '${job.priceTl.toStringAsFixed(0)} ₺',
                                style: const TextStyle(color: Colors.greenAccent, fontWeight: FontWeight.bold),
                              ),
                            ],
                          ),
                          subtitle: Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: Text(
                              '${job.satellite} • ${job.dishSize} • ${job.dateStr}'
                              '${job.address.isNotEmpty ? '\n📍 ${job.address}' : ''}'
                              '${job.note.isNotEmpty ? '\n📝 ${job.note}' : ''}',
                              style: const TextStyle(color: Colors.white70, fontSize: 12.2, height: 1.35),
                            ),
                          ),
                          trailing: PopupMenuButton<String>(
                            color: const Color(0xFF1E293B),
                            onSelected: (act) {
                              if (act == 'copy') {
                                Clipboard.setData(ClipboardData(text: job.toWhatsAppSummary()));
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(content: Text('Servis özeti WhatsApp için kopyalandı!')),
                                );
                              } else if (act == 'delete') {
                                setState(() => _jobs.removeAt(index));
                                _persistJobs();
                              }
                            },
                            itemBuilder: (_) => const [
                              PopupMenuItem(value: 'copy', child: Text('WhatsApp Özeti Kopyala')),
                              PopupMenuItem(value: 'delete', child: Text('Kaydı Sil', style: TextStyle(color: Colors.redAccent))),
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
