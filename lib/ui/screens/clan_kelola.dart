import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/config.dart';
import '../../data/clan.dart';
import '../../data/lencana_pengguna.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../theme.dart';
import '../widgets/clan_ui.dart';
import 'clan_badge_screen.dart';
import '../kyora_icons.dart';
import '../widgets/kyora_komponen.dart';

String _relatif(String iso) {
  final t = DateTime.tryParse(iso)?.toLocal();
  if (t == null) return iso;
  final d = DateTime.now().difference(t);
  if (d.inMinutes < 1) return 'baru saja';
  if (d.inHours < 1) return '${d.inMinutes} menit lalu';
  if (d.inDays < 1) return '${d.inHours} jam lalu';
  return '${d.inDays} hari lalu';
}

const _peringkat = {
  'leader': 50,
  'vice': 40,
  'admiral': 30,
  'officer': 20,
  'member': 10,
};
const _labelRole = {
  'leader': 'Leader',
  'vice': 'Vice Leader',
  'admiral': 'Admiral',
  'officer': 'Officer',
  'member': 'Member',
};

/// Bagian pengelolaan dari `ClanKelola.kt`: profil, syarat gabung, target,
/// role, slot, blacklist, pindah pemilik, dan hapus clan.
class ClanKelola extends StatefulWidget {
  const ClanKelola({
    super.key,
    required this.clanId,
    required this.view,
    required this.tab,
  });

  /// 0 Profil, 1 Anggota, 2 Upgrade, 3 Lainnya.
  final int tab;
  final String clanId;
  final ClanView view;

  @override
  State<ClanKelola> createState() => _ClanKelolaState();
}

class _ClanKelolaState extends State<ClanKelola> {
  Json _clan = {}, _config = {};
  int _slot = 1;
  final _isiSlot = TextEditingController(text: '1');
  List<ClanMember> _anggota = [];
  List<Json> _blacklist = [];
  List<ClanGachaItem> _koleksi = [];
  final _cariHitam = TextEditingController();
  List<Json> _hasilHitam = [];
  bool _mencariHitam = false;
  bool _pemilik = false, _sibuk = false, _memuat = true;

  // Form profil/identitas (cerminan KelolaProfil Kotlin).
  final _nama = TextEditingController();
  final _tag = TextEditingController();
  final _desc = TextEditingController();
  String _namaAwal = '', _tagAwal = '', _descAwal = '';
  ClanIdentityCheck? _cek;
  List<ClanIdentityReview> _reviews = [];
  List<ClanActivity> _aktivitas = [];
  Timer? _cekTimer;
  bool _menyimpan = false;

  @override
  void dispose() {
    _cekTimer?.cancel();
    _nama.dispose();
    _tag.dispose();
    _desc.dispose();
    _cariHitam.dispose();
    _isiSlot.dispose();
    super.dispose();
  }

  bool _boleh(String izin) => widget.view.permissions.contains(izin);
  String get _id => widget.clanId;

  @override
  void initState() {
    super.initState();
    _muat();
  }

