import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/config.dart';
import '../../data/clan.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../theme.dart';
import '../widgets/clan_ui.dart';
import 'clan_badge_screen.dart';
import 'clan_beranda.dart';
import 'public_profile_screen.dart';
import '../widgets/common.dart';
import '../kyora_icons.dart';

/// Teks hadiah harian clan dari payload `daily-reward`:
/// `+X Kyrstal · +Y XP` (Kotlin `ClanBeranda`). XP disembunyikan bila
/// server lama tidak mengirim `reward_xp`.
String teksHadiahHarianClan(Json h) {
  final xp = intOf(h['reward_xp']);
  return 'Klaim harian +${ribuan(intOf(h['reward_kyrstal']))} Kyrstal'
      '${xp > 0 ? ' · +${ribuan(xp)} XP' : ''}';
}

/// Kepala halaman clan: plat, level, statistik, donasi, menu, pengumuman.
class ClanHome extends StatefulWidget {
  const ClanHome({
    super.key,
    required this.clanId,
    required this.member,
    required this.menu,
    this.onChanged,
  });
  final String clanId;
  final bool member;
  final List<(IconData, String, VoidCallback)> menu;

  /// Dipanggil setelah donasi/klaim agar daftar anggota ikut segar.
  final VoidCallback? onChanged;

  @override
  State<ClanHome> createState() => _ClanHomeState();
}

class _ClanHomeState extends State<ClanHome> {
  ClanProfile? _profil;
  Json? _harian;
  bool _sibuk = false, _gagal = false;

  @override
  void initState() {
    super.initState();
    _muat();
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
    try {
      final data = await context.read<AppState>().cloud.clanProfile(
        widget.clanId,
      );
      if (!mounted) return;
      final harian = widget.member
          ? await _panggil('GET', '/clan/${widget.clanId}/daily-reward')
          : null;
      if (!mounted) return;
      setState(() {
        _profil = data;
        _harian = harian;
        _gagal = false;
      });
    } catch (_) {
      if (mounted) setState(() => _gagal = true);
    }
  }

  Future<void> _kirim(String path, Json body) async {
    if (_sibuk) return;
    setState(() => _sibuk = true);
    final pesan = ScaffoldMessenger.of(context);
    try {
      await _panggil('POST', '/clan/${widget.clanId}/$path', body);
      await _muat();
    } catch (e) {
      pesan.showSnackBar(
        SnackBar(
          content: Text(e is AppFailure ? e.message : 'Belum bisa diproses.'),
        ),
      );
    }
    if (mounted) setState(() => _sibuk = false);
  }

  Future<void> _donasi() async {
    final berhasil = await tampilDialogDonasiClan(
      context,
      clanId: widget.clanId,
      statusHarian: _harian,
    );
    if (berhasil && mounted) {
      await _muat();
      widget.onChanged?.call();
    }
  }

  Widget _stat(String nilai, String label) => Expanded(
    child: Column(
      children: [
        FittedBox(
          child: Text(
            nilai,
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
          ),
        ),
        const SizedBox(height: 4),
        Text(label, style: const TextStyle(color: K.muted, fontSize: 12)),
      ],
    ),
  );

