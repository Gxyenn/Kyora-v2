import 'package:flutter/material.dart';

import '../../data/clan.dart';
import '../theme.dart';
import 'clan_kelola.dart';

/// Kelola Clan (`KelolaClanTab` Kotlin): setiap tab tampil sebagai halaman
/// penuh di bawah bilah tab ringkas. Tombol "Semua" membuka halaman penuh
/// berisi seluruh tab (Show All); "Sembunyikan" menutupnya kembali (Hide).
/// Di hub tampil tertanam (judul di AppBar hub), mandiri memakai Scaffold
/// sendiri.
class ClanManageScreen extends StatefulWidget {
  const ClanManageScreen({
    super.key,
    required this.clanId,
    required this.me,
    this.tertanam = false,
    this.onChanged,
    this.onLeftOrDisbanded,
    this.onOpenGacha,
  });
  final String clanId;
  final ClanMe me;
  final bool tertanam;
  final VoidCallback? onChanged, onLeftOrDisbanded, onOpenGacha;
  @override
  State<ClanManageScreen> createState() => _ClanManageScreenState();
}

const _ikonTab = <String, IconData>{
  'badge': Icons.shield_rounded,
  'aktivitas': Icons.timeline_rounded,
  'profil': Icons.edit_rounded,
  'join': Icons.login_rounded,
  'persetujuan': Icons.how_to_reg_rounded,
  'role': Icons.workspace_premium_rounded,
  'slot': Icons.group_add_rounded,
  'tinjauan': Icons.fact_check_rounded,
  'undang': Icons.person_add_rounded,
  'blacklist': Icons.block_rounded,
  'lainnya': Icons.more_horiz_rounded,
};

const _ketTab = <String, String>{
  'badge': 'Badge, emblem & warna clan',
  'aktivitas': 'Log aktivitas terbaru',
  'profil': 'Nama, tag & deskripsi clan',
  'join': 'Kebijakan gabung & level minimal',
  'persetujuan': 'Permintaan bergabung',
  'role': 'Atur jabatan anggota',
  'slot': 'Tambah kapasitas anggota',
  'tinjauan': 'Permintaan kick anggota',
  'undang': 'Undang teman ke clan',
  'blacklist': 'Daftar pengguna diblokir',
  'lainnya': 'Info role, pindah & hapus clan',
};

class _ClanManageScreenState extends State<ClanManageScreen> {
  String _tab = 'badge';
  bool _semua = false;

  @override
  Widget build(BuildContext context) {
    final tabs = tabKelolaClan(
      permissions: widget.me.permissions,
      role: widget.me.role,
    );
    if (!tabs.any((t) => t.$1 == _tab)) _tab = 'badge';
    final isi = _semua
        ? _SemuaTabKelola(
            tabs: tabs,
            aktif: _tab,
            onPilih: (kode) => setState(() {
              _tab = kode;
              _semua = false;
            }),
            onTutup: () => setState(() => _semua = false),
          )
        : Column(
            children: [
              _BilahTabKelola(
                tabs: tabs,
                aktif: _tab,
                onPilih: (kode) => setState(() => _tab = kode),
                onSemua: () => setState(() => _semua = true),
              ),
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 120),
                  child: ClanKelola(
                    clanId: widget.clanId,
                    me: widget.me,
                    tab: _tab,
                    onChanged: widget.onChanged,
                    onLeftOrDisbanded: widget.onLeftOrDisbanded,
                    onOpenGacha: widget.onOpenGacha,
                  ),
                ),
              ),
            ],
          );
    if (widget.tertanam) return isi;
    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(title: const Text('Kelola Clan')),
      body: isi,
    );
  }
}

/// Bilah tab ringkas: chip ikon+label yang bisa digeser, ditambah tombol
/// "Semua" untuk membuka halaman penuh seluruh tab.
class _BilahTabKelola extends StatelessWidget {
  const _BilahTabKelola({
    required this.tabs,
    required this.aktif,
    required this.onPilih,
    required this.onSemua,
  });
  final List<(String, String)> tabs;
  final String aktif;
  final ValueChanged<String> onPilih;
  final VoidCallback onSemua;

