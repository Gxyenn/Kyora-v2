import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/config.dart';
import '../../data/clan.dart';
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
    if (!await _yakin(
      'Blacklist ${textOf(u['name'], 'pengguna ini')}?',
      bahaya: true,
    )) {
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
    bool bahaya = false,
  }) async =>
      await showKyoraDialog<bool>(
        context,
        judul: judul,
        isi: teks,
        labelKonfirmasi: labelYa,
        bahaya: bahaya,
      ) ??
      false;

  Future<String?> _isian(String judul, String awal, int maks) {
    final kolom = TextEditingController(text: awal);
    return showKyoraDialog<String>(
      context,
      judul: judul,
      anak: KyoraKolom(
        controller: kolom,
        autofocus: true,
        keyboardType: TextInputType.number,
        onChanged: (v) {
          if (v.length > maks) {
            kolom.value = TextEditingValue(
              text: v.substring(0, maks),
              selection: TextSelection.collapsed(offset: maks),
            );
          }
        },
      ),
      labelKonfirmasi: 'Simpan',
      onKonfirmasi: () => Navigator.pop(context, kolom.text.trim()),
    );
  }

  Widget _baris(
    String judul,
    String nilai,
    VoidCallback onTap, [
    IconData ikon = KyoraIcons.edit,
  ]) => ListTile(
    // Baris §8 di dalam kartu seksi: min56, ikon 20, judul 14, sub caption.
    minTileHeight: 56,
    contentPadding: EdgeInsets.zero,
    leading: Icon(ikon, size: 20, color: K.accentText),
    title: Text(judul, style: KyoraTeks.judulBaris),
    subtitle: Text(
      nilai,
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      style: KyoraTeks.caption,
    ),
    trailing: Icon(KyoraIcons.chevronRight, size: 18, color: K.textMuted),
    onTap: _sibuk ? null : onTap,
  );

  Widget _angka(
    String judul,
    int nilai,
    int langkah,
    int min,
    int maks,
    ValueChanged<int> ubah,
  ) => Container(
    constraints: const BoxConstraints(minHeight: 56),
    child: Row(
      children: [
        Expanded(
          child: Text(
            '$judul: $nilai',
            style: TextStyle(
              color: K.textPrimary,
              fontSize: 14,
              fontWeight: FontWeight.w600,
              fontFeatures: KyoraTeks.fiturAngkaTabular,
            ),
          ),
        ),
        _tombolLangkah(
          label: 'Kurangi',
          aktif: !_sibuk && nilai > min,
          onTap: () => ubah((nilai - langkah).clamp(min, maks)),
          // KyoraIcons tidak punya minus; glif teks, bukan ikon Material.
          anak: Text(
            '−',
            style: TextStyle(
              color: K.textPrimary,
              fontSize: 20,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
        const SizedBox(width: 8),
        _tombolLangkah(
          label: 'Tambah',
          aktif: !_sibuk && nilai < maks,
          onTap: () => ubah((nilai + langkah).clamp(min, maks)),
          anak: Icon(KyoraIcons.plus, size: 20, color: K.textPrimary),
        ),
      ],
    ),
  );

  Widget _tombolLangkah({
    required String label,
    required bool aktif,
    required VoidCallback onTap,
    required Widget anak,
  }) => Semantics(
    button: true,
    enabled: aktif,
    label: label,
    child: Material(
      color: K.surface2,
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: aktif ? onTap : null,
        child: SizedBox(
          width: 40,
          height: 40,
          child: Center(
            child: Opacity(opacity: aktif ? 1 : .4, child: anak),
          ),
        ),
      ),
    ),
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
    if (sisa <= 0) {
      return Text(
        'Batas slot tambahan sudah tercapai.',
        style: KyoraTeks.caption,
      );
    }
    final jumlah = _slot.clamp(1, sisa);
    final total = ribuan(harga * jumlah);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        KyoraKolom(
          controller: _isiSlot,
          label: 'Jumlah slot (maks ${ribuan(sisa)})',
          keyboardType: TextInputType.number,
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
          runSpacing: 8,
          children: [
            for (final n in [1, 5, 10, 50, 100])
              if (n <= sisa)
                KyoraChip(
                  label: '$n',
                  terpilih: jumlah == n,
                  onTap: () => _aturSlot(n, sisa),
                ),
          ],
        ),
        const SizedBox(height: 12),
        KyoraTombol(
          label: 'Beli $jumlah slot · $total Kyrstal',
          lebarPenuh: true,
          memuat: _sibuk,
          onTap: _sibuk || _slot < 1
              ? null
              : () async {
                  if (await _yakin(
                    'Beli $jumlah slot seharga $total Kyrstal?',
                  )) {
                    await _aksi('member-slots', {'amount': jumlah});
                  }
                },
        ),
      ],
    );
  }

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
              level: intOf(_clan['level'], widget.view.clan.level),
              tinggi: 60,
            ),
            const SizedBox(width: 12),
            Expanded(child: Text('Profil Clan', style: KyoraTeks.judulSeksi)),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: KyoraKolom(
                controller: _nama,
                label: 'Nama (3–24)',
                onChanged: (v) {
                  if (v.length > 24) {
                    _nama.value = TextEditingValue(
                      text: v.substring(0, 24),
                      selection: const TextSelection.collapsed(offset: 24),
                    );
                  }
                  setState(() {});
                  _jadwalCek();
                },
              ),
            ),
            const SizedBox(width: 10),
            SizedBox(
              width: 104,
              child: KyoraKolom(
                controller: _tag,
                label: 'Tag',
                onChanged: (v) {
                  var bersih = v.toUpperCase();
                  if (bersih.length > 5) bersih = bersih.substring(0, 5);
                  if (bersih != v) {
                    _tag.value = TextEditingValue(
                      text: bersih,
                      selection: TextSelection.collapsed(offset: bersih.length),
                    );
                  }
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
          maxLines: 3,
          style: KyoraTeks.body,
          inputFormatters: [LengthLimitingTextInputFormatter(300)],
          decoration: InputDecoration(
            labelText: 'Deskripsi (maks 300)',
            counterText: '',
            filled: true,
            fillColor: K.surface2,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(K.radiusInput),
              borderSide: BorderSide.none,
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(K.radiusInput),
              borderSide: BorderSide(color: K.accent, width: 1.5),
            ),
          ),
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 10),
        // Satu baris umpan balik: masalah (merah) kalau ada, kalau tidak,
        // biaya (abu-abu) saat nama/tag diubah. Cooldown sisi yang tidak
        // diubah tetap ditampilkan terpisah.
        if (!_ubahNama && _cooldownNama > 0)
          Text(
            'Nama bisa diganti lagi $_cooldownNama hari lagi.',
            style: TextStyle(color: K.dangerText, fontSize: 12),
          ),
        if (!_ubahTag && _cooldownTag > 0)
          Text(
            'Tag bisa diganti lagi $_cooldownTag hari lagi.',
            style: TextStyle(color: K.dangerText, fontSize: 12),
          ),
        if (masalah != null)
          Text(masalah, style: TextStyle(color: K.dangerText, fontSize: 12))
        else if (_berbayar)
          Text(
            'Ganti nama/tag: 10.000 Kyr dari kas clan.',
            style: KyoraTeks.caption,
          ),
        const SizedBox(height: 12),
        KyoraTombol(
          label: _menyimpan
              ? 'Menyimpan...'
              : _berbayar
              ? 'Simpan · 10.000 Kyr'
              : 'Simpan',
          lebarPenuh: true,
          memuat: _menyimpan,
          onTap: !bisaSimpan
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
        ),
        if (_reviews.isNotEmpty) ...[
          const SizedBox(height: 14),
          Text('Riwayat Ganti Nama/Tag', style: KyoraTeks.judulBaris),
          const SizedBox(height: 8),
          for (final r in _reviews.take(5))
            Container(
              width: double.infinity,
              constraints: const BoxConstraints(minHeight: 56),
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(
                // Baris nested di dalam kartu seksi: surface2.
                color: K.surface2,
                borderRadius: BorderRadius.circular(K.radiusBaris),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    '${r.kind == 'name' ? 'Nama' : 'Tag'}: ${r.oldValue} → ${r.newValue}',
                    style: KyoraTeks.judulBaris,
                  ),
                  Text(
                    '${r.status} · ${r.costKyrstal} Kyr · ${_relatif(r.createdAt)}',
                    style: KyoraTeks.caption,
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
    Widget label(String teks) => Text(teks, style: KyoraTeks.labelGrup);
    Widget kartu((String, String, String, Color) info, bool utama) => Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: utama ? K.surface2 : K.surface1,
        borderRadius: BorderRadius.circular(K.radiusBaris),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  _labelRole[info.$1] ?? 'Member',
                  style: KyoraTeks.judulSeksi,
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
                    borderRadius: BorderRadius.circular(K.radiusPil),
                  ),
                  child: Text(
                    '2 slot Leader',
                    style: TextStyle(
                      color: onColor(info.$4),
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
            style: TextStyle(color: K.textMuted, fontSize: 13, height: 19 / 13),
          ),
        ],
      ),
    );
    showKyoraSheet<void>(
      context,
      tinggiMaks: .9,
      builder: (c) => ListView(
        shrinkWrap: true,
        children: [
          KyoraSheetHeader(
            judul: 'Role Clan',
            subjudul: 'Pembagian peran untuk bantu mengelola clan.',
          ),
          label('Role dipilih'),
          const SizedBox(height: 12),
          kartu(milik, true),
          const SizedBox(height: 12),
          label('Urutan role lainnya'),
          for (final r in daftar.where((r) => r.$1 != milik.$1)) ...[
            const SizedBox(height: 12),
            kartu(r, false),
          ],
        ],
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
    padding: 0,
    radius: K.radiusBaris,
    child: Material(
      type: MaterialType.transparency,
      child: ExpansionTile(
        shape: const Border(),
        collapsedShape: const Border(),
        minTileHeight: 56,
        tilePadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        leading: IkonClan(ikon, warna: warna),
        trailing: Icon(
          KyoraIcons.keyboardArrowDown,
          size: 20,
          color: K.textMuted,
        ),
        title: Text(judul, style: KyoraTeks.judulBaris),
        subtitle: Text(keterangan, style: KyoraTeks.caption),
        children: isi,
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    if (_memuat) {
      return Column(
        children: [
          for (final tinggi in [72.0, 72.0, 72.0])
            Container(
              height: tinggi,
              margin: const EdgeInsets.only(bottom: 12),
              decoration: BoxDecoration(
                color: K.surface1,
                borderRadius: BorderRadius.circular(K.radiusBaris),
              ),
            ),
        ],
      );
    }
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
          Text('Kamu belum punya izin upgrade clan.', style: KyoraTeks.caption),
        // Badge & Aktivitas tampil ke semua anggota (tab Kotlin Badge/Aktivitas).
        if (widget.tab == 0)
          _seksi('Badge', 'Style badge clan saat ini', KyoraIcons.star, [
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
                  level: intOf(_clan['level'], widget.view.clan.level),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'Clan Lv.${intOf(_clan['level'], widget.view.clan.level)}',
                    style: KyoraTeks.judulBaris,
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
                    level: intOf(_clan['level'], widget.view.clan.level),
                  ),
                ),
              ),
              KyoraIcons.verified,
            ),
            if (_clan['unlock_all'] == true &&
                const ['leader', 'vice'].contains(role)) ...[
              Text('Pilih tampilan badge', style: KyoraTeks.caption),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (var lv = 0; lv < 1000; lv += 50)
                    KyoraChip(
                      label: 'Lv.${lv == 0 ? 1 : lv}',
                      terpilih: false,
                      onTap: _sibuk
                          ? null
                          : () => _aksi('badge-display', {
                              'level': lv == 0 ? 1 : lv,
                            }),
                    ),
                  KyoraChip(
                    label: 'Level asli',
                    terpilih: false,
                    onTap: _sibuk
                        ? null
                        : () => _aksi('badge-display', {'level': null}),
                  ),
                ],
              ),
            ],
          ]),
        if (widget.tab == 0)
          _seksi('Aktivitas', 'Riwayat aktivitas clan', KyoraIcons.history, [
            if (_aktivitas.isEmpty)
              Text('Belum ada aktivitas.', style: KyoraTeks.caption)
            else
              for (final a in _aktivitas)
                ListTile(
                  minTileHeight: 56,
                  contentPadding: EdgeInsets.zero,
                  title: Text(a.summary, style: KyoraTeks.judulBaris),
                  subtitle: Text(
                    '${a.actorName.isEmpty ? 'Sistem' : a.actorName} · ${_relatif(a.createdAt)}',
                    style: KyoraTeks.caption,
                  ),
                ),
          ]),
        if (widget.tab == 0 && _boleh('edit_clan'))
          _seksi(
            'Profil clan',
            'Nama, tag, deskripsi, level minimal',
            KyoraIcons.adminPanelSettings,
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
            KyoraIcons.groups,
            [
              for (final o in const [
                ('public', 'Terbuka', 'Langsung gabung'),
                ('approval', 'Persetujuan', 'Pengurus menyetujui'),
                ('invite_only', 'Undangan', 'Hanya lewat undangan'),
              ])
                ListTile(
                  minTileHeight: 56,
                  contentPadding: EdgeInsets.zero,
                  title: Text(o.$2, style: KyoraTeks.judulBaris),
                  subtitle: Text(o.$3, style: KyoraTeks.caption),
                  trailing: textOf(_clan['membership_type']) == o.$1
                      ? Icon(
                          KyoraIcons.checkCircle,
                          size: 20,
                          color: K.accentText,
                        )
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
            KyoraIcons.image,
            [
              if (_koleksi.isEmpty)
                Text('Belum punya item dari gacha.', style: KyoraTeks.caption),
              for (final i in _koleksi)
                ListTile(
                  minTileHeight: 56,
                  contentPadding: EdgeInsets.zero,
                  leading: CircleAvatar(
                    radius: 14,
                    backgroundColor: warnaHexClan(i.colorHex),
                  ),
                  title: Text(i.name, style: KyoraTeks.judulBaris),
                  subtitle: Text(
                    '${i.kind == 'warna' ? 'Warna' : 'Emblem'} · ${i.rarity}',
                    style: KyoraTeks.caption,
                  ),
                  trailing: i.equipped
                      ? Icon(
                          KyoraIcons.checkCircle,
                          size: 20,
                          color: K.accentText,
                        )
                      : null,
                  onTap:
                      _sibuk ||
                          i.equipped ||
                          !const ['leader', 'vice'].contains(role)
                      ? null
                      : () => _aksi('gacha/equip', {'item_id': i.id}),
                ),
              if (!const ['leader', 'vice'].contains(role))
                Text(
                  'Hanya Leader atau Vice Leader yang bisa memasang.',
                  style: KyoraTeks.caption,
                ),
            ],
          ),
        if (widget.tab == 2 && _boleh('edit_settings'))
          _seksi('Target donasi', '0% berarti dimatikan', KyoraIcons.speed, [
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
            KyoraIcons.groups,
            [_beliSlot()],
          ),
        if (widget.tab == 1 && _boleh('change_role'))
          _seksi('Role anggota', 'Atur jabatan anggota', KyoraIcons.star, [
            if (diatur.isEmpty)
              Text(
                'Belum ada anggota yang bisa diatur.',
                style: KyoraTeks.caption,
              ),
            for (final m in diatur)
              ListTile(
                minTileHeight: 56,
                contentPadding: EdgeInsets.zero,
                title: Text(m.name, style: KyoraTeks.judulBaris),
                subtitle: Text(
                  _labelRole[m.role] ?? 'Member',
                  style: KyoraTeks.caption,
                ),
                trailing: PopupMenuButton<String>(
                  tooltip: 'Ganti role',
                  color: K.modal,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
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
          ]),
        if (widget.tab == 1 && _boleh('kick_member'))
          _seksi(
            'Blacklist',
            'Pengguna yang diblokir dari clan',
            KyoraIcons.lock,
            [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: KyoraKolom(
                      controller: _cariHitam,
                      hint: 'Cari nama atau @username',
                      ikonAwal: KyoraIcons.search,
                      textInputAction: TextInputAction.search,
                      onSubmitted: (_) => _cariBlacklist(),
                    ),
                  ),
                  const SizedBox(width: 8),
                  KyoraTombol(
                    label: 'Cari',
                    jenis: KyoraJenisTombol.sekunder,
                    memuat: _mencariHitam,
                    onTap: _mencariHitam ? null : _cariBlacklist,
                  ),
                ],
              ),
              if (_hasilHitam.isNotEmpty) ...[
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text('Hasil pencarian', style: KyoraTeks.labelGrup),
                ),
                for (final u in _hasilHitam)
                  ListTile(
                    minTileHeight: 56,
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      textOf(u['name'], 'Pengguna'),
                      style: KyoraTeks.judulBaris,
                    ),
                    subtitle: Text(
                      [
                        if (textOf(u['username']).isNotEmpty)
                          '@${textOf(u['username'])}',
                        if (u['blacklisted'] == true) 'Diblacklist',
                      ].join(' · '),
                      style: KyoraTeks.caption,
                    ),
                    trailing: u['blacklisted'] == true
                        ? Text(
                            'Diblacklist',
                            style: TextStyle(
                              color: K.textMuted,
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                            ),
                          )
                        : u['can_blacklist'] == true
                        ? TextButton(
                            style: TextButton.styleFrom(
                              foregroundColor: K.dangerText,
                              minimumSize: const Size(48, 40),
                            ),
                            onPressed: _sibuk
                                ? null
                                : () => _blacklistPengguna(u),
                            child: const Text('Blacklist'),
                          )
                        : null,
                  ),
              ],
              if (_blacklist.isEmpty)
                Padding(
                  padding: EdgeInsets.only(top: 6),
                  child: Text('Blacklist kosong.', style: KyoraTeks.caption),
                )
              else
                for (final b in _blacklist)
                  ListTile(
                    minTileHeight: 56,
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      textOf(b['name'], 'Pengguna'),
                      style: KyoraTeks.judulBaris,
                    ),
                    subtitle: Text(
                      textOf(b['reason']).isEmpty
                          ? textOf(b['username']).isEmpty
                                ? 'Tanpa alasan'
                                : '@${textOf(b['username'])}'
                          : textOf(b['reason']),
                      style: KyoraTeks.caption,
                    ),
                    trailing: KyoraTombol(
                      label: 'Buka',
                      jenis: KyoraJenisTombol.sekunder,
                      onTap: _sibuk
                          ? null
                          : () => _aksi('blacklist/remove', {
                              'user_id': textOf(b['user_id']),
                            }),
                    ),
                  ),
            ],
          ),
        // Tab Lainnya Kotlin: Info Role untuk semua; pemilik bisa pindah
        // pemilik/hapus clan, anggota lain bisa keluar.
        if (widget.tab == 3)
          _seksi('Lainnya', 'Info role dan keanggotaan', KyoraIcons.moreVert, [
            _baris(
              'Info Role',
              'Tugas & kemampuan tiap role clan',
              _infoRole,
              KyoraIcons.star,
            ),
            if (_pemilik) ...[
              const SizedBox(height: 10),
              Text('Pindah Pemilik Clan', style: KyoraTeks.judulBaris),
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
              Text(
                'Hapus Clan',
                style: TextStyle(
                  color: K.dangerText,
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                ),
              ),
              Text(
                'Menghapus clan secara permanen beserta seluruh keanggotaannya. Tindakan ini tidak bisa dibatalkan.',
                style: KyoraTeks.bodyKecil,
              ),
              const SizedBox(height: 12),
              KyoraTombol(
                label: 'Hapus clan $_namaClan',
                ikon: KyoraIcons.deleteSweep,
                jenis: KyoraJenisTombol.bahaya,
                lebarPenuh: true,
                memuat: _sibuk,
                onTap: _sibuk
                    ? null
                    : () async {
                        if (await _yakin(
                              'Hapus clan $_namaClan secara permanen? Tindakan ini tidak bisa dibatalkan.',
                              bahaya: true,
                            ) &&
                            await _kirim('POST', '/clan/$_id/disband') &&
                            context.mounted) {
                          Navigator.pop(context);
                        }
                      },
              ),
            ] else ...[
              const SizedBox(height: 10),
              Text(
                'Jeda 24 jam khusus untuk kembali ke clan ini setelah keluar.',
                style: KyoraTeks.bodyKecil,
              ),
              const SizedBox(height: 12),
              KyoraTombol(
                label: 'Keluar dari $_namaClan',
                ikon: KyoraIcons.logout,
                jenis: KyoraJenisTombol.bahaya,
                lebarPenuh: true,
                memuat: _sibuk,
                onTap: _sibuk
                    ? null
                    : () async {
                        final cloud = context.read<AppState>().cloud;
                        final navigator = Navigator.of(context);
                        if (!await _yakin(
                          'Keluar dari clan $_namaClan?',
                          bahaya: true,
                        )) {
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
              ),
            ],
          ]),
      ],
    );
  }
}
