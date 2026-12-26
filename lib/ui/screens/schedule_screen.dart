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
    try {
      final days = await context.read<AppState>().catalog.schedule();
      if (!mounted) return;
      final hariIni = _indeksHariIni(days);
      setState(() {
        _days = days;
        _selected = hariIni >= 0 ? hariIni : 0;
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
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: EdgeInsets.fromLTRB(
          pad,
          0,
          pad,
          24 + MediaQuery.paddingOf(context).bottom,
        ),
        children: [
          SizedBox(
            height: 76,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: _days.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (context, i) {
                final day = _days[i];
                final selected = i == _selected;
                return GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => setState(() => _selected = i),
                  child: Container(
                    width: 68,
                    padding: const EdgeInsets.symmetric(vertical: 10),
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
                        const SizedBox(height: 4),
                        Text(
                          '${day.items.isEmpty ? day.count : day.items.length}'
                          ' judul',
                          style: TextStyle(
                            color: selected
                                ? Colors.white.withValues(alpha: 0.85)
                                : K.muted,
                            fontSize: 10.5,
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
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: Text(
                  current.day,
                  style: const TextStyle(
                    color: K.text,
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Text(
                '${current.items.length} judul',
                style: TextStyle(
                  color: K.accent,
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (current.items.isEmpty)
            const StatusPanel(
              title: 'Tidak ada judul di hari ini',
              subtitle: 'Pilih hari lain untuk melihat jadwal.',
              icon: Icons.calendar_month_rounded,
            )
          else
            for (final anime in current.items)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: AnimeListRow(
                  anime: anime,
                  onTap: () =>
                      openPage(context, DetailScreen(slug: anime.slug)),
                ),
              ),
        ],
      ),
    );
  }
}
