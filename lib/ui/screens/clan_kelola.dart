import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/config.dart';
import '../../data/clan.dart';
import '../../data/lencana_pengguna.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../kyora_icons.dart';
import '../theme.dart';
import '../widgets/avatar_frame.dart';
import '../widgets/clan_ui.dart';
import '../widgets/common.dart';
import 'clan_beranda.dart';

/// Isi tab Kelola Clan (`ClanKelola.kt`): satu tab aktif dirender persis
/// urutan/teks Kotlin. Tab: badge, aktivitas, profil, join, persetujuan,
/// role, slot, tinjauan, undang, blacklist, lainnya.
class ClanKelola extends StatefulWidget {
  const ClanKelola({
    super.key,
    required this.clanId,
    required this.me,
    required this.tab,
    this.onChanged,
    this.onLeftOrDisbanded,
    this.onOpenGacha,
  });
  final String clanId;
  final ClanMe me;
  final String tab;
  final VoidCallback? onChanged, onLeftOrDisbanded, onOpenGacha;
  @override
  State<ClanKelola> createState() => _ClanKelolaState();
}

class _ClanKelolaState extends State<ClanKelola> {
  Clan? _clan;
  ClanProfile? _profil;
  ClanConfigData _config = const ClanConfigData();
  List<ClanMember> _anggota = const [];
  List<ClanGachaItem> _koleksi = const [];
  String? _galatKoleksi;
  List<Json> _blacklist = const [];
  List<ClanEntry> _requests = const [],
      _kicks = const [],
      _candidates = const [];
  List<ClanIdentityReview> _reviews = const [];
  bool _memuat = true, _sibuk = false;
  bool _pemilik = false;
  String _role = 'member';
  Set<String> _perms = const {};

  // Badge
  int? _dilihat;
  String _jenisEmblem = 'emblem';
  String? _memasangId;

  // Profil
  final _nama = TextEditingController();
  final _tag = TextEditingController();
  final _desc = TextEditingController();
  String _namaAwal = '', _tagAwal = '', _descAwal = '';
  ClanIdentityCheck? _cek;
  Timer? _cekTimer;
  bool _menyimpan = false;

  // Join
  String? _pilihanKebijakan;
  int? _minLevel;

  // Slot
  int _slot = 1;
  bool _memprosesSlot = false;

  // Blacklist
  final _cariHitam = TextEditingController();
  List<Json> _hasilHitam = const [];
  bool _mencariHitam = false;
  Timer? _cariTimer;

  // Transfer
  ClanMember? _calon;
  bool _paham = false;

  String get _id => widget.clanId;
  Clan get clan => _clan ?? widget.me.clan!;
  bool _boleh(String izin) => _perms.contains(izin);

  @override
  void initState() {
    super.initState();
    _clan = widget.me.clan;
    _role = widget.me.role.isEmpty ? 'member' : widget.me.role;
    _perms = widget.me.permissions;
    _pemilik = widget.me.isOwner;
    _sinkronProfil();
    _muat();
  }

  @override
  void dispose() {
    _cekTimer?.cancel();
    _cariTimer?.cancel();
    _nama.dispose();
    _tag.dispose();
    _desc.dispose();
    _cariHitam.dispose();
    super.dispose();
  }

