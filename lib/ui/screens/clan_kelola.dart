import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/config.dart';
import '../../data/clan.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../theme.dart';
import '../widgets/clan_ui.dart';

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
  const ClanKelola({super.key, required this.clanId, required this.view, required this.tab});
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

  @override
  void dispose() {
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
      if (!mounted) return;
      setState(() {
        _config = config;
        _koleksi = koleksi;
        _clan = objectOf(me['clan']);
        _pemilik = objectOf(me['membership'])['is_owner'] == true;
        _anggota = anggota;
        _blacklist = blacklist.toList();
        _memuat = false;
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

  Future<void> _simpan(Json perubahan) async {
    if (await _kirim('PATCH', '/clan/$_id', perubahan)) await _muat();
  }

  Future<void> _aksi(String path, [Json? body]) async {
    if (await _kirim('POST', '/clan/$_id/$path', body)) await _muat();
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

  Future<bool> _yakin(String judul) async =>
      await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: Text(judul),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('Batal'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(c, true),
              child: const Text('Ya'),
            ),
          ],
        ),
      ) ??
      false;

  Future<String?> _isian(String judul, String awal, int maks) {
    var teks = awal;
    return showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(judul),
        content: TextFormField(
          initialValue: awal,
          maxLength: maks,
          autofocus: true,
          onChanged: (v) => teks = v,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: const Text('Batal'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(c, teks.trim()),
            child: const Text('Simpan'),
          ),
        ],
      ),
    );
  }

  Widget _baris(
    String judul,
    String nilai,
    VoidCallback onTap, [
    IconData ikon = Icons.edit_rounded,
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
    trailing: const Icon(Icons.chevron_right_rounded, color: K.muted),
    onTap: _sibuk ? null : onTap,
  );

  Widget _ubahTeks(String judul, String kunci, int maks) =>
      _baris(judul, textOf(_clan[kunci], '-'), () async {
        final v = await _isian(judul, textOf(_clan[kunci]), maks);
        if (v == null || v == textOf(_clan[kunci])) return;
        // Ganti nama/tag dipotong dari kas clan, jadi dikonfirmasi dulu.
        if (kunci != 'description' &&
            !await _yakin('Ganti $judul? 10.000 Kyr diambil dari kas clan.')) {
          return;
        }
        await _simpan({kunci: v});
      });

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
        icon: const Icon(Icons.add_rounded),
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
    await _simpan({'min_level': v});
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
                ActionChip(label: Text('$n'), onPressed: () => _aturSlot(n, sisa)),
          ],
        ),
        const SizedBox(height: 10),
        FilledButton(
          onPressed: _sibuk || _slot < 1
              ? null
              : () async {
                  if (await _yakin('Beli $jumlah slot seharga $total Kyrstal?')) {
                    await _aksi('member-slots', {'amount': jumlah});
                  }
                },
          child: Text('Beli $jumlah slot · $total Kyrstal'),
        ),
      ],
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
        if (widget.tab == 2 && !_boleh('manage_wallet') && !_boleh('edit_settings'))
          const Text('Kamu belum punya izin upgrade clan.'),
        if (widget.tab == 3 && !_pemilik)
          const Text('Pengaturan ini khusus pemilik clan.'),
        if (widget.tab == 0 && _boleh('edit_clan'))
          _seksi(
            'Profil clan',
            'Nama, tag, deskripsi, level minimal',
            Icons.shield_rounded,
            [
              _ubahTeks('Nama', 'name', 24),
              _ubahTeks('Tag', 'tag', 6),
              _ubahTeks('Deskripsi', 'description', 300),
              _angka(
                'Level akun minimal',
                intOf(_clan['min_level']).clamp(1, 99995),
                5,
                1,
                99995,
                (v) => _simpan({'min_level': v}),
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
                  onTap: _sibuk
                      ? null
                      : () => _simpan({'membership_type': o.$1}),
                ),
            ],
          ),
        if (widget.tab == 0 && const ['leader', 'vice'].contains(role))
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
                      ? Icon(Icons.check_circle_rounded, color: K.accent)
                      : null,
                  onTap: _sibuk || i.equipped
                      ? null
                      : () => _aksi('gacha/equip', {'item_id': i.id}),
                ),
            ],
          ),
        if (widget.tab == 0 &&
            _clan['unlock_all'] == true &&
            const ['leader', 'vice'].contains(role))
          _seksi(
            'Badge clan',
            'Pilih tampilan badge',
            Icons.military_tech_rounded,
            [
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
        if (widget.tab == 3 && _pemilik)
          _seksi(
            'Pemilik clan',
            'Pindah pemilik atau hapus clan',
            Icons.key_rounded,
            [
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
              TextButton(
                onPressed: _sibuk
                    ? null
                    : () async {
                        if (await _yakin('Hapus clan secara permanen?') &&
                            await _kirim('POST', '/clan/$_id/disband') &&
                            context.mounted) {
                          Navigator.pop(context);
                        }
                      },
                child: const Text(
                  'Hapus clan',
                  style: TextStyle(color: K.rose),
                ),
              ),
            ],
          ),
      ],
    );
  }
}
