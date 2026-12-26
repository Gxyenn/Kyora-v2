import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/config.dart';
import '../../data/extra_models.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../kyora_icons.dart';
import '../theme.dart';
import '../widgets/common.dart';

/// Panel Admin / Developer / Owner: transaksi Premium, pengguna, filter kata,
/// dan pengaturan jauh (maintenance, pengumuman, update, push, masukan sistem).
class SystemScreen extends StatefulWidget {
  const SystemScreen({super.key});
  @override
  State<SystemScreen> createState() => _SystemScreenState();
}

class _SystemScreenState extends State<SystemScreen> {
  int _tab = 0;
  bool _loading = true, _busy = false;
  String? _error;
  List<PremiumHistory> _requests = [];
  List<AdminEntry> _admins = [];
  List<BanEntry> _bans = [];
  List<StaffRequest> _staff = [];
  List<InboxItem> _feedback = [];
  Json? _kelola;
  Json? _rawSettings;
  String _statusReq = 'pending';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    final cloud = context.read<AppState>().cloud;
    try {
      final results = await Future.wait([
        cloud.premiumRequests(status: _statusReq),
        cloud.admins(),
        cloud.bans(),
        cloud.staffRequests(),
        cloud.systemFeedback(),
        cloud.remoteSettings(),
        cloud.kelolaPremium(),
      ]);
      if (!mounted) return;
      setState(() {
        _requests = results[0] as List<PremiumHistory>;
        _admins = results[1] as List<AdminEntry>;
        _bans = results[2] as List<BanEntry>;
        _staff = results[3] as List<StaffRequest>;
        _feedback = results[4] as List<InboxItem>;
        _rawSettings = results[5] as Json;
        _kelola = results[6] as Json;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = friendlyError(e);
        _loading = false;
      });
    }
  }

  Future<void> _run(Future<void> Function() aksi) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await aksi();
      await _load();
    } catch (e) {
      if (mounted) message(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<String?> _input({
    required String title,
    required String label,
    String initial = '',
    bool multiline = false,
    TextInputType? keyboard,
  }) async {
    final ctrl = TextEditingController(text: initial);
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        backgroundColor: K.sheetSurface,
        title: Text(title),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          minLines: multiline ? 2 : 1,
          maxLines: multiline ? 5 : 1,
          keyboardType: keyboard,
          decoration: InputDecoration(labelText: label),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(d, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(d, true),
            child: const Text('Simpan'),
          ),
        ],
      ),
    );
    final value = ctrl.text.trim();
    ctrl.dispose();
    return ok == true ? value : null;
  }

  Future<void> _editPaket(Json p) async {
    final id = '${p['id'] ?? ''}';
    final base = await _input(
      title: 'Harga normal ${p['name']}',
      label: 'Harga normal (Rp)',
      initial: '${p['normal_price'] ?? p['price'] ?? ''}',
      keyboard: TextInputType.number,
    );
    if (base == null || !mounted) return;
    final diskon = await _input(
      title: 'Harga diskon ${p['name']}',
      label: 'Kosongkan untuk tanpa diskon (Rp)',
      initial: p['discount_active'] == true ? '${p['price'] ?? ''}' : '',
      keyboard: TextInputType.number,
    );
    if (diskon == null || !mounted) return;
    final bonus = await _input(
      title: 'Bonus Kyrstal ${p['name']}',
      label: 'Bonus Kyrstal',
      initial: '${p['bonus_kyrstal'] ?? 0}',
      keyboard: TextInputType.number,
    );
    if (bonus == null || !mounted) return;
    await _run(() async {
      final cloud = context.read<AppState>().cloud;
      await cloud.simpanKelolaPremium({
        'packages': {
          id: {
            'base_price': int.tryParse(base),
            'price': diskon.isEmpty ? null : int.tryParse(diskon),
            'until': 0,
            'bonus_kyrstal': int.tryParse(bonus),
          },
        },
      });
    });
  }

  Future<void> _editReward() async {
    final reward = objectOf(_kelola?['reward']);
    final k = await _input(
      title: 'Kyrstal per level tonton',
      label: 'Kyrstal per level',
      initial: '${reward['kyrstal_per_level'] ?? 250}',
      keyboard: TextInputType.number,
    );
    if (k == null || !mounted) return;
    final g = await _input(
      title: 'Level pemberi gift per hari',
      label: 'Level per hari',
      initial: '${reward['level_per_hari_gift'] ?? 2}',
      keyboard: TextInputType.number,
    );
    if (g == null || !mounted) return;
    await _run(() async {
      await context.read<AppState>().cloud.simpanKelolaPremium({
        'reward': {
          'kyrstal_per_level': int.tryParse(k) ?? 250,
          'level_per_hari_gift': int.tryParse(g) ?? 2,
        },
      });
    });
  }

  Future<void> _decideRequest(PremiumHistory h, bool setuju) async {
    String alasan = '';
    if (!setuju) {
      final input = await _input(
        title: 'Tolak transaksi ${h.packageName}',
        label: 'Alasan penolakan',
        multiline: true,
      );
      if (input == null || !mounted) return;
      alasan = input;
    }
    await _run(
      () => context.read<AppState>().cloud.premiumPutuskan(
        h.id,
        setuju: setuju,
        alasan: alasan,
      ),
    );
  }

  Future<void> _tambahAdmin() async {
    final email = await _input(
      title: 'Tambah admin',
      label: 'Email atau ID pengguna',
      keyboard: TextInputType.emailAddress,
    );
    if (email == null || !mounted) return;
    final tag = await _input(title: 'Label admin', label: 'Label (opsional)');
    if (tag == null || !mounted) return;
    await _run(() async {
      final res = await context.read<AppState>().cloud.addAdmin(
        email: email,
        tag: tag,
        userId: email.contains('@') ? '' : email,
      );
      if (mounted && res.pesan.isNotEmpty) {
        message(context, AppFailure(res.pesan));
      }
    });
  }

  Future<void> _tambahBan() async {
    final userId = await _input(title: 'Blokir pengguna', label: 'ID pengguna');
    if (userId == null || !mounted) return;
    final reason = await _input(title: 'Alasan blokir', label: 'Alasan');
    if (reason == null || !mounted) return;
    await _run(() async {
      final res = await context.read<AppState>().cloud.banUser(
        userId: userId,
        reason: reason,
      );
      if (mounted && res.pesan.isNotEmpty) {
        message(context, AppFailure(res.pesan));
      }
    });
  }

  Future<void> _mute() async {
    final userId = await _input(
      title: 'Bisukan pengguna',
      label: 'ID pengguna',
    );
    if (userId == null || !mounted) return;
    final durasi = await _input(
      title: 'Durasi bisu',
      label: 'Durasi (jam)',
      initial: '1',
      keyboard: TextInputType.number,
    );
    if (durasi == null || !mounted) return;
    final reason = await _input(
      title: 'Alasan bisu',
      label: 'Alasan (opsional)',
    );
    if (reason == null || !mounted) return;
    await _run(
      () => context.read<AppState>().cloud.muteUser(
        userId: userId,
        duration: int.tryParse(durasi) ?? 1,
        unit: 'jam',
        reason: reason,
      ),
    );
  }

  Future<void> _editFilter() async {
    final filter = objectOf(_rawSettings?['chat_filter']);
    final extra =
        (filter['extra_words'] is List
                ? filter['extra_words'] as List
                : const [])
            .map((e) => '$e')
            .toList();
    final enabled = filter['enabled'] != false;
    final teks = TextEditingController(text: extra.join('\n'));
    var nyala = enabled;
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => StatefulBuilder(
        builder: (context, atur) => AlertDialog(
          backgroundColor: K.sheetSurface,
          title: const Text('Filter kata chat'),
          content: SizedBox(
            width: 360,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Aktifkan filter kata'),
                  value: nyala,
                  onChanged: (v) => atur(() => nyala = v),
                ),
                TextField(
                  controller: teks,
                  minLines: 4,
                  maxLines: 8,
                  decoration: const InputDecoration(
                    labelText: 'Kata tambahan (satu per baris)',
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(d, false),
              child: const Text('Batal'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(d, true),
              child: const Text('Simpan'),
            ),
          ],
        ),
      ),
    );
    final words = teks.text
        .split('\n')
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();
    teks.dispose();
    if (ok != true || !mounted) return;
    await _run(
      () => context.read<AppState>().cloud.putSetting('chat_filter', {
        'enabled': nyala,
        'extra_words': words,
        'disabled_base': filter['disabled_base'] ?? const [],
      }),
    );
  }

  Future<void> _editMaintenance() async {
    final m = objectOf(_rawSettings?['maintenance']);
    var aktif = m['active'] == true;
    final pesan = TextEditingController(text: '${m['message'] ?? ''}');
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => StatefulBuilder(
        builder: (context, atur) => AlertDialog(
          backgroundColor: K.sheetSurface,
          title: const Text('Mode perawatan'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                title: const Text('Aktifkan perawatan'),
                value: aktif,
                onChanged: (v) => atur(() => aktif = v),
              ),
              TextField(
                controller: pesan,
                maxLines: 3,
                decoration: const InputDecoration(labelText: 'Pesan perawatan'),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(d, false),
              child: const Text('Batal'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(d, true),
              child: const Text('Simpan'),
            ),
          ],
        ),
      ),
    );
    final text = pesan.text.trim();
    pesan.dispose();
    if (ok != true || !mounted) return;
    await _run(
      () => context.read<AppState>().cloud.putSetting('maintenance', {
        'active': aktif,
        'message': text,
        'until_ms': 0,
      }),
    );
    if (mounted) await context.read<AppState>().loadRemoteConfig();
  }

  Future<void> _editBroadcast() async {
    final b = objectOf(_rawSettings?['broadcast']);
    var aktif = b['active'] == true || b['enabled'] == true;
    final judul = TextEditingController(text: '${b['title'] ?? ''}');
    final pesan = TextEditingController(
      text: '${b['message'] ?? b['body'] ?? ''}',
    );
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => StatefulBuilder(
        builder: (context, atur) => AlertDialog(
          backgroundColor: K.sheetSurface,
          title: const Text('Pengumuman global'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                title: const Text('Tampilkan pengumuman'),
                value: aktif,
                onChanged: (v) => atur(() => aktif = v),
              ),
              TextField(
                controller: judul,
                decoration: const InputDecoration(labelText: 'Judul'),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: pesan,
                maxLines: 4,
                decoration: const InputDecoration(labelText: 'Isi pengumuman'),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(d, false),
              child: const Text('Batal'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(d, true),
              child: const Text('Simpan'),
            ),
          ],
        ),
      ),
    );
    final j = judul.text.trim();
    final p = pesan.text.trim();
    judul.dispose();
    pesan.dispose();
    if (ok != true || !mounted) return;
    await _run(
      () => context.read<AppState>().cloud.putSetting('broadcast', {
        ...b,
        'active': aktif,
        'id': '${b['id'] ?? DateTime.now().millisecondsSinceEpoch}',
        'title': j,
        'message': p,
      }),
    );
    if (mounted) await context.read<AppState>().loadRemoteConfig();
  }

  @override
  Widget build(BuildContext context) {
    final tabs = ['Premium', 'Pengguna', 'Filter', 'Sistem'];
    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(title: const Text('Panel Admin')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: K.surface,
                borderRadius: BorderRadius.circular(50),
              ),
              child: Row(
                children: [
                  for (var i = 0; i < tabs.length; i++)
                    Expanded(
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => setState(() => _tab = i),
                        child: Container(
                          height: 34,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            gradient: _tab == i ? K.primaryBrush : null,
                            borderRadius: BorderRadius.circular(50),
                          ),
                          child: Text(
                            tabs[i],
                            style: TextStyle(
                              color: _tab == i ? Colors.white : K.muted,
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          Expanded(
            child: _loading
                ? const AnimeListSkeleton(count: 5)
                : _error != null
                ? StatusPanel(title: _error!, onRetry: _load)
                : RefreshIndicator(
                    onRefresh: _load,
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
                      children: [
                        if (_tab == 0) ..._premiumTab(),
                        if (_tab == 1) ..._userTab(),
                        if (_tab == 2) ..._filterTab(),
                        if (_tab == 3) ..._systemTab(),
                      ],
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _section(String title, {Widget? trailing}) => Padding(
    padding: const EdgeInsets.only(top: 14, bottom: 8),
    child: Row(
      children: [
        Expanded(
          child: Text(
            title,
            style: const TextStyle(
              color: K.text,
              fontSize: 14,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
        ?trailing,
      ],
    ),
  );

  Widget _kartu({required Widget child}) => Container(
    margin: const EdgeInsets.only(bottom: 8),
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: K.surface,
      borderRadius: BorderRadius.circular(16),
    ),
    child: child,
  );

  List<Widget> _premiumTab() => [
    _section(
      'Pengajuan Premium',
      trailing: DropdownButton<String>(
        value: _statusReq,
        underline: const SizedBox.shrink(),
        items: const [
          DropdownMenuItem(value: 'pending', child: Text('Menunggu')),
          DropdownMenuItem(value: 'approved', child: Text('Disetujui')),
          DropdownMenuItem(value: 'rejected', child: Text('Ditolak')),
        ],
        onChanged: (v) {
          if (v == null) return;
          setState(() => _statusReq = v);
          _load();
        },
      ),
    ),
    if (_requests.isEmpty)
      const Text(
        'Tidak ada transaksi pada status ini.',
        style: TextStyle(color: K.muted, fontSize: 12),
      ),
    for (final r in _requests)
      _kartu(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    r.packageName,
                    style: const TextStyle(
                      color: K.text,
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                Text(
                  'Rp${r.amount}',
                  style: TextStyle(
                    color: K.accent,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 2),
            Text(
              '${r.id} · ${r.status}',
              style: const TextStyle(color: K.muted, fontSize: 10.5),
            ),
            if (r.rejectionReason.isNotEmpty)
              Text(
                'Alasan: ${r.rejectionReason}',
                style: const TextStyle(color: K.rose, fontSize: 10.5),
              ),
            if (r.status == 'pending')
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: _busy ? null : () => _decideRequest(r, false),
                    child: const Text('Tolak', style: TextStyle(color: K.rose)),
                  ),
                  TextButton(
                    onPressed: _busy ? null : () => _decideRequest(r, true),
                    child: const Text('Setujui'),
                  ),
                ],
              ),
          ],
        ),
      ),
    _section(
      'Kelola paket',
      trailing: TextButton(
        onPressed: _busy ? null : _editReward,
        child: const Text('Hadiah level'),
      ),
    ),
    for (final p in objectsOf(_kelola?['packages']))
      _kartu(
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${p['name']} (${p['id']})',
                    style: const TextStyle(
                      color: K.text,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    'Normal Rp${p['normal_price']} · Jual Rp${p['price']}${p['discount_active'] == true ? ' (diskon ${p['discount_percent']}%)' : ''} · Bonus ${p['bonus_kyrstal']}',
                    style: const TextStyle(color: K.muted, fontSize: 10.5),
                  ),
                ],
              ),
            ),
            IconButton(
              tooltip: 'Ubah paket',
              onPressed: _busy ? null : () => _editPaket(p),
              icon: Icon(KyoraIcons.edit, size: 18, color: K.accent),
            ),
          ],
        ),
      ),
    _section('Cabut Premium'),
    _kartu(
      child: Row(
        children: [
          const Expanded(
            child: Text(
              'Cabut masa Premium pengguna berdasarkan ID pengguna.',
              style: TextStyle(color: K.muted, fontSize: 11.5),
            ),
          ),
          TextButton(
            onPressed: _busy
                ? null
                : () async {
                    final id = await _input(
                      title: 'Cabut Premium',
                      label: 'ID pengguna',
                    );
                    if (id == null || !mounted) return;
                    final alasan = await _input(
                      title: 'Alasan',
                      label: 'Alasan (opsional)',
                    );
                    if (alasan == null || !mounted) return;
                    await _run(
                      () => context.read<AppState>().cloud.premiumRevoke(
                        id,
                        reason: alasan,
                      ),
                    );
                  },
            child: const Text('Cabut'),
          ),
        ],
      ),
    ),
  ];

  List<Widget> _userTab() => [
    _section(
      'Admin & Developer',
      trailing: TextButton.icon(
        onPressed: _busy ? null : _tambahAdmin,
        icon: const Icon(KyoraIcons.plus, size: 15),
        label: const Text('Tambah'),
      ),
    ),
    for (final a in _admins)
      _kartu(
        child: Row(
          children: [
            ClipOval(
              child: Poster(a.avatarUrl, width: 36, height: 36, label: a.name),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    a.name,
                    style: const TextStyle(
                      color: K.text,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    '${a.email}${a.tag.isEmpty ? '' : ' · ${a.tag}'}${a.isOwner ? ' · owner' : ''}${a.isDeveloper ? ' · developer' : ''}',
                    style: const TextStyle(color: K.muted, fontSize: 10.5),
                  ),
                ],
              ),
            ),
            if (!a.isOwner)
              IconButton(
                tooltip: 'Hapus admin',
                onPressed: _busy
                    ? null
                    : () => _run(
                        () =>
                            context.read<AppState>().cloud.removeAdmin(a.email),
                      ),
                icon: const Icon(KyoraIcons.close, size: 17, color: K.rose),
              ),
          ],
        ),
      ),
    _section(
      'Pengguna dibisukan',
      trailing: TextButton.icon(
        onPressed: _busy ? null : _mute,
        icon: const Icon(KyoraIcons.volumeOff, size: 15),
        label: const Text('Bisukan'),
      ),
    ),
    _section(
      'Daftar blokir',
      trailing: TextButton.icon(
        onPressed: _busy ? null : _tambahBan,
        icon: const Icon(KyoraIcons.lock, size: 15),
        label: const Text('Blokir'),
      ),
    ),
    if (_bans.isEmpty)
      const Text(
        'Belum ada pengguna diblokir.',
        style: TextStyle(color: K.muted, fontSize: 12),
      ),
    for (final b in _bans)
      _kartu(
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    b.name,
                    style: const TextStyle(
                      color: K.text,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    '${b.reason.isEmpty ? 'Tanpa alasan' : b.reason} · ${b.untilMs == 0 ? 'permanen' : DateTime.fromMillisecondsSinceEpoch(b.untilMs).toString().substring(0, 16)}',
                    style: const TextStyle(color: K.muted, fontSize: 10.5),
                  ),
                ],
              ),
            ),
            if (b.active)
              TextButton(
                onPressed: _busy
                    ? null
                    : () => _run(
                        () =>
                            context.read<AppState>().cloud.unbanUser(b.userId),
                      ),
                child: const Text('Cabut blokir'),
              ),
          ],
        ),
      ),
    _section('Persetujuan Developer'),
    if (_staff.isEmpty)
      const Text(
        'Tidak ada permintaan menunggu persetujuan.',
        style: TextStyle(color: K.muted, fontSize: 12),
      ),
    for (final s in _staff)
      _kartu(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${s.ringkas} · ${s.targetName}',
              style: const TextStyle(
                color: K.text,
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
              ),
            ),
            Text(
              'Diminta ${s.requestedByName.isEmpty ? s.requestedBy : s.requestedByName} · ${s.status}',
              style: const TextStyle(color: K.muted, fontSize: 10.5),
            ),
            if (s.status == 'pending')
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: _busy
                        ? null
                        : () => _run(
                            () => context
                                .read<AppState>()
                                .cloud
                                .decideStaffRequest(s.id, false),
                          ),
                    child: const Text('Tolak', style: TextStyle(color: K.rose)),
                  ),
                  TextButton(
                    onPressed: _busy
                        ? null
                        : () => _run(
                            () => context
                                .read<AppState>()
                                .cloud
                                .decideStaffRequest(s.id, true),
                          ),
                    child: const Text('Setujui'),
                  ),
                ],
              ),
          ],
        ),
      ),
  ];

  List<Widget> _filterTab() {
    final filter = objectOf(_rawSettings?['chat_filter']);
    final extra =
        (filter['extra_words'] is List
                ? filter['extra_words'] as List
                : const [])
            .map((e) => '$e')
            .toList();
    final base =
        (filter['base_words'] is List ? filter['base_words'] as List : const [])
            .map((e) => '$e')
            .toList();
    return [
      _section(
        'Filter kata chat global',
        trailing: TextButton(
          onPressed: _busy ? null : _editFilter,
          child: const Text('Ubah'),
        ),
      ),
      _kartu(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              filter['enabled'] != false ? 'Filter aktif' : 'Filter dimatikan',
              style: const TextStyle(
                color: K.text,
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Kata tambahan (${extra.length}): ${extra.isEmpty ? '-' : extra.join(', ')}',
              style: const TextStyle(color: K.muted, fontSize: 11),
            ),
            if (base.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                'Kata bawaan server (${base.length}): ${base.take(20).join(', ')}${base.length > 20 ? '…' : ''}',
                style: const TextStyle(color: K.muted, fontSize: 10.5),
              ),
            ],
          ],
        ),
      ),
    ];
  }

  List<Widget> _systemTab() {
    final m = objectOf(_rawSettings?['maintenance']);
    final b = objectOf(_rawSettings?['broadcast']);
    return [
      _section(
        'Mode perawatan',
        trailing: TextButton(
          onPressed: _busy ? null : _editMaintenance,
          child: const Text('Ubah'),
        ),
      ),
      _kartu(
        child: Text(
          '${m['active'] == true ? 'AKTIF' : 'Mati'}${textOf(m['message']).isEmpty ? '' : ' · ${m['message']}'}',
          style: const TextStyle(color: K.text, fontSize: 12),
        ),
      ),
      _section(
        'Pengumuman global',
        trailing: TextButton(
          onPressed: _busy ? null : _editBroadcast,
          child: const Text('Ubah'),
        ),
      ),
      _kartu(
        child: Text(
          '${b['active'] == true || b['enabled'] == true ? 'AKTIF' : 'Mati'} · ${b['title'] ?? '-'} — ${b['message'] ?? b['body'] ?? '-'}',
          style: const TextStyle(color: K.text, fontSize: 12),
        ),
      ),
      _section('Pembaruan aplikasi'),
      _kartu(
        child: Row(
          children: [
            Expanded(
              child: Text(
                'Versi rilis: ${context.watch<AppState>().availableUpdate?.version ?? '-'}',
                style: const TextStyle(color: K.text, fontSize: 12),
              ),
            ),
            TextButton(
              onPressed: _busy
                  ? null
                  : () => _run(() async {
                      final u = await context
                          .read<AppState>()
                          .cloud
                          .refreshUpdate();
                      if (mounted) {
                        message(
                          context,
                          AppFailure(
                            u.url.isEmpty
                                ? 'Belum ada rilis lebih baru.'
                                : 'Rilis terbaru: ${u.version}',
                          ),
                        );
                      }
                    }),
              child: const Text('Periksa'),
            ),
          ],
        ),
      ),
      _section('Notifikasi uji'),
      _kartu(
        child: Row(
          children: [
            const Expanded(
              child: Text(
                'Kirim notifikasi uji ke perangkat terdaftar.',
                style: TextStyle(color: K.muted, fontSize: 11.5),
              ),
            ),
            TextButton(
              onPressed: _busy
                  ? null
                  : () => _run(() async {
                      final n = await context
                          .read<AppState>()
                          .cloud
                          .kirimNotifikasiUji();
                      if (mounted) {
                        message(
                          context,
                          AppFailure('Terkirim ke $n perangkat.'),
                        );
                      }
                    }),
              child: const Text('Kirim'),
            ),
          ],
        ),
      ),
      _section(
        'Masukan sistem',
        trailing: _feedback.isEmpty
            ? null
            : TextButton(
                onPressed: _busy
                    ? null
                    : () => _run(
                        () => context
                            .read<AppState>()
                            .cloud
                            .markSystemFeedbackRead(),
                      ),
                child: const Text('Tandai dibaca'),
              ),
      ),
      if (_feedback.isEmpty)
        const Text(
          'Belum ada masukan masuk.',
          style: TextStyle(color: K.muted, fontSize: 12),
        ),
      for (final f in _feedback)
        _kartu(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${f.fromName}${f.isRead ? '' : ' · baru'}',
                style: const TextStyle(
                  color: K.text,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                f.body,
                style: const TextStyle(
                  color: K.muted,
                  fontSize: 11.5,
                  height: 1.4,
                ),
              ),
            ],
          ),
        ),
    ];
  }
}