  Widget _donasiKartu(Json h) {
    final hari = intOf(h['today_donated']);
    final batas = intOf(h['daily_limit'], 100);
    final target = intOf(h['target_kyrstal']);
    final tunggu = intOf(h['claim_wait_seconds']);
    final diklaim = h['claimed'] == true;
    return KartuClan(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Donasi kamu hari ini',
                      style: TextStyle(color: K.muted, fontSize: 12),
                    ),
                    Text(
                      '${ribuan(hari)} / ${ribuan(batas)} Kyr',
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ],
                ),
              ),
              FilledButton(
                style: FilledButton.styleFrom(backgroundColor: biruClan),
                onPressed: _sibuk ? null : _donasi,
                child: const Text('Donasi'),
              ),
            ],
          ),
          const SizedBox(height: 10),
          BarClan(batas > 0 ? hari / batas : 0, warna: biruClan),
          if (target > 0) ...[
            const SizedBox(height: 8),
            Text(
              hari >= target
                  ? 'Target harian tercapai'
                  : 'Target ${intOf(h['daily_target_pct'])}% (${ribuan(target)}), kurang ${ribuan(target - hari)} lagi',
              style: const TextStyle(color: emasClan, fontSize: 12.5),
            ),
          ],
          const Divider(height: 24),
          Row(
            children: [
              const Icon(KyoraIcons.gift, color: K.muted),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  '${teksHadiahHarianClan(h)}\nGrade ${intOf(h['grade'])}, bonus ${intOf(h['grade_bonus_pct'])}%',
                  style: const TextStyle(fontSize: 12.5),
                ),
              ),
              FilledButton(
                style: tombolLembut,
                onPressed: _sibuk || diklaim || tunggu > 0
                    ? null
                    : () => _kirim('daily-reward/claim', {}),
                child: Text(
                  diklaim
                      ? 'Diklaim'
                      : tunggu > 0
                      ? '${tunggu ~/ 3600}j ${tunggu % 3600 ~/ 60}m'
                      : 'Klaim',
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final profil = _profil;
    if (profil == null) {
      return _gagal
          ? TextButton(
              onPressed: _muat,
              child: const Text('Gagal memuat. Coba lagi'),
            )
          : const LinearProgressIndicator();
    }
    final clan = profil.clan;
    final pengumuman = clan.bulletinText;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        HeroClan(
          profil: profil,
          onTap: () => openPage(
            context,
            ClanBadgeScreen(
              level: profil.clan.unlockAll
                  ? profil.clan.levelBadge
                  : profil.level,
              tag: profil.clan.tag,
              emblem: profil.clan.emblem,
              warnaHex: profil.clan.warnaHex,
            ),
          ),
        ),
        if (profil.topContributors.isNotEmpty) ...[
          const Text(
            'Kontributor Teratas',
            style: TextStyle(
              color: K.text,
              fontSize: 13,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 10),
          for (var i = 0; i < profil.topContributors.length && i < 3; i++)
            BarisKontributorClan(
              peringkat: i + 1,
              kontributor: profil.topContributors[i],
              clan: profil.clan,
              levelClan: profil.clan.unlockAll
                  ? profil.clan.levelBadge
                  : profil.level,
              onTap: () => openPage(
                context,
                PublicProfileScreen(userId: profil.topContributors[i].userId),
              ),
            ),
          const SizedBox(height: 2),
        ],
        KartuClan(
          child: Row(
            children: [
              _stat(
                '${ribuan(profil.memberCount)}/${ribuan(clan.maxMembers)}',
                'Anggota',
              ),
              _stat(
                profil.weeklyRank == null ? '-' : '#${profil.weeklyRank}',
                'Peringkat mingguan',
              ),
              _stat('${ribuan(profil.walletBalance)} Kyr', 'Treasury'),
            ],
          ),
        ),
        if (_harian != null) _donasiKartu(_harian!),
        if (widget.menu.isNotEmpty)
          KartuClan(
            padding: 10,
            child: LayoutBuilder(
              builder: (_, c) => Wrap(
                runSpacing: 12,
                children: [
                  for (final m in widget.menu)
                    SizedBox(
                      width: c.maxWidth / 4,
                      child: InkWell(
                        borderRadius: BorderRadius.circular(14),
                        onTap: m.$3,
                        child: Column(
                          children: [
                            IkonClan(m.$1),
                            const SizedBox(height: 6),
                            Text(
                              m.$2,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        if (pengumuman.isNotEmpty)
          KartuClan(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Pengumuman',
                  style: TextStyle(
                    color: emasClan,
                    fontWeight: FontWeight.w800,
                    fontSize: 12,
                  ),
                ),
                const SizedBox(height: 8),
                Text(pengumuman),
              ],
            ),
          ),
      ],
    );
  }
}
