import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/config.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'detail_screen.dart';

/// Jadwal rilis mingguan — port `ScheduleScreen.kt`.
class ScheduleScreen extends StatefulWidget {
  const ScheduleScreen({super.key});
  @override
  State<ScheduleScreen> createState() => _ScheduleScreenState();
}

class _ScheduleScreenState extends State<ScheduleScreen> {
  List<ScheduleDay> _days = [];
  bool _loading = true;
  String? _error;
  int _selected = 0;
  int _today = -1;
  final _page = PageController();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _page.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final days = await context.read<AppState>().catalog.schedule();
      if (!mounted) return;
      final hariIni = _indeksHariIni(days);
      setState(() {
        _days = days;
        _today = hariIni;
        _selected = hariIni >= 0 ? hariIni : 0;
        _loading = false;
      });
      if (hariIni > 0) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && _page.hasClients) {
            _page.jumpToPage(hariIni);
          }
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = friendlyError(e);
        _loading = false;
      });
    }
  }

  static int _indeksHariIni(List<ScheduleDay> days) {
    final names = switch (DateTime.now().weekday) {
      DateTime.monday => ['senin', 'monday'],
      DateTime.tuesday => ['selasa', 'tuesday'],
      DateTime.wednesday => ['rabu', 'wednesday'],
      DateTime.thursday => ['kamis', 'thursday'],
      DateTime.friday => ['jumat', 'friday'],
      DateTime.saturday => ['sabtu', 'saturday'],
      _ => ['minggu', 'ahad', 'sunday'],
    };
    String clean(String value) =>
        value.toLowerCase().replaceAll(RegExp(r'[^a-z]'), '');
    return days.indexWhere(
      (d) => names.contains(clean(d.day)) || names.contains(clean(d.slug)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final pad = KyoraDimensScope.of(context).paddingLayar;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(pad, 16, pad, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Jadwal', style: Theme.of(context).textTheme.headlineMedium),
              const SizedBox(height: 4),
              const Text(
                'Jadwal rilis mingguan dari katalog Kyora.',
                style: TextStyle(color: K.muted, fontSize: 13),
              ),
              const SizedBox(height: 14),
            ],
          ),
        ),
        Expanded(child: _buildBody(pad)),
      ],
    );
  }

  Widget _buildBody(double pad) {
    if (_loading) {
      return ListView(
        padding: EdgeInsets.fromLTRB(
          pad,
          0,
          pad,
          24 + MediaQuery.paddingOf(context).bottom,
        ),
        children: const [
          Skeleton(height: 76),
          SizedBox(height: 14),
          AnimeListSkeleton(count: 6),
        ],
      );
    }
    if (_error != null) {
      return StatusPanel(title: _error!, onRetry: _load);
    }
    if (_days.isEmpty) {
      return const StatusPanel(
        title: 'Belum ada jadwal',
        subtitle: 'Jadwal rilis belum tersedia saat ini.',
        icon: Icons.calendar_month_rounded,
      );
    }
    final idx = _selected < 0
        ? 0
        : (_selected >= _days.length ? _days.length - 1 : _selected);
    final current = _days[idx];
    final bawah = 24 + MediaQuery.paddingOf(context).bottom;
    return Column(
      children: [
        Padding(
          padding: EdgeInsets.symmetric(horizontal: pad),
          child: SizedBox(
            height: 76,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: _days.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (context, i) {
                final day = _days[i];
                final selected = i == idx;
                final hariIni = i == _today;
                return GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () {
                    setState(() => _selected = i);
                    if (_page.hasClients) {
                      _page.animateToPage(
                        i,
                        duration: K.motion,
                        curve: Curves.easeOutCubic,
                      );
                    }
                  },
                  child: Container(
                    width: 72,
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    decoration: BoxDecoration(
                      gradient: selected ? K.primaryBrush : null,
                      color: selected ? null : K.surface,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          day.day,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: selected ? Colors.white : K.text,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          hariIni
                              ? 'Hari ini'
                              : '${day.items.isEmpty ? day.count : day.items.length} judul',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: selected
                                ? Colors.white.withValues(alpha: 0.88)
                                : (hariIni ? K.accent : K.muted),
                            fontSize: 10,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ),
        const SizedBox(height: 12),
        Padding(
          padding: EdgeInsets.symmetric(horizontal: pad),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  idx == _today ? '${current.day} · Hari ini' : current.day,
                  style: const TextStyle(
                    color: K.text,
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: K.accent.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(50),
                ),
                child: Text(
                  '${current.items.length} judul',
                  style: TextStyle(
                    color: K.accent,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Expanded(
          child: PageView.builder(
            controller: _page,
            itemCount: _days.length,
            onPageChanged: (i) => setState(() => _selected = i),
            itemBuilder: (context, i) {
              final day = _days[i];
              return RefreshIndicator(
                onRefresh: _load,
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: EdgeInsets.fromLTRB(pad, 4, pad, bawah),
                  children: [
                    if (day.items.isEmpty)
                      StatusPanel(
                        title: 'Tidak ada judul di hari ini',
                        subtitle:
                            'Belum ada rilis untuk ${day.day}. Geser ke hari lain.',
                        icon: Icons.calendar_month_rounded,
                      )
                    else
                      for (final anime in day.items)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: AnimeListRow(
                            anime: anime,
                            onTap: () => openPage(
                              context,
                              DetailScreen(slug: anime.slug),
                            ),
                          ),
                        ),
                  ],
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}
