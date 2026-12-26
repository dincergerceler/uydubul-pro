import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../services/app_settings.dart';
import 'settings_screen.dart';

class ServiceJob {
  ServiceJob({
    required this.id,
    required this.customerName,
    required this.phone,
    required this.address,
    required this.priceTl,
    required this.note,
    required this.dateStr,
    this.folder = 'Genel',
    this.isCompleted = false,
    this.isPaid = false,
  });

  final String id;
  String customerName;
  String phone;
  String address;
  double priceTl;
  String note;
  final String dateStr;
  String folder;
  bool isCompleted;
  bool isPaid;

  Map<String, dynamic> toJson() => {
        'id': id,
        'customerName': customerName,
        'phone': phone,
        'address': address,
        'priceTl': priceTl,
        'note': note,
        'dateStr': dateStr,
        'folder': folder,
        'isCompleted': isCompleted,
        'isPaid': isPaid,
      };

  factory ServiceJob.fromJson(Map<String, dynamic> j) => ServiceJob(
        id: j['id'] as String? ?? '',
        customerName: j['customerName'] as String? ?? '',
        phone: j['phone'] as String? ?? '',
        address: j['address'] as String? ?? '',
        priceTl: (j['priceTl'] as num?)?.toDouble() ?? 0,
        note: j['note'] as String? ?? '',
        dateStr: j['dateStr'] as String? ?? '',
        folder: j['folder'] as String? ?? 'Genel',
        isCompleted: j['isCompleted'] as bool? ?? false,
        isPaid: j['isPaid'] as bool? ?? true,
      );

  String toWhatsAppSummary(String currency) {
    return '📋 ${appSettings.t('ledger_title')}\n'
        '${appSettings.t('ledger_customer').replaceAll(' *', '')}: $customerName\n'
        '${phone.isNotEmpty ? '${appSettings.t('ledger_phone')}: $phone\n' : ''}'
        '${address.isNotEmpty ? '${appSettings.t('ledger_address')}: $address\n' : ''}'
        '📅 $dateStr\n'
        '💰 ${priceTl.toStringAsFixed(0)} $currency (${isPaid ? appSettings.t('ledger_paid') : appSettings.t('ledger_unpaid')})\n'
        '${isCompleted ? '✅ ${appSettings.t('filter_done')}' : '⏳ ${appSettings.t('filter_pending')}'}\n'
        '${note.isNotEmpty ? '📝 $note' : ''}';
  }
}

/// Profesyonel Usta İş & Müşteri Defteri:
/// - Klasör sistemi (ör. "ARALIK 2026") + tekli veya toplu klasöre taşıma
/// - Kayıt düzenleme + onaylı tekli/toplu silme
/// - Biten işler için yeşil tik (✓) & ödemesi alınmayanlar için kırmızı/turuncu uyarı işareti
/// - Gölgeli "1000" servis bedeli & geniş çok satırlı iş notu alanı
class JobsLedgerScreen extends StatefulWidget {
  const JobsLedgerScreen({super.key});

  @override
  State<JobsLedgerScreen> createState() => _JobsLedgerScreenState();
}

class _JobsLedgerScreenState extends State<JobsLedgerScreen> {
  static const _jobsKey = 'uydubul_service_jobs_v2';
  static const _foldersKey = 'uydubul_service_folders_v2';

  List<ServiceJob> _jobs = [];
  List<String> _folders = ['Genel'];
  String _selectedFolder = 'Tümü';
  String _statusFilter = 'all'; // 'all' | 'pending' | 'done' | 'unpaid'

  final TextEditingController _searchCtrl = TextEditingController();
  String _searchQuery = '';

  bool _selectionMode = false;
  final Set<String> _selectedIds = {};

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final savedFolders = prefs.getStringList(_foldersKey);
      final rawJobs = prefs.getString(_jobsKey) ?? prefs.getString('uydubul_service_jobs');

      final loadedFolders = (savedFolders != null && savedFolders.isNotEmpty)
          ? List<String>.from(savedFolders)
          : <String>['Genel'];
      if (!loadedFolders.contains('Genel')) loadedFolders.insert(0, 'Genel');

      final loadedJobs = <ServiceJob>[];
      if (rawJobs != null && rawJobs.isNotEmpty) {
        final decoded = jsonDecode(rawJobs) as List<dynamic>;
        for (final item in decoded) {
          final job = ServiceJob.fromJson(item as Map<String, dynamic>);
          loadedJobs.add(job);
          if (!loadedFolders.contains(job.folder)) {
            loadedFolders.add(job.folder);
          }
        }
      }

