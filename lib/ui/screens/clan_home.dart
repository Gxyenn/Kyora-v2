import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/config.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../theme.dart';
import '../widgets/clan_ui.dart';
import 'clan_badge_screen.dart';

/// Kepala halaman clan: plat, level, statistik, donasi, menu, pengumuman.
class ClanHome extends StatefulWidget {
  const ClanHome({
    super.key,
    required this.clanId,
    required this.member,
    required this.menu,
  });
  final String clanId;
  final bool member;
  final List<(IconData, String, VoidCallback)> menu;

  @override
  State<ClanHome> createState() => _ClanHomeState();
}

class _ClanHomeState extends State<ClanHome> {
  Json? _data, _harian;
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
      final data = await _panggil('GET', '/clan/${widget.clanId}/profile');
      if (!mounted) return;
      final harian = widget.member
          ? await _panggil('GET', '/clan/${widget.clanId}/daily-reward')
          : null;
      if (!mounted) return;
      setState(() {
        _data = data;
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
    var teks = '';
    final jumlah = await showDialog<int>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Donasi Kyrstal'),
        content: TextField(
          autofocus: true,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(hintText: 'Jumlah'),
          onChanged: (v) => teks = v,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: const Text('Batal'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(c, int.tryParse(teks)),
            child: const Text('Donasi'),
          ),
        ],
      ),
    );
    if (jumlah == null || jumlah <= 0 || !mounted) return;
    await _kirim('donate', {
      'amount': jumlah,
      'note': '',
      'idempotency_key': 'donate-${DateTime.now().microsecondsSinceEpoch}',
    });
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
              const Icon(Icons.card_giftcard_rounded, color: K.muted),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Klaim harian ${ribuan(intOf(h['reward_kyrstal']))} Kyr\nGrade ${intOf(h['grade'])}, bonus ${intOf(h['grade_bonus_pct'])}%',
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
    final d = _data;
    if (d == null) {
      return _gagal
          ? TextButton(
              onPressed: _muat,
              child: const Text('Gagal memuat. Coba lagi'),
            )
          : const LinearProgressIndicator();
    }
    final clan = objectOf(d['clan']);
    final p = objectOf(d['progression']);
    final level = intOf(p['level'], 1);
    final warna = warnaHexClan(textOf(clan['equipped_color_hex']));
    final rank = intOf(d['weekly_rank']);
    final berikut = intOf(d['next_badge_level']);
    final progres = double.tryParse('${p['progress']}') ?? 0;
    final pengumuman = textOf(clan['bulletin_text']);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          textOf(clan['name']),
          style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w900),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Flexible(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: PlatClan(
                  tag: textOf(clan['tag']),
                  emblem: textOf(clan['equipped_emblem_icon']),
                  warna: warna,
                  level: level,
                ),
              ),
            ),
            const SizedBox(width: 12),
            ActionChip(
              label: Text('LEVEL $level'),
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => ClanBadgeScreen(level: level),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        Text(
          '${berikut > 0 ? 'Badge baru di Lv $berikut' : 'Badge tertinggi'} · ${ribuan(intOf(p['current_level_xp']))} XP',
          style: const TextStyle(color: K.muted, fontSize: 12),
        ),
        const SizedBox(height: 6),
        BarClan(progres > 1 ? progres / 100 : progres, warna: warna),
        const SizedBox(height: 14),
        KartuClan(
          child: Row(
            children: [
              _stat(
                '${ribuan(intOf(d['member_count'], intOf(clan['member_count'])))}/${ribuan(intOf(clan['max_members']))}',
                'Anggota',
              ),
              _stat(rank > 0 ? '#$rank' : '-', 'Peringkat'),
              _stat(
                '${ribuan(intOf(objectOf(d['wallet'])['balance']))} Kyr',
                'Treasury',
              ),
            ],
          ),
        ),
        if (_harian != null) _donasiKartu(_harian!),
        if (widget.menu.isNotEmpty)
          KartuClan(
            padding: 10,
            child: Row(
              children: [
                for (final m in widget.menu)
                  Expanded(
                    child: InkWell(
                      onTap: m.$3,
                      child: Column(
                        children: [
                          Container(
                            width: 46,
                            height: 46,
                            decoration: BoxDecoration(
                              color: biruClan.withValues(alpha: .35),
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: Icon(m.$1),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            m.$2,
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