  @override
  Widget build(BuildContext context) {
    final diam = MediaQuery.disableAnimationsOf(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 4),
      child: Row(
        spacing: 8,
        children: [
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              clipBehavior: Clip.none,
              child: Row(
                spacing: 8,
                children: [
                  for (final (kode, label) in tabs)
                    Semantics(
                      button: true,
                      selected: aktif == kode,
                      label: 'Tab $label',
                      child: AnimatedContainer(
                        duration: diam
                            ? Duration.zero
                            : const Duration(milliseconds: 220),
                        constraints: const BoxConstraints(minWidth: 72),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(18),
                          color: aktif == kode ? null : K.kartuTipis,
                          gradient: aktif == kode
                              ? LinearGradient(
                                  begin: Alignment.topLeft,
                                  end: Alignment.bottomRight,
                                  colors: [K.accent, K.action],
                                )
                              : null,
                          border: Border.all(
                            color: aktif == kode
                                ? Colors.white.withValues(alpha: .18)
                                : K.hairline,
                          ),
                        ),
                        child: Material(
                          type: MaterialType.transparency,
                          child: InkWell(
                            borderRadius: BorderRadius.circular(18),
                            onTap: () => onPilih(kode),
                            child: Padding(
                              padding: const EdgeInsets.fromLTRB(12, 10, 12, 9),
                              child: Column(
                                spacing: 5,
                                children: [
                                  Icon(
                                    _ikonTab[kode] ?? Icons.tune_rounded,
                                    size: 20,
                                    color: aktif == kode
                                        ? Colors.white
                                        : K.accent,
                                  ),
                                  Text(
                                    label,
                                    maxLines: 1,
                                    style: TextStyle(
                                      color: aktif == kode
                                          ? Colors.white
                                          : K.muted,
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          Semantics(
            button: true,
            label: 'Tampilkan semua tab',
            child: Material(
              color: K.kartuTipis,
              borderRadius: BorderRadius.circular(16),
              child: InkWell(
                borderRadius: BorderRadius.circular(16),
                onTap: onSemua,
                child: Container(
                  width: 52,
                  height: 58,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: K.hairline),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    spacing: 4,
                    children: [
                      Icon(Icons.grid_view_rounded, size: 19, color: K.accent),
                      const Text(
                        'Semua',
                        maxLines: 1,
                        style: TextStyle(
                          color: K.muted,
                          fontSize: 9.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Halaman penuh "Semua Tab Kelola": semua tab yang diizinkan tampil
/// sebagai kartu, ketuk untuk membuka tabnya sebagai halaman penuh.
class _SemuaTabKelola extends StatelessWidget {
  const _SemuaTabKelola({
    required this.tabs,
    required this.aktif,
    required this.onPilih,
    required this.onTutup,
  });
  final List<(String, String)> tabs;
  final String aktif;
  final ValueChanged<String> onPilih;
  final VoidCallback onTutup;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
        child: Row(
          children: [
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Semua Tab Kelola',
                    style: TextStyle(
                      color: K.text,
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  SizedBox(height: 2),
                  Text(
                    'Pilih bagian untuk dibuka sebagai halaman penuh',
                    style: TextStyle(color: K.muted, fontSize: 12),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Semantics(
              button: true,
              label: 'Sembunyikan semua tab',
              child: Material(
                color: K.secondary,
                borderRadius: BorderRadius.circular(50),
                child: InkWell(
                  borderRadius: BorderRadius.circular(50),
                  onTap: onTutup,
                  child: const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 13, vertical: 9),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      spacing: 5,
                      children: [
                        Icon(Icons.visibility_off_rounded, size: 16, color: K.text),
                        Text(
                          'Sembunyikan',
                          style: TextStyle(
                            color: K.text,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
      Expanded(
        child: GridView.builder(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 120),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2,
            crossAxisSpacing: 10,
            mainAxisSpacing: 10,
            mainAxisExtent: 112,
          ),
          itemCount: tabs.length,
          itemBuilder: (_, i) {
            final (kode, label) = tabs[i];
            final terpilih = kode == aktif;
            return Semantics(
              button: true,
              label: 'Buka tab $label',
              child: Material(
                color: Colors.transparent,
                borderRadius: BorderRadius.circular(20),
                child: Ink(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(20),
                    color: terpilih ? null : K.kartuTipis,
                    gradient: terpilih
                        ? LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [
                              K.accent.withValues(alpha: .34),
                              K.action.withValues(alpha: .16),
                            ],
                          )
                        : null,
                    border: Border.all(
                      color: terpilih
                          ? K.accent.withValues(alpha: .55)
                          : K.hairline,
                    ),
                  ),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(20),
                    onTap: () => onPilih(kode),
                    child: Padding(
                      padding: const EdgeInsets.all(13),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Container(
                                width: 36,
                                height: 36,
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  color: K.accent.withValues(alpha: .18),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Icon(
                                  _ikonTab[kode] ?? Icons.tune_rounded,
                                  size: 19,
                                  color: K.accent,
                                ),
                              ),
                              const Spacer(),
                              if (terpilih)
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    color: K.success.withValues(alpha: .18),
                                    borderRadius: BorderRadius.circular(50),
                                  ),
                                  child: const Text(
                                    'Aktif',
                                    style: TextStyle(
                                      color: K.success,
                                      fontSize: 9.5,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                )
                              else
                                Icon(
                                  Icons.chevron_right_rounded,
                                  size: 18,
                                  color: K.muted.withValues(alpha: .7),
                                ),
                            ],
                          ),
                          const Spacer(),
                          Text(
                            label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: K.text,
                              fontSize: 13.5,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            _ketTab[kode] ?? '',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: K.muted,
                              fontSize: 10.5,
                              height: 1.25,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    ],
  );
}