      if (mounted) {
        setState(() {
          _folders = loadedFolders;
          _jobs = loadedJobs;
        });
      }
    } catch (_) {}
  }

  Future<void> _persist() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(_foldersKey, _folders);
      await prefs.setString(_jobsKey, jsonEncode(_jobs.map((e) => e.toJson()).toList()));
    } catch (_) {}
  }

  static String _digitsOnly(String s) => s.replaceAll(RegExp(r'[^0-9]'), '');

  List<ServiceJob> get _visibleJobs {
    final rawQ = _searchQuery.trim().toLowerCase();
    final digitQ = _digitsOnly(rawQ);

    // Arama yapılıyorsa tüm klasörlerde ara ki taşınmış müşteri bile anında bulunsun!
    Iterable<ServiceJob> base = rawQ.isNotEmpty || _selectedFolder == 'Tümü'
        ? _jobs
        : _jobs.where((j) => j.folder == _selectedFolder);

    if (_statusFilter == 'done') {
      base = base.where((j) => j.isCompleted);
    } else if (_statusFilter == 'pending') {
      base = base.where((j) => !j.isCompleted);
    } else if (_statusFilter == 'unpaid') {
      base = base.where((j) => !j.isPaid);
    }

    if (rawQ.isEmpty) return base.toList();

    return base.where((j) {
      if (j.customerName.toLowerCase().contains(rawQ)) return true;
      if (j.note.toLowerCase().contains(rawQ)) return true;
      if (j.address.toLowerCase().contains(rawQ)) return true;
      if (j.folder.toLowerCase().contains(rawQ)) return true;
      if (j.dateStr.toLowerCase().contains(rawQ)) return true;
      if (j.phone.toLowerCase().contains(rawQ)) return true;
      // Telefon numarasının son 4 hanesi veya boşluksuz rakam eşleşmesi
      if (digitQ.isNotEmpty) {
        final phoneDigits = _digitsOnly(j.phone);
        if (phoneDigits.contains(digitQ)) return true;
      }
      return false;
    }).toList();
  }

  void _copyBulkForWhatsApp(List<ServiceJob> jobsToCopy, String title) {
    if (jobsToCopy.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Kopyalanacak kayıt bulunamadı.')),
      );
      return;
    }

    final cur = appSettings.currencySymbol;
    final paidSum = jobsToCopy.where((j) => j.isPaid).fold<double>(0, (s, j) => s + j.priceTl);
    final unpaidSum = jobsToCopy.where((j) => !j.isPaid).fold<double>(0, (s, j) => s + j.priceTl);

    final buf = StringBuffer();
    buf.writeln('📁 $title (${jobsToCopy.length})');
    buf.writeln('━━━━━━━━━━━━━━━━━━━━');

    for (int i = 0; i < jobsToCopy.length; i++) {
      final j = jobsToCopy[i];
      buf.writeln('${i + 1}) ${j.customerName}${j.phone.isNotEmpty ? '  |  ${j.phone}' : ''}');
      if (j.address.isNotEmpty) buf.writeln('   📍 ${j.address}');
      buf.writeln(
        '   📅 ${j.dateStr}  •  💰 ${j.priceTl.toStringAsFixed(0)} $cur (${j.isPaid ? '${appSettings.t('ledger_paid')} ✓' : '${appSettings.t('ledger_unpaid')} !'})  •  ${j.isCompleted ? '${appSettings.t('filter_done')} ✓' : appSettings.t('filter_pending')}',
      );
      if (j.note.isNotEmpty) buf.writeln('   📝 ${j.note}');
      if (i < jobsToCopy.length - 1) buf.writeln('');
    }

    buf.writeln('━━━━━━━━━━━━━━━━━━━━');
    buf.writeln('✅ ${appSettings.t('ledger_paid')}: ${paidSum.toStringAsFixed(0)} $cur');
    buf.writeln('⏳ ${appSettings.t('ledger_unpaid')}: ${unpaidSum.toStringAsFixed(0)} $cur');
    buf.writeln('📊 ${appSettings.t('ledger_total')}: ${(paidSum + unpaidSum).toStringAsFixed(0)} $cur');

    Clipboard.setData(ClipboardData(text: buf.toString()));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(appSettings.t('ledger_copied')),
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 3),
      ),
    );
  }

  void _exitSelectionMode() {
    setState(() {
      _selectionMode = false;
      _selectedIds.clear();
    });
  }

  void _toggleSelect(String id) {
    setState(() {
      if (_selectedIds.contains(id)) {
        _selectedIds.remove(id);
        if (_selectedIds.isEmpty) _selectionMode = false;
      } else {
        _selectedIds.add(id);
      }
    });
  }

  void _selectAllVisible() {
    final visible = _visibleJobs;
    setState(() {
      _selectionMode = true;
      if (_selectedIds.length == visible.length) {
        _selectedIds.clear();
      } else {
        _selectedIds
          ..clear()
          ..addAll(visible.map((e) => e.id));
      }
    });
  }

  Future<void> _confirmAndDeleteSingle(ServiceJob job) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF0F172A),
        title: const Row(
          children: [
            Icon(Icons.warning_amber_rounded, color: Colors.redAccent),
            SizedBox(width: 8),
            Text('Kaydı Sil'),
          ],
        ),
        content: Text(
          '"${job.customerName}" kaydını silmek istediğine emin misin? Bu işlem geri alınamaz.',
          style: const TextStyle(color: Colors.white70),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Vazgeç')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.redAccent),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Evet, Sil'),
          ),
        ],
      ),
    );

    if (ok == true) {
      setState(() {
        _jobs.removeWhere((j) => j.id == job.id);
        _selectedIds.remove(job.id);
      });
      await _persist();
    }
  }

  Future<void> _confirmAndDeleteSelected() async {
    if (_selectedIds.isEmpty) return;
    final count = _selectedIds.length;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF0F172A),
        title: const Row(
          children: [
            Icon(Icons.delete_forever, color: Colors.redAccent),
            SizedBox(width: 8),
            Text('Toplu Silme Onayı'),
          ],
        ),
        content: Text(
          'Seçili $count müşteri kaydını kalıcı olarak silmek istediğine emin misin?',
          style: const TextStyle(color: Colors.white70),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Vazgeç')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.redAccent),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text('$count Kaydı Sil'),
          ),
        ],
      ),
    );

    if (ok == true) {
      setState(() {
        _jobs.removeWhere((j) => _selectedIds.contains(j.id));
        _selectedIds.clear();
        _selectionMode = false;
      });
      await _persist();
    }
  }

  Future<String?> _openCreateFolderDialog() async {
    final folderCtrl = TextEditingController();
    final created = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF0F172A),
        title: Text(appSettings.t('ledger_new_folder')),
        content: TextField(
          controller: folderCtrl,
          autofocus: true,
          keyboardType: TextInputType.text,
          textCapitalization: TextCapitalization.words,
          decoration: InputDecoration(
            labelText: appSettings.t('ledger_folder_name'),
            hintText: appSettings.t('ledger_folder_hint'),
            border: const OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(appSettings.t('cancel'))),
          FilledButton(
            onPressed: () {
              final name = folderCtrl.text.trim();
              if (name.isNotEmpty) Navigator.pop(ctx, name);
            },
            child: Text(appSettings.t('create')),
          ),
        ],
      ),
    );

    if (created != null && created.isNotEmpty) {
      if (!_folders.contains(created)) {
        setState(() => _folders.add(created));
        await _persist();
      }
      return created;
    }
    return null;
  }

  Future<void> _openMoveToFolderDialog(Set<String> jobIds) async {
    if (jobIds.isEmpty) return;

    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFF0F172A),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    '${jobIds.length} Kaydı Klasöre Taşı',
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                  TextButton.icon(
                    icon: const Icon(Icons.create_new_folder, color: Colors.amberAccent),
                    label: const Text('Yeni Klasör', style: TextStyle(color: Colors.amberAccent)),
                    onPressed: () async {
                      final newFolder = await _openCreateFolderDialog();
                      if (newFolder != null && mounted) {
                        _moveJobsToFolder(jobIds, newFolder);
                        if (ctx.mounted) Navigator.pop(ctx);
                      }
                    },
                  ),
                ],
              ),
              const Divider(color: Colors.white12),
              ..._folders.map(
                (f) => ListTile(
                  leading: const Icon(Icons.folder, color: Colors.cyanAccent),
                  title: Text(f),
                  trailing: Text(
                    '${_jobs.where((j) => j.folder == f).length} kayıt',
                    style: const TextStyle(color: Colors.white54, fontSize: 12),
                  ),
                  onTap: () {
                    _moveJobsToFolder(jobIds, f);
                    Navigator.pop(ctx);
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _moveJobsToFolder(Set<String> jobIds, String targetFolder) async {
    setState(() {
      for (final j in _jobs) {
        if (jobIds.contains(j.id)) {
          j.folder = targetFolder;
        }
      }
      _selectedIds.clear();
      _selectionMode = false;
    });
    await _persist();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('${jobIds.length} kayıt "$targetFolder" klasörüne taşındı!'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  /// Yeni kayıt ekleme veya mevcut kaydı DÜZENLEME penceresi (Uydu/Çanak kaldırıldı, gölgeli 1000, geniş not).
  void _openJobFormDialog({ServiceJob? existing}) {
    final isEdit = existing != null;
    final nameCtrl = TextEditingController(text: existing?.customerName ?? '');
    final phoneCtrl = TextEditingController(text: existing?.phone ?? '');
    final addrCtrl = TextEditingController(text: existing?.address ?? '');
    // Gölgeli 1000: yeni kayıtta boş başlar, kullanıcı silmek zorunda kalmaz!
    final priceCtrl = TextEditingController(
      text: isEdit && existing.priceTl > 0 ? existing.priceTl.toStringAsFixed(0) : '',
    );
    final noteCtrl = TextEditingController(text: existing?.note ?? '');

    String folder = existing?.folder ?? (_selectedFolder == 'Tümü' ? 'Genel' : _selectedFolder);
    if (!_folders.contains(folder)) folder = 'Genel';
    bool isCompleted = existing?.isCompleted ?? false;
    bool isPaid = existing?.isPaid ?? false;

    showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          backgroundColor: const Color(0xFF0F172A),
          insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
          title: Text(isEdit ? appSettings.t('ledger_edit_job') : appSettings.t('ledger_add_job')),
          content: SizedBox(
            width: MediaQuery.of(context).size.width * 0.9,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: nameCtrl,
                    keyboardType: TextInputType.text,
                    textCapitalization: TextCapitalization.words,
                    decoration: InputDecoration(
                      labelText: appSettings.t('ledger_customer'),
                      prefixIcon: const Icon(Icons.person_outline),
                      border: const OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: phoneCtrl,
                    keyboardType: TextInputType.phone,
                    decoration: InputDecoration(
                      labelText: appSettings.t('ledger_phone'),
                      hintText: '+90 5XX XXX XX XX',
                      prefixIcon: const Icon(Icons.phone_outlined),
                      border: const OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: addrCtrl,
                    keyboardType: TextInputType.text,
                    textCapitalization: TextCapitalization.words,
                    decoration: InputDecoration(
                      labelText: appSettings.t('ledger_address'),
                      prefixIcon: const Icon(Icons.location_on_outlined),
                      border: const OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: priceCtrl,
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          decoration: InputDecoration(
                            labelText: '${appSettings.t('ledger_price')} (${appSettings.currencySymbol})',
                            hintText: '1000',
                            hintStyle: const TextStyle(color: Colors.white30),
                            prefixIcon: const Icon(Icons.payments_outlined),
                            border: const OutlineInputBorder(),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          value: folder,
                          dropdownColor: const Color(0xFF1E293B),
                          decoration: InputDecoration(
                            labelText: appSettings.t('ledger_folder'),
                            border: const OutlineInputBorder(),
                          ),
                          items: _folders
                              .map((f) => DropdownMenuItem(value: f, child: Text(f, overflow: TextOverflow.ellipsis)))
                              .toList(),
                          onChanged: (v) => setDialogState(() => folder = v ?? 'Genel'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: noteCtrl,
                    keyboardType: TextInputType.multiline,
                    textCapitalization: TextCapitalization.words,
                    minLines: 4,
                    maxLines: 7,
                    decoration: InputDecoration(
                      labelText: appSettings.t('ledger_note'),
                      alignLabelWithHint: true,
                      hintText: appSettings.t('ledger_note_hint'),
                      hintStyle: const TextStyle(color: Colors.white30, fontSize: 12.5),
                      border: const OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 8),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    activeColor: Colors.greenAccent,
                    title: Text(appSettings.t('ledger_done')),
                    value: isCompleted,
                    onChanged: (v) => setDialogState(() => isCompleted = v),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    activeColor: Colors.cyanAccent,
                    title: Text(
                      isPaid ? appSettings.t('ledger_paid') : appSettings.t('ledger_unpaid'),
                      style: TextStyle(color: isPaid ? Colors.greenAccent : Colors.orangeAccent),
                    ),
                    value: isPaid,
                    onChanged: (v) => setDialogState(() => isPaid = v),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('İptal')),
            FilledButton(
              onPressed: () {
                if (nameCtrl.text.trim().isEmpty) return;
                final parsedPrice = double.tryParse(priceCtrl.text.trim().replaceAll(',', '.')) ?? 0;

                if (isEdit) {
                  setState(() {
                    existing.customerName = nameCtrl.text.trim();
                    existing.phone = phoneCtrl.text.trim();
                    existing.address = addrCtrl.text.trim();
                    existing.priceTl = parsedPrice;
                    existing.note = noteCtrl.text.trim();
                    existing.folder = folder;
                    existing.isCompleted = isCompleted;
                    existing.isPaid = isPaid;
                  });
                } else {
                  final now = DateTime.now();
                  final job = ServiceJob(
                    id: now.millisecondsSinceEpoch.toString(),
                    customerName: nameCtrl.text.trim(),
                    phone: phoneCtrl.text.trim(),
                    address: addrCtrl.text.trim(),
                    priceTl: parsedPrice,
                    note: noteCtrl.text.trim(),
                    folder: folder,
                    isCompleted: isCompleted,
                    isPaid: isPaid,
                    dateStr:
                        '${now.day.toString().padLeft(2, '0')}.${now.month.toString().padLeft(2, '0')}.${now.year}',
                  );
                  setState(() => _jobs.insert(0, job));
                }
                _persist();
                Navigator.pop(ctx);
              },
              child: Text(isEdit ? 'Güncelle' : 'Kaydet'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: appSettings,
      builder: (context, _) {
        final visible = _visibleJobs;
        final paidTotal = visible.where((j) => j.isPaid).fold<double>(0, (s, j) => s + j.priceTl);
        final unpaidTotal = visible.where((j) => !j.isPaid).fold<double>(0, (s, j) => s + j.priceTl);

        return Scaffold(
          appBar: AppBar(
            leading: _selectionMode
                ? IconButton(icon: const Icon(Icons.close), onPressed: _exitSelectionMode)
                : null,
            title: Text(_selectionMode
                ? '${_selectedIds.length} ${appSettings.t('ledger_selected')}'
                : appSettings.t('ledger_title')),
        actions: _selectionMode
            ? [
                IconButton(
                  tooltip: 'Tümünü Seç',
                  icon: const Icon(Icons.select_all, color: Colors.cyanAccent),
                  onPressed: _selectAllVisible,
                ),
                IconButton(
                  tooltip: 'Seçilenleri WhatsApp İçin Kopyala',
                  icon: const Icon(Icons.copy_all, color: Colors.greenAccent),
                  onPressed: () {
                    final picked = _jobs.where((j) => _selectedIds.contains(j.id)).toList();
                    _copyBulkForWhatsApp(picked, 'Seçili Kayıtlar');
                  },
                ),
                IconButton(
                  tooltip: 'Klasöre Taşı',
                  icon: const Icon(Icons.drive_file_move, color: Colors.amberAccent),
                  onPressed: () => _openMoveToFolderDialog(Set<String>.from(_selectedIds)),
                ),
                IconButton(
                  tooltip: 'Seçilenleri Sil',
                  icon: const Icon(Icons.delete, color: Colors.redAccent),
                  onPressed: _confirmAndDeleteSelected,
                ),
              ]
            : [
                IconButton(
                  tooltip: 'Bu Klasörün Tamamını WhatsApp İçin Kopyala',
                  icon: const Icon(Icons.copy_all, color: Colors.greenAccent),
                  onPressed: () {
                    final title = _searchQuery.trim().isNotEmpty
                        ? 'Arama: "${_searchQuery.trim()}"'
                        : _selectedFolder;
                    _copyBulkForWhatsApp(visible, title);
                  },
                ),
                IconButton(
                  tooltip: 'Toplu Seçim / Taşıma / Silme',
                  icon: const Icon(Icons.checklist, color: Colors.cyanAccent),
                  onPressed: () => setState(() => _selectionMode = true),
                ),
                IconButton(
                  tooltip: 'Yeni Klasör Aç',
                  icon: const Icon(Icons.create_new_folder_outlined, color: Colors.amberAccent),
                  onPressed: _openCreateFolderDialog,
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
      floatingActionButton: _selectionMode
          ? null
          : FloatingActionButton.extended(
              heroTag: 'fab_add_job',
              backgroundColor: Colors.green.shade600,
              foregroundColor: Colors.white,
              onPressed: () => _openJobFormDialog(),
              icon: const Icon(Icons.add),
              label: Text(appSettings.t('ledger_add_job')),
            ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 4),
            child: TextField(
              controller: _searchCtrl,
              keyboardType: TextInputType.text,
              textCapitalization: TextCapitalization.words,
              onChanged: (v) => setState(() => _searchQuery = v),
              decoration: InputDecoration(
                hintText: appSettings.t('ledger_search_hint'),
                hintStyle: const TextStyle(fontSize: 13, color: Colors.white38),
                prefixIcon: const Icon(Icons.search, color: Colors.cyanAccent, size: 20),
                suffixIcon: _searchQuery.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear, size: 18),
                        onPressed: () {
                          _searchCtrl.clear();
                          setState(() => _searchQuery = '');
                        },
                      )
                    : null,
                isDense: true,
                filled: true,
                fillColor: const Color(0xFF131C31),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
          ),

          // Klasör Şeridi (Tümü, Genel, ARALIK 2026 vb.)
          SizedBox(
            height: 48,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(14, 8, 14, 4),
              children: [
                _folderChip('Tümü', _jobs.length),
                ..._folders.map(
                  (f) => _folderChip(f, _jobs.where((j) => j.folder == f).length),
                ),
                ActionChip(
                  avatar: const Icon(Icons.add, size: 16, color: Colors.amberAccent),
                  label: Text(appSettings.t('ledger_folder'), style: const TextStyle(color: Colors.amberAccent, fontSize: 12)),
                  backgroundColor: const Color(0xFF131C31),
                  onPressed: _openCreateFolderDialog,
                ),
              ],
            ),
          ),

          // Tamamlanan / Devam Eden / Ödenmeyen Hızlı Filtre Şeridi
          SizedBox(
            height: 40,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              children: [
                _statusFilterChip('all', appSettings.t('ledger_all'), Icons.list_alt, Colors.cyanAccent),
                _statusFilterChip('pending', appSettings.t('filter_pending'), Icons.schedule, Colors.amberAccent),
                _statusFilterChip('done', appSettings.t('filter_done'), Icons.check_circle, Colors.greenAccent),
                _statusFilterChip('unpaid', appSettings.t('filter_unpaid'), Icons.priority_high, Colors.orangeAccent),
              ],
            ),
          ),

          Padding(
            padding: const EdgeInsets.fromLTRB(14, 6, 14, 8),
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 10),
              decoration: BoxDecoration(
                color: const Color(0xFF131C31),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: Colors.white12),
              ),
              child: Row(
                children: [
                  _SummaryCol(appSettings.t('ledger_total').toUpperCase(), '${visible.length}', Colors.cyanAccent),
                  _SummaryCol(appSettings.t('ledger_paid').toUpperCase(), '${paidTotal.toStringAsFixed(0)} ${appSettings.currencySymbol}', Colors.greenAccent),
                  _SummaryCol(appSettings.t('ledger_unpaid').toUpperCase(), '${unpaidTotal.toStringAsFixed(0)} ${appSettings.currencySymbol}', Colors.orangeAccent),
                ],
              ),
            ),
          ),

          Expanded(
            child: visible.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(
                        appSettings.t('ledger_empty'),
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: Colors.white54, height: 1.5),
                      ),
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.fromLTRB(14, 0, 14, 86),
                    itemCount: visible.length,
                    itemBuilder: (context, index) {
                      final job = visible[index];
                      final isSelected = _selectedIds.contains(job.id);

                      return Card(
                        color: isSelected ? const Color(0xFF1E3A5F) : const Color(0xFF131C31),
                        margin: const EdgeInsets.only(bottom: 10),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                          side: BorderSide(
                            color: isSelected
                                ? Colors.cyanAccent
                                : (!job.isPaid ? Colors.orangeAccent.withOpacity(0.55) : Colors.white10),
                            width: isSelected ? 1.6 : 1.0,
                          ),
                        ),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(14),
                          onLongPress: () {
                            setState(() {
                              _selectionMode = true;
                              _selectedIds.add(job.id);
                            });
                          },
                          onTap: () {
                            if (_selectionMode) {
                              _toggleSelect(job.id);
                            } else {
                              _openJobFormDialog(existing: job);
                            }
                          },
                          child: Padding(
                            padding: const EdgeInsets.all(12),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    if (_selectionMode)
                                      Checkbox(
                                        value: isSelected,
                                        activeColor: Colors.cyanAccent,
                                        onChanged: (_) => _toggleSelect(job.id),
                                      )
                                    else
                                      // Tek dokunuşla biten iş tiki (✓)
                                      InkWell(
                                        borderRadius: BorderRadius.circular(20),
                                        onTap: () {
                                          setState(() => job.isCompleted = !job.isCompleted);
                                          _persist();
                                        },
                                        child: Padding(
                                          padding: const EdgeInsets.only(right: 8),
                                          child: Icon(
                                            job.isCompleted ? Icons.check_circle : Icons.radio_button_unchecked,
                                            color: job.isCompleted ? Colors.greenAccent : Colors.white38,
                                            size: 24,
                                          ),
                                        ),
                                      ),
                                    Expanded(
                                      child: Text(
                                        job.customerName,
                                        style: TextStyle(
                                          fontWeight: FontWeight.bold,
                                          fontSize: 15.5,
                                          color: Colors.white,
                                          decoration: job.isCompleted ? TextDecoration.lineThrough : null,
                                          decorationColor: Colors.greenAccent,
                                        ),
                                      ),
                                    ),
                                    // Ödeme durumu rozeti (tek dokunuşla değişir)
                                    InkWell(
                                      borderRadius: BorderRadius.circular(8),
                                      onTap: () {
                                        setState(() => job.isPaid = !job.isPaid);
                                        _persist();
                                      },
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                        decoration: BoxDecoration(
                                          color: job.isPaid
                                              ? Colors.green.withOpacity(0.22)
                                              : Colors.redAccent.withOpacity(0.25),
                                          borderRadius: BorderRadius.circular(8),
                                          border: Border.all(
                                            color: job.isPaid ? Colors.greenAccent : Colors.orangeAccent,
                                          ),
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Icon(
                                              job.isPaid ? Icons.check : Icons.priority_high,
                                              size: 13,
                                              color: job.isPaid ? Colors.greenAccent : Colors.orangeAccent,
                                            ),
                                            const SizedBox(width: 3),
                                            Text(
                                              job.isPaid
                                                  ? '${job.priceTl.toStringAsFixed(0)} ${appSettings.currencySymbol}'
                                                  : '${job.priceTl.toStringAsFixed(0)} ${appSettings.currencySymbol} • ${appSettings.t('ledger_unpaid')}',
                                              style: TextStyle(
                                                color: job.isPaid ? Colors.greenAccent : Colors.orangeAccent,
                                                fontWeight: FontWeight.bold,
                                                fontSize: 11.5,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                    if (!_selectionMode)
                                      PopupMenuButton<String>(
                                        color: const Color(0xFF1E293B),
                                        onSelected: (act) {
                                          if (act == 'edit') {
                                            _openJobFormDialog(existing: job);
                                          } else if (act == 'move') {
                                            _openMoveToFolderDialog({job.id});
                                          } else if (act == 'copy') {
                                            Clipboard.setData(ClipboardData(text: job.toWhatsAppSummary(appSettings.currencySymbol)));
                                            ScaffoldMessenger.of(context).showSnackBar(
                                              SnackBar(content: Text(appSettings.t('ledger_copied'))),
                                            );
                                          } else if (act == 'delete') {
                                            _confirmAndDeleteSingle(job);
                                          }
                                        },
                                        itemBuilder: (_) => [
                                          PopupMenuItem(value: 'edit', child: Text(appSettings.t('edit'))),
                                          PopupMenuItem(value: 'move', child: Text(appSettings.t('ledger_move'))),
                                          PopupMenuItem(value: 'copy', child: Text('WhatsApp')),
                                          PopupMenuItem(
                                            value: 'delete',
                                            child: Text(appSettings.t('delete'), style: const TextStyle(color: Colors.redAccent)),
                                          ),
                                        ],
                                      ),
                                  ],
                                ),
                                const SizedBox(height: 5),
                                Wrap(
                                  spacing: 10,
                                  runSpacing: 4,
                                  children: [
                                    Text('📅 ${job.dateStr}', style: const TextStyle(color: Colors.white54, fontSize: 12)),
                                    Text('📁 ${job.folder}', style: const TextStyle(color: Colors.cyanAccent, fontSize: 12)),
                                    if (job.phone.isNotEmpty)
                                      Text('📞 ${job.phone}', style: const TextStyle(color: Colors.white70, fontSize: 12)),
                                  ],
                                ),
                                if (job.address.isNotEmpty)
                                  Padding(
                                    padding: const EdgeInsets.only(top: 4),
                                    child: Text('📍 ${job.address}', style: const TextStyle(color: Colors.white70, fontSize: 12.2)),
                                  ),
                                if (job.note.isNotEmpty)
                                  Padding(
                                    padding: const EdgeInsets.only(top: 6),
                                    child: Container(
                                      width: double.infinity,
                                      padding: const EdgeInsets.all(8),
                                      decoration: BoxDecoration(
                                        color: Colors.black26,
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                      child: Text(
                                        job.note,
                                        style: const TextStyle(color: Colors.white70, fontSize: 12.2, height: 1.35),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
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

  Future<void> _confirmAndDeleteFolder(String folderName) async {
    if (folderName == 'Tümü' || folderName == 'Genel') return;
    final affectedCount = _jobs.where((j) => j.folder == folderName).length;

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF0F172A),
        title: const Row(
          children: [
            Icon(Icons.folder_delete, color: Colors.redAccent),
            SizedBox(width: 8),
            Text('Klasörü Sil'),
          ],
        ),
        content: Text(
          '"$folderName" klasörünü silmek istediğine emin misin?'
          '${affectedCount > 0 ? '\n\nNot: İçindeki $affectedCount müşteri kaydı silinmez, güvenli şekilde "Genel" klasörüne taşınır.' : ''}',
          style: const TextStyle(color: Colors.white70),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Vazgeç')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.redAccent),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Klasörü Sil'),
          ),
        ],
      ),
    );

    if (ok == true) {
      setState(() {
        for (final j in _jobs) {
          if (j.folder == folderName) j.folder = 'Genel';
        }
        _folders.remove(folderName);
        if (_selectedFolder == folderName) _selectedFolder = 'Tümü';
      });
      await _persist();
    }
  }

  Widget _statusFilterChip(String key, String label, IconData icon, Color color) {
    final selected = _statusFilter == key;
    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: FilterChip(
        visualDensity: VisualDensity.compact,
        avatar: Icon(icon, size: 15, color: selected ? Colors.black : color),
        label: Text(
          label,
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w700,
            color: selected ? Colors.black : Colors.white,
          ),
        ),
        selected: selected,
        selectedColor: color,
        backgroundColor: const Color(0xFF131C31),
        showCheckmark: false,
        onSelected: (_) => setState(() => _statusFilter = key),
      ),
    );
  }

  Widget _folderChip(String name, int count) {
    final selected = _selectedFolder == name;
    final canDelete = name != 'Tümü' && name != 'Genel';
    final displayName = name == 'Tümü'
        ? appSettings.t('ledger_all')
        : (name == 'Genel' ? appSettings.t('ledger_general') : name);
    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: InputChip(
        label: Text('$displayName ($count)', style: const TextStyle(fontSize: 12)),
        selected: selected,
        selectedColor: const Color(0xFF0284C7),
        deleteIcon: canDelete ? const Icon(Icons.close, size: 15, color: Colors.white70) : null,
        deleteButtonTooltipMessage: appSettings.t('delete'),
        onDeleted: canDelete ? () => _confirmAndDeleteFolder(name) : null,
        onSelected: (_) {
          setState(() {
            _selectedFolder = name;
            _selectedIds.clear();
            _selectionMode = false;
          });
        },
      ),
    );
  }
}

class _SummaryCol extends StatelessWidget {
  const _SummaryCol(this.label, this.value, this.color);
  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        children: [
          Text(label, style: const TextStyle(color: Colors.white54, fontSize: 10.5)),
          const SizedBox(height: 2),
          Text(value, style: TextStyle(color: color, fontSize: 17, fontWeight: FontWeight.w800)),
        ],
      ),
    );
  }
}
