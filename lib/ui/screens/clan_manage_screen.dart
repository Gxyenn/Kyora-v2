import 'package:flutter/material.dart';

import '../../data/clan.dart';
import '../theme.dart';
import '../widgets/clan_gaya.dart';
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
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: 12,
                    children: [
                      Text(
                        _ketTab[_tab] ?? '',
                        style: const TextStyle(color: K.muted, fontSize: 12),
                      ),
                      ClanKelola(
                        key: ValueKey(widget.clanId),
                        clanId: widget.clanId,
                        me: widget.me,
                        tab: _tab,
                        onChanged: widget.onChanged,
                        onLeftOrDisbanded: widget.onLeftOrDisbanded,
                        onOpenGacha: widget.onOpenGacha,
                      ),
                    ],
                  ),
                ),
              ),
            ],
          );
    if (widget.tertanam) return isi;
    return ScaffoldClan(
      backgroundColor: Colors.transparent,
      appBar: AppBar(title: const Text('Kelola Clan')),
      body: isi,
    );
  }
}

/// Bilah tab Kelola gaya baru: pil ikon + label yang bisa digeser,
/// aktif tint aksen, ditambah pil "Semua" seukuran untuk membuka
/// halaman penuh seluruh tab. Satu bahasa visual dengan tab komentar
/// dan sheet pemutar.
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

  Widget _pil({
    required IconData ikon,
    required String label,
    required bool terpilih,
    required VoidCallback onTap,
    required String semantics,
  }) => Semantics(
    button: true,
    selected: terpilih,
    label: semantics,
    child: Material(
      color: terpilih
          ? K.accent.withValues(alpha: .26)
          : Colors.white.withValues(alpha: .05),
      borderRadius: BorderRadius.circular(50),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Container(
          height: 44,
          padding: const EdgeInsets.symmetric(horizontal: 15),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 7,
            children: [
              Icon(ikon, size: 17, color: terpilih ? Colors.white : K.accent),
              Text(
                label,
                maxLines: 1,
                softWrap: false,
                style: TextStyle(
                  color: terpilih ? Colors.white : K.muted,
                  fontSize: 12,
                  fontWeight: terpilih ? FontWeight.w800 : FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 8, 16, 6),
    child: Row(
      spacing: 8,
      children: [
        Expanded(
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              spacing: 8,
              children: [
                for (final (kode, label) in tabs)
                  _pil(
                    ikon: _ikonTab[kode] ?? Icons.tune_rounded,
                    label: label,
                    terpilih: aktif == kode,
                    onTap: () => onPilih(kode),
                    semantics: 'Tab $label',
                  ),
              ],
            ),
          ),
        ),
        _pil(
          ikon: Icons.grid_view_rounded,
          label: 'Semua',
          terpilih: false,
          onTap: onSemua,
          semantics: 'Tampilkan semua tab',
        ),
      ],
    ),
  );
}

/// Halaman penuh "Semua Tab Kelola": daftar baris kaca, ketuk untuk
/// membuka tabnya sebagai halaman penuh.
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
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
        child: Row(
          children: [
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 2,
                children: [
                  Text(
                    'Semua Tab Kelola',
                    style: TextStyle(
                      color: K.text,
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -.2,
                    ),
                  ),
                  Text(
                    'Pilih bagian untuk dibuka',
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
                color: Colors.white.withValues(alpha: .06),
                borderRadius: BorderRadius.circular(50),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: onTutup,
                  child: const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 13, vertical: 9),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      spacing: 5,
                      children: [
                        Icon(
                          Icons.visibility_off_rounded,
                          size: 16,
                          color: K.text,
                        ),
                        Text(
                          'Sembunyikan',
                          style: TextStyle(
                            color: K.text,
                            fontSize: 11,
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
        child: ListView.builder(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 120),
          itemCount: tabs.length,
          itemBuilder: (_, i) {
            final (kode, label) = tabs[i];
            final terpilih = kode == aktif;
            return Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Semantics(
                button: true,
                selected: terpilih,
                label: 'Buka tab $label',
                child: Container(
                  decoration: terpilih
                      ? GayaClan.kartuUtama()
                      : GayaClan.kartu(),
                  child: Material(
                    type: MaterialType.transparency,
                    borderRadius: BorderRadius.circular(GayaClan.radiusKartu),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: () => onPilih(kode),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 12,
                        ),
                        child: Row(
                          spacing: 12,
                          children: [
                            Container(
                              width: 40,
                              height: 40,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: K.accent.withValues(alpha: .16),
                                borderRadius: BorderRadius.circular(
                                  GayaClan.radiusKontrol,
                                ),
                              ),
                              child: Icon(
                                _ikonTab[kode] ?? Icons.tune_rounded,
                                size: 19,
                                color: K.accent,
                              ),
                            ),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                spacing: 2,
                                children: [
                                  Text(
                                    label,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: K.text,
                                      fontSize: 14,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                  Text(
                                    _ketTab[kode] ?? '',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: K.muted,
                                      fontSize: 11,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            if (terpilih)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 9,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: K.success.withValues(alpha: .16),
                                  borderRadius: BorderRadius.circular(50),
                                ),
                                child: const Text(
                                  'Aktif',
                                  style: TextStyle(
                                    color: K.success,
                                    fontSize: 10,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              )
                            else
                              Icon(
                                Icons.chevron_right_rounded,
                                size: 19,
                                color: K.muted.withValues(alpha: .7),
                              ),
                          ],
                        ),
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