  void _pesan(String teks) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(teks)));
  }

  Future<Json> _panggil(String method, String path, [Json? body]) async =>
      objectOf(
        (await context.read<AppState>().cloud.call(
          method,
          path,
          body: body,
        ))['data'],
      );

  Future<void> _muat() async {
    final cloud = context.read<AppState>().cloud;
    try {
      final me = await _panggil('GET', '/clan/me');
      final anggota = <ClanMember>[];
      var kursor = '';
      do {
        final hal = await cloud.clanMembers(_id, cursor: kursor);
        anggota.addAll(hal.items);
        kursor = hal.nextCursor;
      } while (kursor.isNotEmpty && mounted);
      if (!mounted) return;
      final blacklist = _boleh('kick_member')
          ? objectsOf((await _panggil('GET', '/clan/$_id/blacklist'))['items'])
          : <Json>[];
      var koleksi = <ClanGachaItem>[];
      try {
        koleksi = (await cloud.clanGacha(
          _id,
        )).items.where((i) => i.owned).toList();
      } catch (_) {
        // Koleksi opsional; bagian lain tetap tampil.
      }
      var config = <String, dynamic>{};
      if (_boleh('manage_wallet')) {
        try {
          config = await _panggil('GET', '/clan/config');
        } catch (_) {
          // Pakai harga bawaan.
        }
      }
      var reviews = <ClanIdentityReview>[];
      if (_boleh('edit_clan')) {
        try {
          reviews = await cloud.clanIdentityReviews(_id);
        } catch (_) {
          // Riwayat opsional; form tetap tampil.
        }
      }
      var aktivitas = <ClanActivity>[];
      try {
        aktivitas = await cloud.clanActivity(_id);
      } catch (_) {
        // Aktivitas opsional; bagian lain tetap tampil.
      }
      if (!mounted) return;
      setState(() {
        _config = config;
        _koleksi = koleksi;
        _clan = objectOf(me['clan']);
        _pemilik = objectOf(me['membership'])['is_owner'] == true;
        _anggota = anggota;
        _blacklist = blacklist.toList();
        _reviews = reviews;
        _aktivitas = aktivitas;
        _memuat = false;
        _sinkronProfil();
      });
    } catch (e) {
      _pesan(e is AppFailure ? e.message : 'Data clan gagal dimuat.');
      if (mounted) setState(() => _memuat = false);
    }
  }

  Future<bool> _kirim(String method, String path, [Json? body]) async {
    if (_sibuk) return false;
    setState(() => _sibuk = true);
    var berhasil = false;
    try {
      await _panggil(method, path, body);
      berhasil = true;
      _pesan('Tersimpan.');
    } catch (e) {
      _pesan(e is AppFailure ? e.message : 'Belum bisa memproses. Coba lagi.');
    }
    if (mounted) setState(() => _sibuk = false);
    return berhasil;
  }

  /// PATCH profil tanpa nama/tag (deskripsi/cara bergabung/level minimal).
  /// Nama/tag wajib lewat jalur identitas berbayar [_simpanProfil].
  Future<void> _simpan({
    String? description,
    String? membershipType,
    int? minLevel,
  }) async {
    if (_sibuk) return;
    setState(() => _sibuk = true);
    var berhasil = false;
    try {
      await context.read<AppState>().cloud.updateClanProfile(
        _id,
        description: description,
        membershipType: membershipType,
        minLevel: minLevel,
      );
      berhasil = true;
      _pesan('Tersimpan.');
    } catch (e) {
      _pesan(e is AppFailure ? e.message : 'Belum bisa memproses. Coba lagi.');
    }
    if (mounted) setState(() => _sibuk = false);
    if (berhasil) await _muat();
  }

  Future<void> _aksi(String path, [Json? body]) async {
    if (await _kirim('POST', '/clan/$_id/$path', body)) await _muat();
  }

  // --- Identitas clan (KelolaProfil Kotlin) ---

  String get _namaClan => textOf(_clan['name'], widget.view.clan.name);
  String get _tagClan => textOf(_clan['tag'], widget.view.clan.tag);
  String get _descClan =>
      textOf(_clan['description'], widget.view.clan.description);

  int get _cooldownNama => sisaHariCooldown(
    _clan.containsKey('name_cooldown_until')
        ? textOf(_clan['name_cooldown_until'])
        : widget.view.clan.nameCooldownUntil,
  );
  int get _cooldownTag => sisaHariCooldown(
    _clan.containsKey('tag_cooldown_until')
        ? textOf(_clan['tag_cooldown_until'])
        : widget.view.clan.tagCooldownUntil,
  );

  bool get _ubahNama => _nama.text.trim() != _namaClan;
  bool get _ubahTag => _tag.text.trim().toUpperCase() != _tagClan;
  bool get _ubahDesc => _desc.text.trim() != _descClan.trim();
  bool get _berbayar => _ubahNama || _ubahTag;

  String? get _masalah => masalahIdentitasClan(
    ubahNama: _ubahNama,
    ubahTag: _ubahTag,
    cooldownNama: _cooldownNama,
    cooldownTag: _cooldownTag,
    cek: _cek,
  );

  /// Isi form dari data clan; ketikan yang belum disimpan tidak ditimpa.
  void _sinkronProfil() {
    void isi(TextEditingController c, String awal, String baru) {
      if (c.text == awal) c.text = baru;
    }

    isi(_nama, _namaAwal, _namaClan);
    isi(_tag, _tagAwal, _tagClan);
    isi(_desc, _descAwal, _descClan);
    _namaAwal = _namaClan;
    _tagAwal = _tagClan;
    _descAwal = _descClan;
  }

  /// Cek ketersediaan live dengan debounce 450 ms, persis Kotlin.
  void _jadwalCek() {
    _cekTimer?.cancel();
    if (!_ubahNama && !_ubahTag) {
      if (_cek != null) setState(() => _cek = null);
      return;
    }
    final nama = _ubahNama ? _nama.text.trim() : '';
    final tag = _ubahTag ? _tag.text.trim() : '';
    _cekTimer = Timer(const Duration(milliseconds: 450), () async {
      try {
        final hasil = await context.read<AppState>().cloud.checkClanIdentity(
          clanId: _id,
          name: nama,
          tag: tag,
        );
        // Abaikan hasil basi bila isian sudah berubah lagi.
        if (!mounted ||
            nama != (_ubahNama ? _nama.text.trim() : '') ||
            tag != (_ubahTag ? _tag.text.trim() : '')) {
          return;
        }
        setState(() => _cek = hasil);
      } catch (_) {
        // Cek gagal tidak memblokir; server tetap memvalidasi saat simpan.
      }
    });
  }

  /// Simpan profil: identitas berbayar dulu, deskripsi gratis sesudahnya.
  Future<void> _simpanProfil() async {
    final cloud = context.read<AppState>().cloud;
    final namaBaru = _ubahNama ? _nama.text.trim() : null;
    final tagBaru = _ubahTag ? _tag.text.trim().toUpperCase() : null;
    final descBaru = _ubahDesc ? _desc.text.trim() : null;
    setState(() => _menyimpan = true);
    var identitasBerubah = false;
    var gagal = false;
    if (namaBaru != null || tagBaru != null) {
      try {
        await cloud.changeClanIdentity(_id, name: namaBaru, tag: tagBaru);
        identitasBerubah = true;
      } catch (e) {
        _pesan(e is AppFailure ? e.message : 'Gagal');
        gagal = true;
      }
    }
    if (!gagal && descBaru != null) {
      try {
        await cloud.updateClanProfile(_id, description: descBaru);
      } catch (e) {
        _pesan(e is AppFailure ? e.message : 'Gagal menyimpan');
        gagal = true;
      }
    }
    if (!gagal) _pesan('Profil clan diperbarui');
    if (mounted) setState(() => _menyimpan = false);
    if (!gagal || identitasBerubah) {
      // Paksa form mengikuti nilai baru dari server.
      _namaAwal = _nama.text;
      _tagAwal = _tag.text;
      _descAwal = _desc.text;
      _cek = null;
      await _muat();
    }
  }

  Future<void> _cariBlacklist() async {
    final kata = _cariHitam.text.trim();
    if (kata.length < 2 || _mencariHitam) {
      if (kata.length < 2) {
        setState(() => _hasilHitam = []);
      }
      return;
    }
    setState(() => _mencariHitam = true);
    try {
      final data = objectOf(
        (await context.read<AppState>().cloud.call(
          'GET',
          '/clan/$_id/blacklist/search',
          query: {'q': kata},
        ))['data'],
      );
      if (mounted) {
        setState(() => _hasilHitam = objectsOf(data['items']));
      }
    } catch (e) {
      _pesan(e is AppFailure ? e.message : 'Pencarian gagal.');
    } finally {
      if (mounted) setState(() => _mencariHitam = false);
    }
  }

  Future<void> _blacklistPengguna(Json u) async {
    final id = textOf(u['user_id']);
    if (id.isEmpty) return;
    if (!await _yakin('Blacklist ${textOf(u['name'], 'pengguna ini')}?')) {
      return;
    }
    if (await _kirim('POST', '/clan/$_id/blacklist', {
      'user_id': id,
      'reason': '',
    })) {
      await _muat();
      await _cariBlacklist();
    }
  }

  Future<bool> _yakin(
    String judul, {
    String? teks,
    String labelYa = 'Ya',
  }) async =>
      await showKyoraDialog<bool>(
        context,
        judul: judul,
        isi: teks,
        labelKonfirmasi: labelYa,
      ) ??
      false;

  Future<String?> _isian(String judul, String awal, int maks) {
    var teks = awal;
    return showKyoraDialog<String>(
      context,
      judul: judul,
      anak: TextFormField(
        initialValue: awal,
        maxLength: maks,
        autofocus: true,
        onChanged: (v) => teks = v,
      ),
      labelKonfirmasi: 'Simpan',
      onKonfirmasi: () => Navigator.pop(context, teks.trim()),
    );
  }

  Widget _baris(
    String judul,
    String nilai,
    VoidCallback onTap, [
    IconData ikon = KyoraIcons.edit,
  ]) => ListTile(
    contentPadding: EdgeInsets.zero,
    leading: Icon(ikon, size: 20, color: K.accent),
    title: Text(judul, style: const TextStyle(fontSize: 13.5)),
    subtitle: Text(
      nilai,
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      style: const TextStyle(color: K.muted, fontSize: 12),
    ),
    trailing: const Icon(KyoraIcons.chevronRight, color: K.muted),
    onTap: _sibuk ? null : onTap,
  );

  Widget _angka(
    String judul,
    int nilai,
    int langkah,
    int min,
    int maks,
    ValueChanged<int> ubah,
  ) => Row(
    children: [
      Expanded(child: Text('$judul: $nilai')),
      IconButton(
        tooltip: 'Kurangi',
        icon: const Icon(Icons.remove_rounded),
        onPressed: _sibuk || nilai <= min
            ? null
            : () => ubah((nilai - langkah).clamp(min, maks)),
      ),
      IconButton(
        tooltip: 'Tambah',
        icon: const Icon(KyoraIcons.plus),
        onPressed: _sibuk || nilai >= maks
            ? null
            : () => ubah((nilai + langkah).clamp(min, maks)),
      ),
    ],
  );

  Future<void> _ketikLevel(int awal) async {
    final v = int.tryParse(
      await _isian('Level akun minimal', '$awal', 5) ?? '',
    );
    if (v == null || v == awal) return;
    if (v < 1 || v > 99995) return _pesan('Isi level 1 sampai 99.995.');
    await _simpan(minLevel: v);
  }

  void _aturSlot(int n, int sisa) {
    final v = n.clamp(1, sisa);
    _isiSlot.value = TextEditingValue(
      text: '$v',
      selection: TextSelection.collapsed(offset: '$v'.length),
    );
    setState(() => _slot = v);
  }

  Widget _beliSlot() {
    final harga = intOf(_config['member_slot_price'], 5000);
    final batas = intOf(_config['member_slot_max_extra'], 1000);
    final sisa = batas - intOf(_clan['extra_member_slots']);
    if (sisa <= 0) return const Text('Batas slot tambahan sudah tercapai.');
    final jumlah = _slot.clamp(1, sisa);
    final total = ribuan(harga * jumlah);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: _isiSlot,
          keyboardType: TextInputType.number,
          decoration: InputDecoration(
            labelText: 'Jumlah slot (maks ${ribuan(sisa)})',
          ),
          onChanged: (t) {
            final n = int.tryParse(t) ?? 0;
            if (n > sisa) {
              _aturSlot(sisa, sisa);
            } else {
              setState(() => _slot = n);
            }
          },
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          children: [
            for (final n in [1, 5, 10, 50, 100])
              if (n <= sisa)
                ActionChip(
                  label: Text('$n'),
                  onPressed: () => _aturSlot(n, sisa),
                ),
          ],
        ),
        const SizedBox(height: 10),
        FilledButton(
          onPressed: _sibuk || _slot < 1
              ? null
              : () async {
                  if (await _yakin(
                    'Beli $jumlah slot seharga $total Kyrstal?',
                  )) {
                    await _aksi('member-slots', {'amount': jumlah});
                  }
                },
          child: Text('Beli $jumlah slot · $total Kyrstal'),
        ),
      ],
    );
  }

  InputDecoration _kolom(String label) => InputDecoration(
    labelText: label,
    border: OutlineInputBorder(borderRadius: BorderRadius.circular(18)),
    enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(18)),
    focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(18)),
  );

  /// Satu form nama/tag/deskripsi persis `KelolaProfil` Kotlin: ganti
  /// nama/tag 10.000 Kyr dari kas clan, deskripsi gratis.
  Widget _formProfil() {
    final masalah = _masalah;
    final adaPerubahan = _berbayar || _ubahDesc;
    final bisaSimpan = adaPerubahan && masalah == null && !_menyimpan;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            PlatClan(
              tag: _tagClan,
              emblem: textOf(
                _clan['equipped_emblem_icon'],
                widget.view.clan.emblem,
              ),
              warna: warnaHexClan(
                textOf(_clan['equipped_color_hex'], widget.view.clan.warnaHex),
              ),
              warnaHex: textOf(
                _clan['equipped_color_hex'],
                widget.view.clan.warnaHex,
              ),
              tier: kodeTierClanDariLevel(widget.view.clan.levelBadge),
              level: intOf(_clan['level'], widget.view.clan.level),
              tinggi: 60,
            ),
            const SizedBox(width: 12),
            const Text(
              'Profil Clan',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: TextField(
                controller: _nama,
                maxLines: 1,
                inputFormatters: [LengthLimitingTextInputFormatter(24)],
                decoration: _kolom('Nama (3–24)'),
                onChanged: (_) {
                  setState(() {});
                  _jadwalCek();
                },
              ),
            ),
            const SizedBox(width: 10),
            SizedBox(
              width: 104,
              child: TextField(
                controller: _tag,
                maxLines: 1,
                inputFormatters: [
                  LengthLimitingTextInputFormatter(5),
                  TextInputFormatter.withFunction(
                    (_, baru) => baru.copyWith(text: baru.text.toUpperCase()),
                  ),
                ],
                decoration: _kolom('Tag'),
                onChanged: (_) {
                  setState(() {});
                  _jadwalCek();
                },
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _desc,
          inputFormatters: [LengthLimitingTextInputFormatter(300)],
          decoration: _kolom('Deskripsi (maks 300)'),
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 10),
        // Satu baris umpan balik: masalah (merah) kalau ada, kalau tidak,
        // biaya (abu-abu) saat nama/tag diubah. Cooldown sisi yang tidak
        // diubah tetap ditampilkan terpisah.
        if (!_ubahNama && _cooldownNama > 0)
          Text(
            'Nama bisa diganti lagi $_cooldownNama hari lagi.',
            style: const TextStyle(color: K.destructive, fontSize: 12.5),
          ),
        if (!_ubahTag && _cooldownTag > 0)
          Text(
            'Tag bisa diganti lagi $_cooldownTag hari lagi.',
            style: const TextStyle(color: K.destructive, fontSize: 12.5),
          ),
        if (masalah != null)
          Text(
            masalah,
            style: const TextStyle(color: K.destructive, fontSize: 12.5),
          )
        else if (_berbayar)
          const Text(
            'Ganti nama/tag: 10.000 Kyr dari kas clan.',
            style: TextStyle(color: K.muted, fontSize: 12.5),
          ),
        const SizedBox(height: 10),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: bisaSimpan ? K.action : K.kartuTipis,
            foregroundColor: bisaSimpan ? Colors.white : K.muted,
          ),
          onPressed: !bisaSimpan
              ? null
              : () async {
                  if (_berbayar &&
                      !await _yakin(
                        'Ganti ${_ubahNama && _ubahTag
                            ? 'nama & tag'
                            : _ubahNama
                            ? 'nama'
                            : 'tag'} clan?',
                        teks: '10.000 Kyr akan diambil dari kas clan.',
                        labelYa: 'Bayar 10.000 Kyr',
                      )) {
                    return;
                  }
                  await _simpanProfil();
                },
          child: Text(
            _menyimpan
                ? 'Menyimpan...'
                : _berbayar
                ? 'Simpan · 10.000 Kyr'
                : 'Simpan',
          ),
        ),
        if (_reviews.isNotEmpty) ...[
          const SizedBox(height: 14),
          const Text(
            'Riwayat Ganti Nama/Tag',
            style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 10),
          for (final r in _reviews.take(5))
            Container(
              width: double.infinity,
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: K.kartuTipis,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${r.kind == 'name' ? 'Nama' : 'Tag'}: ${r.oldValue} → ${r.newValue}',
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Text(
                    '${r.status} · ${r.costKyrstal} Kyr · ${_relatif(r.createdAt)}',
                    style: const TextStyle(color: K.muted, fontSize: 12),
                  ),
                ],
              ),
            ),
        ],
      ],
    );
  }

  /// Sheet Info Role persis `ClanRoleInfoSheet` Kotlin: role sendiri di atas.
  void _infoRole() {
    const daftar = [
      (
        'leader',
        'Pemimpin clan. Ada 2 slot Leader: 1 Pemilik dan 1 Leader tambahan yang diangkat Pemilik.',
        'Kontrol penuh: kelola identitas & pengaturan clan, atur semua role di bawahnya, review request join, undang, pengumuman, moderasi chat, kelola kas (gacha & beli slot anggota), jalankan nobar, dan kick anggota. Khusus Pemilik: angkat/turunkan Leader tambahan, pindah Pemilik, dan hapus clan.',
        Color(0xFFF5C451),
      ),
      (
        'vice',
        'Tangan kanan Leader. Menjaga clan tetap jalan meskipun Leader lagi sibuk.',
        'Ubah identitas clan, atur Admiral/Officer/Member, review request join, undang, pengumuman (boleh disematkan), moderasi chat, kick role di bawahnya, tarik gacha & pasang emblem, dan bantu buka nobar.',
        Color(0xFF7C6CF0),
      ),
      (
        'admiral',
        'Pengurus senior yang ikut mengawasi ritme member dan aktivitas clan.',
        'Atur Officer dan Member, review request join, undang, pengumuman (boleh disematkan), moderasi chat, kick role di bawahnya, plus kontrol penuh saat nobar berjalan.',
        Color(0xFFFB923C),
      ),
      (
        'officer',
        'Pengurus harian. Menyambut member baru dan menjaga suasana chat & event tetap hidup.',
        'Review request join, undang, pasang pengumuman, moderasi chat, kick Member, dan mulai / kontrol nobar. Belum bisa mengatur role.',
        Color(0xFF38BDF8),
      ),
      (
        'member',
        'Anggota utama clan. Fokus ikut aktivitas, donate, dan naik XP bareng.',
        'Donate ke treasury, klaim daily clan, gabung Nobar & Clan Chat, ikut nobar, dan bantu kontribusi clan naik level.',
        Color(0xFF94A3B8),
      ),
    ];
    final saya = widget.view.role.isEmpty ? 'member' : widget.view.role;
    final milik = daftar.firstWhere(
      (r) => r.$1 == saya,
      orElse: () => daftar.last,
    );
    Widget label(String teks) => Text(
      teks,
      style: const TextStyle(
        color: K.muted,
        fontSize: 11.5,
        fontWeight: FontWeight.w900,
        letterSpacing: 1,
      ),
    );
    Widget kartu((String, String, String, Color) info, bool utama) => Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            info.$4.withValues(alpha: utama ? 0.28 : 0.16),
            info.$4.withValues(alpha: utama ? 0.10 : 0.05),
          ],
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  _labelRole[info.$1] ?? 'Member',
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              if (info.$1 == 'leader')
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: info.$4,
                    borderRadius: BorderRadius.circular(50),
                  ),
                  child: const Text(
                    '2 slot Leader',
                    style: TextStyle(
                      color: Color(0xFF241A00),
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            info.$2,
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              height: 20 / 14,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            info.$3,
            style: const TextStyle(
              color: K.muted,
              fontSize: 13,
              height: 19 / 13,
            ),
          ),
        ],
      ),
    );
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: K.sheetSurface,
      builder: (c) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(c).size.height * 0.9,
          ),
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
            children: [
              const Text(
                'Role Clan',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
              ),
              const Text(
                'Pembagian peran untuk bantu mengelola clan.',
                style: TextStyle(color: K.muted, fontSize: 13),
              ),
              const SizedBox(height: 12),
              label('ROLE DIPILIH'),
              const SizedBox(height: 12),
              kartu(milik, true),
              const SizedBox(height: 12),
              label('URUTAN ROLE LAINNYA'),
              for (final r in daftar.where((r) => r.$1 != milik.$1)) ...[
                const SizedBox(height: 12),
                kartu(r, false),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _seksi(
    String judul,
    String keterangan,
    IconData ikon,
    List<Widget> isi, {
    Color? warna,
  }) => KartuClan(
    key: ValueKey(judul),
    padding: 4,
    child: Material(
      type: MaterialType.transparency,
      child: ExpansionTile(
        shape: const Border(),
        collapsedShape: const Border(),
        tilePadding: const EdgeInsets.symmetric(horizontal: 10),
        childrenPadding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
        leading: IkonClan(ikon, warna: warna),
        title: Text(judul, style: const TextStyle(fontWeight: FontWeight.w800)),
        subtitle: Text(
          keterangan,
          style: const TextStyle(color: K.muted, fontSize: 11.5),
        ),
        children: isi,
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    if (_memuat) return const LinearProgressIndicator();
    final role = widget.view.role;
    final rankSaya = _peringkat[role] ?? 0;
    final saya = context.read<AppState>().user?.id;
    final bisaDiberi = [
      for (final r in ['member', 'officer', 'admiral', 'vice'])
        if (rankSaya > _peringkat[r]!) r,
      if (_pemilik && role == 'leader') 'leader',
    ];
    final diatur = _anggota.where(
      (m) =>
          m.userId != saya &&
          (rankSaya > (_peringkat[m.role] ?? 0) ||
              (_pemilik && m.role == 'leader')),
    );
    return Column(
      children: [
        if (widget.tab == 2 &&
            !_boleh('manage_wallet') &&
            !_boleh('edit_settings'))
          const Text('Kamu belum punya izin upgrade clan.'),
        // Badge & Aktivitas tampil ke semua anggota (tab Kotlin Badge/Aktivitas).
        if (widget.tab == 0)
          _seksi(
            'Badge',
            'Style badge clan saat ini',
            Icons.workspace_premium_rounded,
            [
              Row(
                children: [
                  PlatClan(
                    tag: _tagClan,
                    emblem: textOf(
                      _clan['equipped_emblem_icon'],
                      widget.view.clan.emblem,
                    ),
                    warna: warnaHexClan(
                      textOf(
                        _clan['equipped_color_hex'],
                        widget.view.clan.warnaHex,
                      ),
                    ),
                    warnaHex: textOf(
                      _clan['equipped_color_hex'],
                      widget.view.clan.warnaHex,
                    ),
                    tier: kodeTierClanDariLevel(widget.view.clan.levelBadge),
                    level: intOf(_clan['level'], widget.view.clan.level),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'Clan Lv.${intOf(_clan['level'], widget.view.clan.level)}',
                      style: const TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ),
              _baris(
                'Lihat semua style badge',
                'Baru tiap 50 level',
                () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => ClanBadgeScreen(
                      level: widget.view.clan.levelBadge,
                      tag: _tagClan,
                      emblem: textOf(
                        _clan['equipped_emblem_icon'],
                        widget.view.clan.emblem,
                      ),
                      warnaHex: textOf(
                        _clan['equipped_color_hex'],
                        widget.view.clan.warnaHex,
                      ),
                    ),
                  ),
                ),
                Icons.style_rounded,
              ),
              if (_clan['unlock_all'] == true &&
                  const ['leader', 'vice'].contains(role)) ...[
                const Text(
                  'Pilih tampilan badge',
                  style: TextStyle(color: K.muted, fontSize: 12.5),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  children: [
                    for (var lv = 0; lv < 1000; lv += 50)
                      ActionChip(
                        label: Text('Lv.${lv == 0 ? 1 : lv}'),
                        onPressed: _sibuk
                            ? null
                            : () => _aksi('badge-display', {
                                'level': lv == 0 ? 1 : lv,
                              }),
                      ),
                    ActionChip(
                      label: const Text('Level asli'),
                      onPressed: _sibuk
                          ? null
                          : () => _aksi('badge-display', {'level': null}),
                    ),
                  ],
                ),
              ],
            ],
          ),
        if (widget.tab == 0)
          _seksi('Aktivitas', 'Riwayat aktivitas clan', KyoraIcons.history, [
            if (_aktivitas.isEmpty)
              const Text('Belum ada aktivitas.')
            else
              for (final a in _aktivitas)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(a.summary, style: const TextStyle(fontSize: 13)),
                  subtitle: Text(
                    '${a.actorName.isEmpty ? 'Sistem' : a.actorName} · ${_relatif(a.createdAt)}',
                    style: const TextStyle(color: K.muted, fontSize: 12),
                  ),
                ),
          ]),
        if (widget.tab == 0 && _boleh('edit_clan'))
          _seksi(
            'Profil clan',
            'Nama, tag, deskripsi, level minimal',
            Icons.shield_rounded,
            [
              _formProfil(),
              const SizedBox(height: 10),
              _angka(
                'Level akun minimal',
                intOf(_clan['min_level']).clamp(1, 99995),
                5,
                1,
                99995,
                (v) => _simpan(minLevel: v),
              ),
              _baris(
                'Ketik level minimal',
                'Isi angka langsung',
                () => _ketikLevel(intOf(_clan['min_level'], 1)),
              ),
            ],
          ),
        if (widget.tab == 0 && _boleh('edit_settings'))
          _seksi(
            'Cara bergabung',
            'Terbuka, persetujuan, atau undangan',
            Icons.login_rounded,
            [
              for (final o in const [
                ('public', 'Terbuka', 'Langsung gabung'),
                ('approval', 'Persetujuan', 'Pengurus menyetujui'),
                ('invite_only', 'Undangan', 'Hanya lewat undangan'),
              ])
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(o.$2),
                  subtitle: Text(o.$3),
                  trailing: textOf(_clan['membership_type']) == o.$1
                      ? Icon(Icons.check_rounded, color: K.accent)
                      : null,
                  onTap: _sibuk ? null : () => _simpan(membershipType: o.$1),
                ),
            ],
          ),
        // Koleksi emblem/warna terlihat semua anggota; memasang hanya
        // Leader/Vice (KelolaEmblemWarna Kotlin).
        if (widget.tab == 0)
          _seksi(
            'Emblem & warna',
            'Hasil gacha, berlaku se-clan',
            Icons.palette_rounded,
            [
              if (_koleksi.isEmpty) const Text('Belum punya item dari gacha.'),
              for (final i in _koleksi)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: CircleAvatar(
                    radius: 14,
                    backgroundColor: warnaHexClan(i.colorHex),
                  ),
                  title: Text(i.name),
                  subtitle: Text(
                    '${i.kind == 'warna' ? 'Warna' : 'Emblem'} · ${i.rarity}',
                  ),
                  trailing: i.equipped
                      ? Icon(KyoraIcons.checkCircle, color: K.accent)
                      : null,
                  onTap:
                      _sibuk ||
                          i.equipped ||
                          !const ['leader', 'vice'].contains(role)
                      ? null
                      : () => _aksi('gacha/equip', {'item_id': i.id}),
                ),
              if (!const ['leader', 'vice'].contains(role))
                const Text(
                  'Hanya Leader atau Vice Leader yang bisa memasang.',
                  style: TextStyle(color: K.muted, fontSize: 12),
                ),
            ],
          ),
        if (widget.tab == 2 && _boleh('edit_settings'))
          _seksi('Target donasi', '0% berarti dimatikan', Icons.flag_rounded, [
            _angka(
              'Persen klaim harian',
              intOf(_clan['daily_target_pct']).clamp(0, 100),
              10,
              0,
              100,
              (v) => _aksi('daily-target', {'pct': v}),
            ),
          ]),
        if (widget.tab == 2 && _boleh('manage_wallet'))
          _seksi(
            'Slot anggota',
            'Tambah kapasitas dari kas clan',
            Icons.group_add_rounded,
            [_beliSlot()],
          ),
        if (widget.tab == 1 && _boleh('change_role'))
          _seksi(
            'Role anggota',
            'Atur jabatan anggota',
            Icons.workspace_premium_rounded,
            [
              if (diatur.isEmpty)
                const Text('Belum ada anggota yang bisa diatur.'),
              for (final m in diatur)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(m.name),
                  subtitle: Text(_labelRole[m.role] ?? 'Member'),
                  trailing: PopupMenuButton<String>(
                    tooltip: 'Ganti role',
                    enabled: !_sibuk,
                    onSelected: (r) => _aksi(
                      'members/${Uri.encodeComponent(m.userId)}/role',
                      {'role': r},
                    ),
                    itemBuilder: (_) => [
                      for (final r in bisaDiberi)
                        PopupMenuItem(value: r, child: Text(_labelRole[r]!)),
                    ],
                  ),
                ),
            ],
          ),
        if (widget.tab == 1 && _boleh('kick_member'))
          _seksi(
            'Blacklist',
            'Pengguna yang diblokir dari clan',
            Icons.block_rounded,
            [
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _cariHitam,
                      textInputAction: TextInputAction.search,
                      onSubmitted: (_) => _cariBlacklist(),
                      decoration: const InputDecoration(
                        hintText: 'Cari nama atau @username',
                        isDense: true,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  TextButton(
                    onPressed: _mencariHitam ? null : _cariBlacklist,
                    child: _mencariHitam
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Text('Cari'),
                  ),
                ],
              ),
              if (_hasilHitam.isNotEmpty) ...[
                const SizedBox(height: 8),
                const Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'Hasil pencarian',
                    style: TextStyle(
                      color: K.muted,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                for (final u in _hasilHitam)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(textOf(u['name'], 'Pengguna')),
                    subtitle: Text(
                      [
                        if (textOf(u['username']).isNotEmpty)
                          '@${textOf(u['username'])}',
                        if (u['blacklisted'] == true) 'Diblacklist',
                      ].join(' · '),
                    ),
                    trailing: u['blacklisted'] == true
                        ? const Text(
                            'Diblacklist',
                            style: TextStyle(
                              color: K.muted,
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                            ),
                          )
                        : u['can_blacklist'] == true
                        ? TextButton(
                            onPressed: _sibuk
                                ? null
                                : () => _blacklistPengguna(u),
                            child: const Text(
                              'Blacklist',
                              style: TextStyle(color: K.rose),
                            ),
                          )
                        : null,
                  ),
              ],
              if (_blacklist.isEmpty)
                const Padding(
                  padding: EdgeInsets.only(top: 6),
                  child: Text('Blacklist kosong.'),
                )
              else
                for (final b in _blacklist)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(textOf(b['name'], 'Pengguna')),
                    subtitle: Text(
                      textOf(b['reason']).isEmpty
                          ? textOf(b['username']).isEmpty
                                ? 'Tanpa alasan'
                                : '@${textOf(b['username'])}'
                          : textOf(b['reason']),
                    ),
                    trailing: TextButton(
                      onPressed: _sibuk
                          ? null
                          : () => _aksi('blacklist/remove', {
                              'user_id': textOf(b['user_id']),
                            }),
                      child: const Text('Buka'),
                    ),
                  ),
            ],
          ),
        // Tab Lainnya Kotlin: Info Role untuk semua; pemilik bisa pindah
        // pemilik/hapus clan, anggota lain bisa keluar.
        if (widget.tab == 3)
          _seksi('Lainnya', 'Info role dan keanggotaan', Icons.more_horiz_rounded, [
            _baris(
              'Info Role',
              'Tugas & kemampuan tiap role clan',
              _infoRole,
              Icons.workspace_premium_rounded,
            ),
            if (_pemilik) ...[
              const SizedBox(height: 10),
              const Text(
                'Pindah Pemilik Clan',
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
              ),
              for (final m in _anggota.where((m) => m.userId != saya))
                _baris(
                  'Pindahkan ke ${m.name}',
                  _labelRole[m.role] ?? '',
                  () async {
                    if (await _yakin('Pindahkan kepemilikan ke ${m.name}?') &&
                        await _kirim('POST', '/clan/$_id/transfer', {
                          'user_id': m.userId,
                        }) &&
                        context.mounted) {
                      Navigator.pop(context);
                    }
                  },
                ),
              const SizedBox(height: 6),
              const Text(
                'Hapus Clan',
                style: TextStyle(
                  color: K.destructive,
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const Text(
                'Menghapus clan secara permanen beserta seluruh keanggotaannya. Tindakan ini tidak bisa dibatalkan.',
                style: TextStyle(color: K.muted, fontSize: 13),
              ),
              const SizedBox(height: 10),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: K.destructive,
                  foregroundColor: Colors.white,
                ),
                onPressed: _sibuk
                    ? null
                    : () async {
                        if (await _yakin(
                              'Hapus clan $_namaClan secara permanen? Tindakan ini tidak bisa dibatalkan.',
                            ) &&
                            await _kirim('POST', '/clan/$_id/disband') &&
                            context.mounted) {
                          Navigator.pop(context);
                        }
                      },
                child: Text('Hapus clan $_namaClan'),
              ),
            ] else ...[
              const SizedBox(height: 10),
              const Text(
                'Jeda 24 jam khusus untuk kembali ke clan ini setelah keluar.',
                style: TextStyle(color: K.muted, fontSize: 13.5),
              ),
              const SizedBox(height: 10),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: K.destructive,
                  foregroundColor: Colors.white,
                ),
                onPressed: _sibuk
                    ? null
                    : () async {
                        final cloud = context.read<AppState>().cloud;
                        final navigator = Navigator.of(context);
                        if (!await _yakin('Keluar dari clan $_namaClan?')) {
                          return;
                        }
                        if (_sibuk) return;
                        setState(() => _sibuk = true);
                        try {
                          await cloud.leaveClan(_id);
                          navigator.pop();
                        } catch (e) {
                          _pesan(e is AppFailure ? e.message : 'Gagal');
                        }
                        if (mounted) setState(() => _sibuk = false);
                      },
                child: Text('Keluar dari $_namaClan'),
              ),
            ],
          ]),
      ],
    );
  }
}