  void _pesan(String teks) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(teks)));
    }
  }

  String _galat(Object e) => e is AppFailure ? e.message : 'Gagal';

  Future<void> _muat() async {
    final cloud = context.read<AppState>().cloud;
    ClanMe? me;
    ClanProfile? profil;
    var anggota = <ClanMember>[];
    var koleksi = <ClanGachaItem>[];
    String? galatKoleksi;
    var blacklist = <Json>[];
    var requests = <ClanEntry>[],
        kicks = <ClanEntry>[],
        candidates = <ClanEntry>[];
    var reviews = <ClanIdentityReview>[];
    var config = _config;
    await Future.wait([
      () async {
        try {
          me = await cloud.myClanMe();
        } catch (_) {}
      }(),
      () async {
        try {
          profil = await cloud.clanProfile(_id);
        } catch (_) {}
      }(),
      () async {
        try {
          config = await cloud.clanConfig();
        } catch (_) {}
      }(),
      () async {
        try {
          final semua = <ClanMember>[];
          var kursor = '';
          do {
            final hal = await cloud.clanMembers(_id, cursor: kursor);
            semua.addAll(hal.items);
            kursor = hal.nextCursor;
          } while (kursor.isNotEmpty);
          final terlihat = <String>{};
          anggota = [
            for (final m in semua)
              if (terlihat.add(m.userId)) m,
          ];
        } catch (_) {}
      }(),
      () async {
        try {
          koleksi = (await cloud.clanGacha(_id)).items;
        } catch (e) {
          galatKoleksi = e is AppFailure
              ? e.message
              : 'Gagal memuat emblem & warna.';
        }
      }(),
      if (_boleh('kick_member'))
        () async {
          try {
            final d = objectOf(
              (await cloud.call('GET', '/clan/$_id/blacklist'))['data'],
            );
            blacklist = objectsOf(d['items']).toList();
          } catch (_) {}
        }(),
      if (_boleh('review_requests'))
        () async {
          try {
            requests = await cloud.clanJoinRequests(_id);
          } catch (_) {}
        }(),
      if (_role == 'leader')
        () async {
          try {
            kicks = await cloud.clanKickRequests(_id);
          } catch (_) {}
        }(),
      if (_boleh('invite_member'))
        () async {
          try {
            candidates = await cloud.clanCandidates();
          } catch (_) {}
        }(),
      if (_boleh('edit_clan'))
        () async {
          try {
            reviews = await cloud.clanIdentityReviews(_id);
          } catch (_) {}
        }(),
    ]);
    if (!mounted) return;
    setState(() {
      if (me?.clan != null) {
        _clan = me!.clan;
        _role = me!.role.isEmpty ? _role : me!.role;
        _perms = me!.permissions;
        _pemilik = me!.isOwner;
      }
      _profil = profil;
      _config = config;
      _anggota = anggota;
      _koleksi = koleksi;
      _galatKoleksi = galatKoleksi;
      _blacklist = blacklist;
      _requests = requests;
      _kicks = kicks;
      _candidates = candidates;
      _reviews = reviews;
      _memuat = false;
      _sinkronProfil();
    });
  }

  Future<bool> _kirim(
    Future<void> Function() kerja, {
    String? sukses,
    bool muatUlang = true,
  }) async {
    if (_sibuk) return false;
    setState(() => _sibuk = true);
    var ok = false;
    try {
      await kerja();
      ok = true;
      if (sukses != null) _pesan(sukses);
    } catch (e) {
      _pesan(_galat(e));
    }
    if (mounted) setState(() => _sibuk = false);
    if (ok && muatUlang) {
      await _muat();
      widget.onChanged?.call();
    }
    return ok;
  }

  Future<bool> _yakin(
    String judul, {
    String? teks,
    String labelYa = 'Ya',
    bool bahaya = true,
  }) async =>
      await showKyoraDialog<bool>(
        context,
        judul: judul,
        isi: teks,
        labelKonfirmasi: labelYa,
        bahaya: bahaya,
      ) ??
      false;

  InputDecoration _kolom(String label) => InputDecoration(
    labelText: label,
    border: OutlineInputBorder(borderRadius: BorderRadius.circular(18)),
    enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(18)),
    focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(18)),
  );

  Widget _avatar(String url, double ukuran, [String userId = '']) =>
      FramedAvatar(url: url, size: ukuran, userId: userId);

  // -------------------------------------------------------------------------
  // Badge + Emblem & Warna (KelolaBadge/KelolaEmblemWarna)
  // -------------------------------------------------------------------------

  Widget _tabBadge() {
    final c = clan;
    final levelAsli = c.level;
    final level = c.levelBadge;
    final semuaTerbuka = c.unlockAll;
    final bisaPilih = semuaTerbuka && (_role == 'leader' || _role == 'vice');
    final indeksAktif = indeksStyleClanDariLevel(level);
    final dilihat = (_dilihat ?? indeksAktif).clamp(0, 19);
    final peringkatAktif = peringkatBadgeClanDariLevel(level);
    final berikut = indeksAktif < 19
        ? levelAwalStyleClan(indeksAktif + 1)
        : null;
    final awalStyle = dilihat == 0 ? 0 : levelAwalStyleClan(dilihat);
    final akhirStyle = dilihat >= 19 ? 1000 : (dilihat + 1) * 50 - 1;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 14,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 14),
          decoration: BoxDecoration(
            color: K.accent.withValues(alpha: .12),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Column(
            spacing: 6,
            children: [
              PlatClan(
                tag: c.tag,
                emblem: c.emblem.isEmpty
                    ? kodeTierClanDariLevel(level)
                    : c.emblem,
                warna: warnaHexClan(c.warnaHex, warnaTierClan(indeksAktif)),
                warnaHex: c.warnaHex.isEmpty
                    ? warnaTierClanHex[indeksAktif]
                    : c.warnaHex,
                tier: kodeTierClanDariLevel(level),
                level: level,
                tinggi: 62,
              ),
              Text(
                '${namaTingkatClanDariLevel(level)} ${romawiPeringkatClan(peringkatAktif)} · Clan Lv.$levelAsli/1000',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: K.text,
                  fontSize: 14.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
              if (semuaTerbuka)
                Text(
                  bisaPilih
                      ? 'Clan staf: semua badge terbuka. Ketuk style atau peringkat untuk memakainya (Level tetap $levelAsli).'
                      : 'Clan staf: semua badge terbuka. Leader atau Vice yang bisa memilih tampilannya.',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: K.gold,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              Text(
                'Lv.$levelAsli: maks ${kapasitasAnggotaClan(levelAsli)} anggota · ${kuotaOfficerClan(levelAsli)} officer (+1 tiap 5 level, maks ${kapasitasAnggotaClan(1000)} anggota & ${kuotaOfficerClan(1000)} officer di Lv.1000)',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: K.gold,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
              Text(
                berikut != null
                    ? 'Style baru ${namaTierClan[indeksAktif + 1]} terbuka di Lv.$berikut (${berikut - level} level lagi)'
                    : 'Style tertinggi sudah terbuka',
                textAlign: TextAlign.center,
                style: const TextStyle(color: K.muted, fontSize: 12.5),
              ),
            ],
          ),
        ),
        const Text(
          'STYLE BADGE · BARU TIAP 50 LEVEL',
          style: TextStyle(
            color: K.muted,
            fontSize: 12,
            fontWeight: FontWeight.w900,
            letterSpacing: .8,
          ),
        ),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            spacing: 8,
            children: [
              for (var i = 0; i < 20; i++)
                Builder(
                  builder: (_) {
                    final terbuka =
                        semuaTerbuka || levelAsli >= levelAwalStyleClan(i);
                    return Material(
                      color: dilihat == i
                          ? K.accent.withValues(alpha: .22)
                          : K.kartuTipis,
                      borderRadius: BorderRadius.circular(16),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(16),
                        onTap: () {
                          setState(() => _dilihat = i);
                          if (bisaPilih) _pilihBadge(levelAwalStyleClan(i));
                        },
                        child: Container(
                          width: 126,
                          padding: const EdgeInsets.symmetric(
                            vertical: 12,
                            horizontal: 10,
                          ),
                          child: Column(
                            spacing: 6,
                            children: [
                              PlatClan(
                                tag: c.tag,
                                emblem: kodeTierClan[i],
                                warna: warnaTierClan(i),
                                warnaHex: warnaTierClanHex[i],
                                tier: kodeTierClan[i],
                                level: levelAwalStyleClan(i),
                                tinggi: 36,
                              ),
                              Text(
                                namaTierClan[i],
                                maxLines: 1,
                                style: const TextStyle(
                                  color: K.text,
                                  fontSize: 13,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              Text(
                                i == indeksAktif
                                    ? 'Aktif'
                                    : terbuka
                                    ? 'Terbuka'
                                    : 'Lv.${levelAwalStyleClan(i)}',
                                style: TextStyle(
                                  color: i == indeksAktif
                                      ? K.success
                                      : terbuka
                                      ? K.accent
                                      : K.muted,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
            ],
          ),
        ),
        Text(
          'PERINGKAT ${namaTierClan[dilihat].toUpperCase()} · LV ${levelAwalStyleClan(dilihat)}–$akhirStyle',
          style: const TextStyle(
            color: K.muted,
            fontSize: 12,
            fontWeight: FontWeight.w900,
            letterSpacing: .8,
          ),
        ),
        for (var r = 1; r <= 5; r++)
          Builder(
            builder: (_) {
              final lvMulai =
                  levelAwalStyleClan(dilihat) > awalStyle + (r - 1) * 10
                  ? levelAwalStyleClan(dilihat)
                  : awalStyle + (r - 1) * 10;
              final terbuka = semuaTerbuka || levelAsli >= lvMulai;
              final aktif = dilihat == indeksAktif && r == peringkatAktif;
              return Material(
                color: aktif ? K.accent.withValues(alpha: .18) : K.kartuTipis,
                borderRadius: BorderRadius.circular(16),
                child: InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: bisaPilih ? () => _pilihBadge(lvMulai) : null,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    child: Row(
                      children: [
                        PlatClan(
                          tag: c.tag,
                          emblem: kodeTierClan[dilihat],
                          warna: warnaTierClan(dilihat),
                          warnaHex: warnaTierClanHex[dilihat],
                          tier: kodeTierClan[dilihat],
                          level: lvMulai,
                          tinggi: 34,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${namaTierClan[dilihat]} ${romawiPeringkatClan(r)}',
                                style: const TextStyle(
                                  color: K.text,
                                  fontSize: 14,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              Text(
                                'Mulai Clan Lv.$lvMulai',
                                style: const TextStyle(
                                  color: K.muted,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Text(
                          aktif
                              ? 'Aktif'
                              : terbuka
                              ? 'Terbuka'
                              : 'Terkunci',
                          style: TextStyle(
                            color: aktif
                                ? K.success
                                : terbuka
                                ? K.accent
                                : K.muted,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        _emblemWarna(),
      ],
    );
  }

  Future<void> _pilihBadge(int lvTampil) async {
    await _kirim(
      () => context
          .read<AppState>()
          .cloud
          .call('POST', '/clan/$_id/badge-display', body: {'level': lvTampil})
          .then((_) {}),
      sukses: 'Badge clan diganti',
    );
  }

  Color _warnaRarity(String rarity) => switch (rarity) {
    'R' => const Color(0xFF4ADE80),
    'E' => const Color(0xFFB06BFF),
    'L' => const Color(0xFFFFC53D),
    'M' => const Color(0xFFFF4D6D),
    'I' => const Color(0xFF7DF9FF),
    _ => const Color(0xFF9CA3C7),
  };

  String _labelRarity(String rarity) => switch (rarity) {
    'C' => 'Basic',
    'R' => 'Langka',
    'E' => 'Epik',
    'L' => 'Legendaris',
    'M' => 'Mythic',
    'I' => 'Imortal',
    _ => rarity,
  };

  int _urutanRarity(String rarity) => switch (rarity) {
    'I' => 6,
    'M' => 5,
    'L' => 4,
    'E' => 3,
    'R' => 2,
    _ => 1,
  };

  Widget _emblemWarna() {
    final canManage = _role == 'leader' || _role == 'vice';
    final tampil =
        _koleksi.where((i) => i.owned && i.kind == _jenisEmblem).toList()
          ..sort((a, b) {
            final e = (b.equipped ? 1 : 0).compareTo(a.equipped ? 1 : 0);
            return e != 0
                ? e
                : _urutanRarity(b.rarity).compareTo(_urutanRarity(a.rarity));
          });
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 14,
      children: [
        const Text(
          'EMBLEM & WARNA',
          style: TextStyle(
            color: K.muted,
            fontSize: 12,
            fontWeight: FontWeight.w900,
            letterSpacing: .8,
          ),
        ),
        SegmentedTabClan(
          items: const [('emblem', 'Emblem'), ('warna', 'Warna')],
          selected: _jenisEmblem,
          onSelect: (k) => setState(() => _jenisEmblem = k),
        ),
        if (_memuat)
          const Text(
            'Memuat…',
            style: TextStyle(color: K.muted, fontSize: 12.5),
          )
        else if (_galatKoleksi != null)
          InkWell(
            onTap: _muat,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(
                _galatKoleksi!,
                style: const TextStyle(color: K.muted, fontSize: 12.5),
              ),
            ),
          )
        else if (tampil.isEmpty) ...[
          Text(
            'Belum punya ${_jenisEmblem == 'warna' ? 'warna' : 'emblem'} dari gacha.',
            style: const TextStyle(color: K.muted, fontSize: 12.5),
          ),
          TombolKecilClan(
            'Buka Gacha',
            lebarPenuh: true,
            onTap: () => widget.onOpenGacha?.call(),
          ),
        ] else ...[
          for (var i = 0; i < tampil.length; i += 3)
            Row(
              spacing: 8,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (var j = i; j < i + 3; j++)
                  if (j < tampil.length)
                    Expanded(child: _kartuKoleksi(tampil[j], canManage))
                  else
                    const Expanded(child: SizedBox()),
              ],
            ),
          if (!canManage)
            const Text(
              'Hanya Leader atau Vice Leader yang bisa memasang.',
              style: TextStyle(color: K.muted, fontSize: 12),
            ),
        ],
      ],
    );
  }

  Widget _kartuKoleksi(ClanGachaItem item, bool canManage) {
    final warnaR = _warnaRarity(item.rarity);
    final warnaItem = warnaHexClan(item.colorHex, warnaR);
    final memasang = _memasangId == item.id;
    return Material(
      color: Colors.transparent,
      child: Ink(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(18),
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              warnaR.withValues(alpha: item.equipped ? .22 : .10),
              Colors.white.withValues(alpha: .03),
            ],
          ),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: canManage && !item.equipped && _memasangId == null
              ? () async {
                  setState(() => _memasangId = item.id);
                  await _kirim(
                    () => context.read<AppState>().cloud.clanGachaEquip(
                      _id,
                      item.id,
                    ),
                    sukses: '${item.name} dipasang untuk seluruh anggota clan!',
                  );
                  if (mounted) setState(() => _memasangId = null);
                }
              : null,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
            child: Column(
              spacing: 0,
              children: [
                if (item.kind == 'warna')
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: warnaItem,
                      shape: BoxShape.circle,
                    ),
                  )
                else
                  MedaliEmblem(
                    emblem: item.icon.isEmpty ? item.symbol : item.icon,
                    warna: warnaItem,
                    ukuran: 44,
                    tier: kodeTierClanDariLevel(clan.levelBadge),
                    level: clan.levelBadge,
                  ),
                const SizedBox(height: 8),
                Text(
                  item.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: K.text,
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                Text(
                  '${_labelRarity(item.rarity)} · ${item.kind == 'warna' ? 'Warna' : 'Emblem'}',
                  maxLines: 1,
                  style: TextStyle(
                    color: warnaR,
                    fontSize: 9.5,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 6),
                if (item.equipped)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: K.success.withValues(alpha: .16),
                      borderRadius: BorderRadius.circular(50),
                    ),
                    child: const Text(
                      'Dipakai',
                      style: TextStyle(
                        color: K.success,
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  )
                else if (canManage)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: K.action,
                      borderRadius: BorderRadius.circular(50),
                    ),
                    child: Text(
                      memasang ? '...' : 'Pasang',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  )
                else
                  const Text(
                    'Dimiliki',
                    style: TextStyle(
                      color: K.muted,
                      fontSize: 9.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // -------------------------------------------------------------------------
  // Profil (KelolaProfil)
  // -------------------------------------------------------------------------

  String get _namaClan => clan.name;
  String get _tagClan => clan.tag;
  String get _descClan => clan.description;
  int get _cooldownNama => sisaHariCooldown(clan.nameCooldownUntil);
  int get _cooldownTag => sisaHariCooldown(clan.tagCooldownUntil);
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
        if (!mounted ||
            nama != (_ubahNama ? _nama.text.trim() : '') ||
            tag != (_ubahTag ? _tag.text.trim() : '')) {
          return;
        }
        setState(() => _cek = hasil);
      } catch (_) {}
    });
  }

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
        _pesan(_galat(e));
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
      _namaAwal = _nama.text;
      _tagAwal = _tag.text;
      _descAwal = _desc.text;
      _cek = null;
      await _muat();
      widget.onChanged?.call();
    }
  }

  Widget _tabProfil() {
    final c = clan;
    final masalah = _masalah;
    final bisaSimpan =
        (_berbayar || _ubahDesc) && masalah == null && !_menyimpan;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 10,
      children: [
        Row(
          children: [
            PlatClan(
              tag: c.tag,
              emblem: c.emblem,
              warna: warnaHexClan(
                c.warnaHex,
                warnaTierClan(indeksStyleClanDariLevel(c.levelBadge)),
              ),
              warnaHex: c.warnaHex,
              tier: kodeTierClanDariLevel(c.levelBadge),
              level: c.levelBadge,
              tinggi: 60,
            ),
            const SizedBox(width: 12),
            const Text(
              'Profil Clan',
              style: TextStyle(
                color: K.text,
                fontSize: 15,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 10,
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
        TextField(
          controller: _desc,
          inputFormatters: [LengthLimitingTextInputFormatter(300)],
          decoration: _kolom('Deskripsi (maks 300)'),
          onChanged: (_) => setState(() {}),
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
        TombolKecilClan(
          _menyimpan
              ? 'Menyimpan...'
              : _berbayar
              ? 'Simpan · 10.000 Kyr'
              : 'Simpan',
          latar: bisaSimpan ? K.action : K.kartuTipis,
          teks: bisaSimpan ? Colors.white : K.muted,
          lebarPenuh: true,
          onTap: () async {
            if (!bisaSimpan) return;
            if (_berbayar &&
                !await _yakin(
                  'Ganti ${_ubahNama && _ubahTag
                      ? 'nama & tag'
                      : _ubahNama
                      ? 'nama'
                      : 'tag'} clan?',
                  teks: '10.000 Kyr akan diambil dari kas clan.',
                  labelYa: 'Bayar 10.000 Kyr',
                  bahaya: false,
                )) {
              return;
            }
            await _simpanProfil();
          },
        ),
        if (_reviews.isNotEmpty) ...[
          const Text(
            'Riwayat Ganti Nama/Tag',
            style: TextStyle(
              color: K.text,
              fontSize: 14,
              fontWeight: FontWeight.bold,
            ),
          ),
          for (final r in _reviews.take(5))
            Container(
              width: double.infinity,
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
                      color: K.text,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Text(
                    '${r.status} · ${r.costKyrstal} Kyr · ${waktuRelatifClan(r.createdAt)}',
                    style: const TextStyle(color: K.muted, fontSize: 12),
                  ),
                ],
              ),
            ),
        ],
      ],
    );
  }

  // -------------------------------------------------------------------------
  // Join (KelolaKebijakan + KelolaMinLevel)
  // -------------------------------------------------------------------------

  Widget _tabJoin() {
    final pilihan = _pilihanKebijakan ?? clan.joinPolicy;
    final nilai = (_minLevel ?? clan.minLevel).clamp(1, 99995);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 14,
      children: [
        if (_boleh('edit_settings'))
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 10,
            children: [
              for (final (kode, label, sub) in const [
                ('open', 'Terbuka', 'Langsung gabung'),
                ('approval', 'Persetujuan', 'Pengurus menyetujui'),
                ('invite', 'Undangan', 'Hanya lewat undangan'),
              ])
                Material(
                  color: pilihan == kode
                      ? K.accent.withValues(alpha: .18)
                      : K.kartuTipis,
                  borderRadius: BorderRadius.circular(16),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(16),
                    onTap: () => setState(() => _pilihanKebijakan = kode),
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Row(
                        children: [
                          Container(
                            width: 16,
                            height: 16,
                            decoration: BoxDecoration(
                              color: pilihan == kode ? K.accent : K.secondary,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                label,
                                style: const TextStyle(
                                  color: K.text,
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              Text(
                                sub,
                                style: const TextStyle(
                                  color: K.muted,
                                  fontSize: 12.5,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              TombolKecilClan(
                'Simpan',
                lebarPenuh: true,
                onTap: () => _kirim(
                  () => context.read<AppState>().cloud.updateClanProfile(
                    _id,
                    membershipType: switch (pilihan) {
                      'invite' => 'invite_only',
                      'approval' => 'approval',
                      _ => 'public',
                    },
                  ),
                  sukses: 'Tersimpan',
                ),
              ),
            ],
          ),
        if (_boleh('edit_clan'))
          Column(
            spacing: 12,
            children: [
              const Text(
                'Syarat level minimal akun untuk bergabung.',
                textAlign: TextAlign.center,
                style: TextStyle(color: K.muted, fontSize: 13.5),
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                spacing: 14,
                children: [
                  TombolKecilClan(
                    '-5',
                    latar: K.secondary,
                    teks: K.text,
                    onTap: () =>
                        setState(() => _minLevel = (nilai - 5).clamp(1, 99995)),
                  ),
                  Text(
                    'Lv. $nilai',
                    style: const TextStyle(
                      color: K.text,
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  TombolKecilClan(
                    '+5',
                    latar: K.secondary,
                    teks: K.text,
                    onTap: () =>
                        setState(() => _minLevel = (nilai + 5).clamp(1, 99995)),
                  ),
                ],
              ),
              TombolKecilClan(
                'Simpan Level Minimal',
                lebarPenuh: true,
                onTap: () => _kirim(
                  () => context.read<AppState>().cloud.updateClanProfile(
                    _id,
                    minLevel: nilai,
                  ),
                  sukses: 'Level minimal disimpan',
                ),
              ),
            ],
          ),
      ],
    );
  }

  // -------------------------------------------------------------------------
  // Role (KelolaRole)
  // -------------------------------------------------------------------------

  Widget _tabRole() {
    final level = _profil?.level ?? clan.level;
    final saya = context.read<AppState>().user?.id;
    final dapatDiatur =
        _anggota
            .where(
              (m) =>
                  m.userId != saya &&
                  (peringkatJabatanClan(_role) > peringkatJabatanClan(m.role) ||
                      (_pemilik && m.role == 'leader')),
            )
            .toList()
          ..sort((a, b) {
            final urut = peringkatJabatanClan(b.role)
                .compareTo(peringkatJabatanClan(a.role));
            return urut != 0
                ? urut
                : a.name.toLowerCase().compareTo(b.name.toLowerCase());
          });
    final jumlahLeader = _anggota.where((m) => m.role == 'leader').length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: [
        Text(
          'Kuota Level $level: $slotLeaderClan Leader ($jumlahLeader terisi) · ${kuotaViceClan(level)} Vice Leader · ${kuotaAdmiralClan(level)} Admiral · ${kuotaOfficerClan(level)} Officer.',
          style: const TextStyle(color: K.muted, fontSize: 13),
        ),
        if (_pemilik)
          Text(
            'Sebagai Pemilik, kamu bisa mengangkat sampai ${slotLeaderClan - 1} Leader tambahan.',
            style: const TextStyle(color: K.muted, fontSize: 13),
          ),
        if (dapatDiatur.isEmpty)
          const Text(
            'Belum ada anggota dengan jabatan di bawahmu untuk diatur.',
            style: TextStyle(color: K.muted, fontSize: 13.5),
          ),
        for (final m in dapatDiatur)
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(20),
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0x1F8A70F2), Color(0x08FFFFFF)],
              ),
              border: Border.all(color: const Color(0x1AFFFFFF)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 6,
              children: [
                Row(
                  children: [
                    _avatar(m.avatarUrl, 42, m.userId),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        m.name,
                        style: const TextStyle(
                          color: K.text,
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    ChipRoleClan(m.role),
                  ],
                ),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final target in roleBisaDiberikanClan(
                      _role,
                      pemilik: _pemilik,
                    ))
                      ChipPilihClan(
                        labelRoleClan(target),
                        aktif: m.role == target,
                        onTap: () {
                          if (m.role == target) return;
                          _kirim(
                            () => context.read<AppState>().cloud.setClanRole(
                              _id,
                              m.userId,
                              target,
                            ),
                          );
                        },
                      ),
                  ],
                ),
              ],
            ),
          ),
      ],
    );
  }

  // -------------------------------------------------------------------------
  // Slot (KelolaSlot)
  // -------------------------------------------------------------------------

  Widget _tabSlot() {
    final c = clan;
    final saldo = _profil?.walletBalance;
    final sisaBeli = (_config.memberSlotMaxExtra - c.extraMemberSlots).clamp(
      0,
      1 << 30,
    );
    final jumlahAman = _slot.clamp(1, sisaBeli < 1 ? 1 : sisaBeli);
    final biaya = _config.memberSlotPrice * jumlahAman;
    final kurang = saldo != null && saldo < biaya;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: K.kartuTipis,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 10,
        children: [
          const Text(
            'Slot Anggota',
            style: TextStyle(
              color: K.text,
              fontSize: 16,
              fontWeight: FontWeight.w800,
            ),
          ),
          Text(
            'Anggota ${c.memberCount}/${c.maxMembers} · slot dibeli ${c.extraMemberSlots}/${_config.memberSlotMaxExtra}',
            style: const TextStyle(
              color: K.text,
              fontSize: 14,
              fontWeight: FontWeight.w600,
            ),
          ),
          const Text(
            'Kapasitas dasar naik tiap level clan. Slot yang dibeli menambah kapasitas dan tetap dipakai saat clan naik level.',
            style: TextStyle(color: K.muted, fontSize: 13, height: 18 / 13),
          ),
          Text(
            'Harga ${ribuan(_config.memberSlotPrice)} Kyrstal per 1 slot, dipotong dari Kas Clan${saldo != null ? ' (saldo ${ribuan(saldo)})' : ''}.',
            style: const TextStyle(
              color: K.muted,
              fontSize: 13,
              height: 18 / 13,
            ),
          ),
          if (sisaBeli == 0)
            const Text(
              'Batas slot tambahan sudah tercapai.',
              style: TextStyle(color: K.muted, fontSize: 13.5),
            )
          else ...[
            Row(
              spacing: 6,
              children: [
                for (final n in const [1, 10, 100, 1000])
                  if (n <= sisaBeli)
                    ChipPilihClan(
                      '$n',
                      aktif: jumlahAman == n,
                      onTap: () => setState(() => _slot = n),
                    ),
              ],
            ),
            Row(
              spacing: 10,
              children: [
                TombolKecilClan(
                  '−',
                  latar: K.kartuTipis,
                  teks: K.text,
                  onTap: () => setState(
                    () => _slot = (jumlahAman - 1).clamp(1, sisaBeli),
                  ),
                ),
                Text(
                  '$jumlahAman slot',
                  style: const TextStyle(
                    color: K.text,
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                TombolKecilClan(
                  '+',
                  latar: K.kartuTipis,
                  teks: K.text,
                  onTap: () => setState(
                    () => _slot = (jumlahAman + 1).clamp(1, sisaBeli),
                  ),
                ),
              ],
            ),
            if (kurang)
              Text(
                'Kas clan kurang. Butuh ${ribuan(biaya)} Kyrstal.',
                style: const TextStyle(color: K.destructive, fontSize: 13),
              ),
            TombolKecilClan(
              _memprosesSlot
                  ? 'Memproses…'
                  : 'Beli $jumlahAman slot · ${ribuan(biaya)} Kyrstal',
              lebarPenuh: true,
              onTap: () async {
                if (_memprosesSlot || kurang) return;
                if (!await _yakin(
                  'Beli $jumlahAman slot anggota seharga ${ribuan(biaya)} Kyrstal dari kas clan?',
                  labelYa: 'Beli',
                  bahaya: false,
                )) {
                  return;
                }
                setState(() => _memprosesSlot = true);
                final ok = await _kirim(
                  () => context.read<AppState>().cloud.buyClanSlots(
                    _id,
                    jumlahAman,
                  ),
                );
                if (ok) {
                  _pesan(
                    'Slot anggota bertambah $jumlahAman. Kapasitas ${c.maxMembers + jumlahAman}',
                  );
                  setState(() => _slot = 1);
                }
                if (mounted) setState(() => _memprosesSlot = false);
              },
            ),
          ],
        ],
      ),
    );
  }

  // -------------------------------------------------------------------------
  // Persetujuan / Tinjauan / Undang
  // -------------------------------------------------------------------------

  Widget _kartuOrang({
    required String nama,
    required String avatar,
    required String sub,
    String? pesan,
    required List<Widget> tombol,
  }) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(20),
      gradient: const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0x1F8A70F2), Color(0x08FFFFFF)],
      ),
      border: Border.all(color: const Color(0x1AFFFFFF)),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: [
        Row(
          children: [
            _avatar(avatar, 44),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    nama,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: K.text,
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  Text(
                    sub,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: K.muted, fontSize: 12),
                  ),
                ],
              ),
            ),
          ],
        ),
        if (pesan != null && pesan.isNotEmpty)
          Text(
            pesan,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: K.text, fontSize: 13),
          ),
        Row(spacing: 8, children: tombol),
      ],
    ),
  );

  Widget _tabPersetujuan() {
    if (_memuat && _requests.isEmpty) {
      return const Text(
        'Memuat...',
        style: TextStyle(color: K.muted, fontSize: 13.5),
      );
    }
    if (_requests.isEmpty) {
      return const Text(
        'Tidak ada permintaan.',
        style: TextStyle(color: K.muted, fontSize: 13.5),
      );
    }
    return Column(
      spacing: 8,
      children: [
        for (final r in _requests)
          _kartuOrang(
            nama: r.name,
            avatar: r.avatarUrl,
            sub: [
              if (r.username.isNotEmpty) '@${r.username}',
              waktuRelatifClan(r.createdAt),
            ].join(' · '),
            pesan: r.note,
            tombol: [
              Expanded(
                child: TombolKecilClan(
                  'Tolak',
                  latar: K.secondary,
                  teks: K.text,
                  lebarPenuh: true,
                  onTap: () => _kirim(
                    () => context.read<AppState>().cloud.decideClanRequest(
                      _id,
                      r.id,
                      false,
                    ),
                    sukses: 'Ditolak',
                  ),
                ),
              ),
              Expanded(
                child: TombolKecilClan(
                  'Setujui',
                  lebarPenuh: true,
                  onTap: () => _kirim(
                    () => context.read<AppState>().cloud.decideClanRequest(
                      _id,
                      r.id,
                      true,
                    ),
                    sukses: '${r.name} diterima',
                  ),
                ),
              ),
            ],
          ),
      ],
    );
  }

  Widget _tabTinjauan() {
    if (_memuat && _kicks.isEmpty) {
      return const Text(
        'Memuat daftar permintaan...',
        style: TextStyle(color: K.muted, fontSize: 13.5),
      );
    }
    if (_kicks.isEmpty) {
      return const Text(
        'Tidak ada permintaan kick.',
        style: TextStyle(color: K.muted, fontSize: 13.5),
      );
    }
    return Column(
      spacing: 8,
      children: [
        for (final r in _kicks)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: K.kartuTipis,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 8,
              children: [
                Row(
                  children: [
                    _avatar(r.targetAvatar, 34),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            r.name,
                            style: const TextStyle(
                              color: K.text,
                              fontSize: 14,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          Text(
                            'Diajukan oleh ${r.requesterName} · ${waktuRelatifClan(r.createdAt)}',
                            style: const TextStyle(
                              color: K.muted,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                Row(
                  spacing: 8,
                  children: [
                    Expanded(
                      child: TombolKecilClan(
                        'Setujui Kick',
                        latar: K.destructive,
                        lebarPenuh: true,
                        onTap: () => _kirim(
                          () => context.read<AppState>().cloud.reviewClanKick(
                            _id,
                            r.id,
                            true,
                          ),
                          sukses: 'Anggota dikeluarkan',
                        ),
                      ),
                    ),
                    Expanded(
                      child: TombolKecilClan(
                        'Tolak',
                        latar: K.secondary,
                        teks: K.text,
                        lebarPenuh: true,
                        onTap: () => _kirim(
                          () => context.read<AppState>().cloud.reviewClanKick(
                            _id,
                            r.id,
                            false,
                          ),
                          sukses: 'Permintaan ditolak',
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _tabUndang() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 10,
      children: [
        const Text(
          'Hanya teman yang belum punya clan yang bisa diundang.',
          style: TextStyle(color: K.muted, fontSize: 13),
        ),
        if (_memuat && _candidates.isEmpty)
          const Text(
            'Memuat daftar teman...',
            style: TextStyle(color: K.muted, fontSize: 13.5),
          )
        else if (_candidates.isEmpty)
          const Text(
            'Belum ada teman yang bisa diundang.',
            style: TextStyle(color: K.muted, fontSize: 13.5),
          )
        else
          for (final c in _candidates)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: K.kartuTipis,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Row(
                children: [
                  _avatar(c.avatarUrl, 46, c.id),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          c.name,
                          style: const TextStyle(
                            color: K.text,
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        if (c.username.isNotEmpty)
                          Text(
                            '@${c.username}',
                            style: const TextStyle(
                              color: K.muted,
                              fontSize: 12.5,
                            ),
                          ),
                      ],
                    ),
                  ),
                  TombolKecilClan(
                    'Undang',
                    onTap: () => _kirim(
                      () => context.read<AppState>().cloud.inviteToClan(
                        _id,
                        c.id,
                      ),
                      sukses: 'Undangan terkirim ke ${c.name}',
                    ),
                  ),
                ],
              ),
            ),
      ],
    );
  }

  // -------------------------------------------------------------------------
  // Blacklist (KelolaBlacklist)
  // -------------------------------------------------------------------------

  void _jadwalCariHitam() {
    _cariTimer?.cancel();
    final kata = _cariHitam.text.trim().replaceFirst(RegExp(r'^@'), '');
    if (kata.length < 2) {
      setState(() {
        _hasilHitam = const [];
        _mencariHitam = false;
      });
      return;
    }
    setState(() => _mencariHitam = true);
    _cariTimer = Timer(const Duration(milliseconds: 350), () async {
      try {
        final data = objectOf(
          (await context.read<AppState>().cloud.call(
            'GET',
            '/clan/$_id/blacklist/search',
            query: {'q': kata},
          ))['data'],
        );
        if (mounted) {
          setState(() {
            _hasilHitam = objectsOf(data['items']).toList();
            _mencariHitam = false;
          });
        }
      } catch (_) {
        if (mounted) {
          setState(() {
            _hasilHitam = const [];
            _mencariHitam = false;
          });
        }
      }
    });
  }

  Widget _tabBlacklist() {
    final kata = _cariHitam.text.trim().replaceFirst(RegExp(r'^@'), '');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: [
        TextField(
          controller: _cariHitam,
          maxLines: 1,
          inputFormatters: [LengthLimitingTextInputFormatter(40)],
          decoration: _kolom('Cari ID atau username'),
          onChanged: (_) {
            setState(() {});
            _jadwalCariHitam();
          },
        ),
        if (kata.length >= 2) ...[
          if (_mencariHitam && _hasilHitam.isEmpty)
            const Text(
              'Mencari...',
              style: TextStyle(color: K.muted, fontSize: 13.5),
            )
          else if (_hasilHitam.isEmpty)
            const Text(
              'Tidak ditemukan.',
              style: TextStyle(color: K.muted, fontSize: 13.5),
            )
          else
            for (final u in _hasilHitam)
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: K.kartuTipis,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Row(
                  children: [
                    _avatar(textOf(u['avatar_url']), 38, textOf(u['user_id'])),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            textOf(u['name'], 'Pengguna'),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: K.text,
                              fontSize: 14,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          Text(
                            [
                                  if (textOf(u['username']).isNotEmpty)
                                    '@${textOf(u['username'])}',
                                  if (textOf(u['role']).isNotEmpty)
                                    labelRoleClan(textOf(u['role'])),
                                ].join(' · ').isEmpty
                                ? textOf(u['user_id'])
                                : [
                                    if (textOf(u['username']).isNotEmpty)
                                      '@${textOf(u['username'])}',
                                    if (textOf(u['role']).isNotEmpty)
                                      labelRoleClan(textOf(u['role'])),
                                  ].join(' · '),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: K.muted,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (u['blacklisted'] == true)
                      const Text(
                        'Diblacklist',
                        style: TextStyle(
                          color: K.muted,
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                        ),
                      )
                    else if (u['can_blacklist'] == true)
                      TombolKecilClan(
                        'Blacklist',
                        latar: K.destructive,
                        onTap: () async {
                          final nama = textOf(u['name'], 'Pengguna');
                          if (!await _yakin(
                            'Blacklist $nama?',
                            teks: textOf(u['role']).isNotEmpty
                                ? 'Dikeluarkan dari clan dan tidak bisa bergabung lagi.'
                                : 'Tidak bisa bergabung ke clan ini.',
                            labelYa: 'Blacklist',
                          )) {
                            return;
                          }
                          await _kirim(
                            () => context
                                .read<AppState>()
                                .cloud
                                .call(
                                  'POST',
                                  '/clan/$_id/blacklist',
                                  body: {
                                    'user_id': textOf(u['user_id']),
                                    'reason': '',
                                  },
                                )
                                .then((_) {}),
                            sukses: '$nama diblacklist',
                          );
                          _jadwalCariHitam();
                        },
                      ),
                  ],
                ),
              ),
        ],
        if (_blacklist.isNotEmpty || _memuat)
          const Padding(
            padding: EdgeInsets.only(top: 6),
            child: Text(
              'BLACKLIST',
              style: TextStyle(
                color: K.muted,
                fontSize: 12,
                fontWeight: FontWeight.w900,
                letterSpacing: .8,
              ),
            ),
          ),
        if (_memuat && _blacklist.isEmpty)
          const Text(
            'Memuat...',
            style: TextStyle(color: K.muted, fontSize: 13.5),
          )
        else if (_blacklist.isEmpty && kata.length < 2)
          const Text(
            'Blacklist kosong.',
            style: TextStyle(color: K.muted, fontSize: 13.5),
          )
        else
          for (final b in _blacklist)
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: K.kartuTipis,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Row(
                children: [
                  _avatar(textOf(b['avatar_url']), 38, textOf(b['user_id'])),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          textOf(b['name'], 'Pengguna'),
                          style: const TextStyle(
                            color: K.text,
                            fontSize: 14,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Text(
                          '${textOf(b['reason']).isNotEmpty ? '${textOf(b['reason'])} · ' : ''}${waktuRelatifClan(textOf(b['created_at']))}',
                          style: const TextStyle(color: K.muted, fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                  TombolKecilClan(
                    'Cabut',
                    latar: K.secondary,
                    teks: K.text,
                    onTap: () => _kirim(
                      () => context
                          .read<AppState>()
                          .cloud
                          .call(
                            'POST',
                            '/clan/$_id/blacklist/remove',
                            body: {'user_id': textOf(b['user_id'])},
                          )
                          .then((_) {}),
                      sukses:
                          'Blacklist ${textOf(b['name'], 'Pengguna')} dicabut',
                    ),
                  ),
                ],
              ),
            ),
      ],
    );
  }

  // -------------------------------------------------------------------------
  // Lainnya (Info Role, transfer, hapus/keluar)
  // -------------------------------------------------------------------------

  Widget _transfer() {
    final saya = context.read<AppState>().user?.id;
    final calon = _calon;
    if (calon == null) {
      final lain = _anggota.where((m) => m.userId != saya).toList();
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 8,
        children: [
          const Text(
            'Cari anggota yang akan menjadi Leader baru.',
            style: TextStyle(color: K.muted, fontSize: 13.5),
          ),
          if (lain.isEmpty)
            const Text(
              'Belum ada anggota lain.',
              style: TextStyle(color: K.muted, fontSize: 13.5),
            ),
          for (final m in lain)
            Material(
              color: K.kartuTipis,
              borderRadius: BorderRadius.circular(16),
              child: InkWell(
                borderRadius: BorderRadius.circular(16),
                onTap: () => setState(() {
                  _calon = m;
                  _paham = false;
                }),
                child: Padding(
                  padding: const EdgeInsets.all(10),
                  child: Row(
                    children: [
                      _avatar(m.avatarUrl, 34, m.userId),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          spacing: 4,
                          children: [
                            Text(
                              m.name,
                              style: const TextStyle(
                                color: K.text,
                                fontSize: 14,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            ChipRoleClan(m.role),
                          ],
                        ),
                      ),
                      const Icon(
                        KyoraIcons.chevronRight,
                        size: 18,
                        color: K.muted,
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 12,
      children: [
        const Text(
          'Konfirmasi Pindah Leader',
          style: TextStyle(
            color: K.text,
            fontSize: 14,
            fontWeight: FontWeight.bold,
          ),
        ),
        Row(
          children: [
            _avatar(calon.avatarUrl, 44, calon.userId),
            const SizedBox(width: 10),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  calon.name,
                  style: const TextStyle(
                    color: K.text,
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                Text(
                  'Akan menjadi Leader clan ${clan.name}.',
                  style: const TextStyle(color: K.muted, fontSize: 13),
                ),
              ],
            ),
          ],
        ),
        InkWell(
          onTap: () => setState(() => _paham = !_paham),
          child: Row(
            children: [
              Checkbox(
                value: _paham,
                onChanged: (v) => setState(() => _paham = v ?? false),
              ),
              const Expanded(
                child: Text(
                  'Saya paham kepemimpinan akan berpindah dan saya turun menjadi Officer.',
                  style: TextStyle(color: K.text, fontSize: 13.5),
                ),
              ),
            ],
          ),
        ),
        Row(
          spacing: 8,
          children: [
            Expanded(
              child: TombolKecilClan(
                'Batal',
                latar: K.secondary,
                teks: K.text,
                lebarPenuh: true,
                onTap: () => setState(() {
                  _calon = null;
                  _paham = false;
                }),
              ),
            ),
            Expanded(
              child: TombolKecilClan(
                'Pindahkan Leader',
                latar: _paham ? K.destructive : K.secondary,
                lebarPenuh: true,
                onTap: () async {
                  if (!_paham) return;
                  final ok = await _kirim(
                    () => context
                        .read<AppState>()
                        .cloud
                        .call(
                          'POST',
                          '/clan/$_id/transfer',
                          body: {'user_id': calon.userId},
                        )
                        .then((_) {}),
                    sukses: 'Kepemimpinan dipindahkan ke ${calon.name}',
                  );
                  if (ok && mounted) setState(() => _calon = null);
                },
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _tabLainnya() {
    final c = clan;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 14,
      children: [
        MenuKelolaClan(
          label: 'Info Role',
          ikon: Icons.workspace_premium_rounded,
          sub: 'Tugas & kemampuan tiap role clan',
          onTap: () => tampilInfoRoleClan(context, _role),
        ),
        if (_pemilik) ...[
          const Text(
            'Pindah Pemilik Clan',
            style: TextStyle(
              color: K.text,
              fontSize: 14,
              fontWeight: FontWeight.w800,
            ),
          ),
          _transfer(),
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
          TombolKecilClan(
            'Hapus clan ${c.name}',
            latar: K.destructive,
            lebarPenuh: true,
            onTap: () async {
              if (!await _yakin(
                'Hapus clan ${c.name} secara permanen? Tindakan ini tidak bisa dibatalkan.',
              )) {
                return;
              }
              final ok = await _kirim(
                () => context
                    .read<AppState>()
                    .cloud
                    .call('POST', '/clan/$_id/disband')
                    .then((_) {}),
                sukses: 'Clan berhasil dihapus',
                muatUlang: false,
              );
              if (ok) widget.onLeftOrDisbanded?.call();
            },
          ),
        ] else ...[
          const Text(
            'Jeda 24 jam khusus untuk kembali ke clan ini setelah keluar.',
            style: TextStyle(color: K.muted, fontSize: 13.5),
          ),
          TombolKecilClan(
            'Keluar dari ${c.name}',
            latar: K.destructive,
            lebarPenuh: true,
            onTap: () async {
              if (!await _yakin('Keluar dari clan ${c.name}?')) return;
              final ok = await _kirim(
                () => context.read<AppState>().cloud.leaveClan(_id),
                muatUlang: false,
              );
              if (ok) widget.onLeftOrDisbanded?.call();
            },
          ),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return switch (widget.tab) {
      'aktivitas' => SizedBox(
        height: MediaQuery.sizeOf(context).height * .72,
        child: PanelAktivitasClan(clanId: _id),
      ),
      'profil' => _tabProfil(),
      'join' => _tabJoin(),
      'persetujuan' => _tabPersetujuan(),
      'role' => _tabRole(),
      'slot' => _tabSlot(),
      'tinjauan' => _tabTinjauan(),
      'undang' => _tabUndang(),
      'blacklist' => _tabBlacklist(),
      'lainnya' => _tabLainnya(),
      _ => _tabBadge(),
    };
  }
}
