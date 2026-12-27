import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/config.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../kyora_icons.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/mode_sheet.dart';
import 'detail_screen.dart';

/// Jadwal rilis mingguan — port `ScheduleScreen.kt`.
///
/// Hari dipilih lewat kapsul yang bisa digeser (otomatis membuka hari ini),
/// halaman hari bisa digeser kiri/kanan, header melipat saat daftar
/// digulir ke atas. Mode komik: "Rilis Terbaru" dari sintesis ongoing
/// 7 hari (lihat `CatalogApi.schedule`), bukan endpoint jadwal.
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
  final _strip = ScrollController();
  final _headerKey = GlobalKey();

  /// Geser header lipat: 0 tampil penuh, -tinggi tersembunyi
  /// (port `HeaderLipat.geser`).
  double _geserHeader = 0;
  double _tinggiHeader = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _page.dispose();
    _strip.dispose();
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
        _geserHeader = 0;
      });
      // Begitu data siap, langsung buka hari ini.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        if (_page.hasClients && _selected > 0) {
          _page.jumpToPage(_selected);
        }
        _tengahkanStrip(animasi: false);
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

  void _pilihHari(int i) {
    if (i == _selected) return;
    setState(() {
      _selected = i;
      _geserHeader = 0;
    });
    if (_page.hasClients) {
      _page.animateToPage(i, duration: K.motion, curve: Curves.easeOutCubic);
    }
    _tengahkanStrip();
  }

  /// Kapsul terpilih otomatis berada di tengah strip (port `DayStrip`).
  void _tengahkanStrip({bool animasi = true}) {
    if (!_strip.hasClients) return;
    final dimens = KyoraDimensScope.of(context);
    final lebar = _lebarKapsul(dimens);
    final langkah = lebar + 8;
    final tengah =
        _strip.position.viewportDimension / 2 - lebar / 2 - dimens.paddingLayar;
    final tujuan = math.max(0.0, langkah * _selected - tengah);
    if (animasi) {
      _strip.animateTo(tujuan, duration: K.motion, curve: Curves.easeOutCubic);
    } else {
      _strip.jumpTo(tujuan);
    }
  }

  double _lebarKapsul(KyoraDimens dimens) =>
      dimens.kompak ? 58 : (dimens.kelas == KelasLayar.tablet ? 70 : 62);

  bool _onScroll(ScrollNotification n) {
    // Hanya gulir vertikal daftar yang melipat header.
    if (n.metrics.axis != Axis.vertical) return false;
    if (n is ScrollUpdateNotification && n.dragDetails != null) {
      final delta = n.scrollDelta ?? 0;
      final baru = (_geserHeader - delta).clamp(-_tinggiHeader, 0.0);
      if (baru != _geserHeader) setState(() => _geserHeader = baru);
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final catalog = context.read<AppState>().catalog;
    final komik = catalog.komik;
    final kata = catalog.mode;
    final siap = !_loading && _error == null && _days.isNotEmpty;
    final idx = _days.isEmpty ? 0 : _selected.clamp(0, _days.length - 1);
    final current = siap ? _days[idx] : null;

    final header = Column(
      key: _headerKey,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: EdgeInsets.symmetric(
            horizontal: KyoraDimensScope.of(context).paddingLayar,
          ),
          child: Row(
            children: [
              Expanded(
                child: _JudulHalaman(
                  komik ? 'Latest releases' : 'Release schedule',
                ),
              ),
              IconButton(
                tooltip: 'Switch mode',
                constraints: const BoxConstraints.tightFor(
                  width: 48,
                  height: 48,
                ),
                style: IconButton.styleFrom(
                  backgroundColor: K.kacaSedang,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                onPressed: () async {
                  final app = context.read<AppState>();
                  final pilih = await pilihMode(context, app.contentMode);
                  if (pilih != null) await app.setContentMode(pilih);
                },
                icon: const Icon(
                  KyoraIcons.tukar,
                  size: K.ikonAksi,
                  color: K.text,
                ),
              ),
            ],
          ),
        ),
        if (siap) ...[
          _stripHari(idx),
          if (current != null)
            Padding(
              padding: EdgeInsets.fromLTRB(
                KyoraDimensScope.of(context).paddingLayar,
                0,
                KyoraDimensScope.of(context).paddingLayar,
                8,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      idx == _today ? '${current.day} · Today' : current.day,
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
                      color: K.accent.withValues(alpha: .14),
                      borderRadius: BorderRadius.circular(50),
                    ),
                    child: Text(
                      '${current.items.length} titles',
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
        ],
      ],
    );

    // Ukur tinggi header untuk lipatan.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final h = _headerKey.currentContext?.size?.height ?? 0;
      if (mounted && h > 0 && h != _tinggiHeader) {
        setState(() => _tinggiHeader = h);
      }
    });

    return NotificationListener<ScrollNotification>(
      onNotification: _onScroll,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Header lipat: isi naik dan bertambah tinggi saat header pergi.
          if (_tinggiHeader > 0)
            SizedBox(
              height: math.max(0, _tinggiHeader + _geserHeader),
              child: ClipRect(
                child: OverflowBox(
                  alignment: Alignment.topCenter,
                  minHeight: _tinggiHeader,
                  maxHeight: _tinggiHeader,
                  child: Transform.translate(
                    offset: Offset(0, _geserHeader),
                    child: header,
                  ),
                ),
              ),
            )
          else
            header,
          Expanded(child: _isi(komik, kata)),
        ],
      ),
    );
  }

  Widget _stripHari(int idx) {
    final dimens = KyoraDimensScope.of(context);
    final pad = dimens.paddingLayar;
    final lebar = _lebarKapsul(dimens);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: SizedBox(
        // 9 + teks 13 + 6 + lingkaran 36 + 5 + titik 5 + 9.
        height: 86,
        child: ListView.separated(
          controller: _strip,
          scrollDirection: Axis.horizontal,
          padding: EdgeInsets.symmetric(horizontal: pad),
          itemCount: _days.length,
          separatorBuilder: (_, _) => const SizedBox(width: 8),
          itemBuilder: (context, i) => _KapsulHari(
            key: ValueKey(_days[i].slug),
            day: _days[i],
            lebar: lebar,
            selected: i == idx,
            today: i == _today,
            onTap: () => _pilihHari(i),
          ),
        ),
      ),
    );
  }

  Widget _isi(bool komik, String kata) {
    final bawah = K.ruangBawahNavbar + MediaQuery.paddingOf(context).bottom;
    final pad = KyoraDimensScope.of(context).paddingLayar;
    if (_loading) {
      return ListView(
        padding: EdgeInsets.fromLTRB(pad, 0, pad, bawah),
        children: const [
          Padding(
            padding: EdgeInsets.only(bottom: 12),
            child: Skeleton(height: 96, radius: K.radiusKartu),
          ),
          AnimeListSkeleton(count: 8),
        ],
      );
    }
    if (_error != null) {
      return StatusPanel(title: _error!, onRetry: _load);
    }
    if (_days.isEmpty) {
      return StatusPanel(
        title: 'No schedule',
        subtitle: komik
            ? 'No chapter releases in the last 7 days.'
            : 'No $kata scheduled yet.',
        icon: KyoraIcons.calendarMonth,
      );
    }
    return PageView.builder(
      // Pager hari direstorasi (rememberPagerState saveable Kotlin).
      restorationId: 'schedule',
      controller: _page,
      itemCount: _days.length,
      onPageChanged: (i) {
        if (i == _selected) return;
        setState(() {
          _selected = i;
          _geserHeader = 0;
        });
        _tengahkanStrip();
      },
      itemBuilder: (context, i) {
        final day = _days[i];
        if (day.items.isEmpty) {
          return StatusPanel(
            title: 'No $kata airs on ${day.day}',
            icon: KyoraIcons.calendarMonth,
          );
        }
        return ListView.separated(
          padding: EdgeInsets.fromLTRB(pad, 4, pad, bawah),
          itemCount: day.items.length,
          separatorBuilder: (_, _) => const SizedBox(height: 10),
          itemBuilder: (context, j) {
            final anime = day.items[j];
            return AnimeListRow(
              key: ValueKey(anime.slug),
              anime: anime,
              onTap: () => openPage(context, DetailScreen(slug: anime.slug)),
            );
          },
        );
      },
    );
  }
}

/// Judul halaman ringkas — port `KyoraPageTitle(ringkas = true)`:
/// 26sp ExtraBold ls -0.6, padding atas 6 bawah 10.
class _JudulHalaman extends StatelessWidget {
  const _JudulHalaman(this.judul);
  final String judul;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 6, bottom: 10),
    child: Text(
      judul,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: const TextStyle(
        color: K.text,
        fontSize: 23,
        fontWeight: FontWeight.w800,
        letterSpacing: -.6,
      ),
    ),
  );
}

/// Kapsul hari — port `DayCapsule`: radius 22, terpilih gradien aksen,
/// jumlah judul di lingkaran 36, titik penanda hari ini 5.
class _KapsulHari extends StatelessWidget {
  const _KapsulHari({
    super.key,
    required this.day,
    required this.lebar,
    required this.selected,
    required this.today,
    required this.onTap,
  });
  final ScheduleDay day;
  final double lebar;
  final bool selected, today;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: selected,
    label: today ? 'Today' : null,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        width: lebar,
        padding: const EdgeInsets.symmetric(vertical: 9),
        decoration: BoxDecoration(
          gradient: selected ? K.primaryBrush : null,
          color: selected ? null : K.kacaTipis,
          borderRadius: BorderRadius.circular(22),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              day.day.length > 3 ? day.day.substring(0, 3) : day.day,
              maxLines: 1,
              style: TextStyle(
                color: selected ? Colors.white : K.text,
                fontSize: 13,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 6),
            Container(
              width: 36,
              height: 36,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: selected
                    ? Colors.white
                    : K.accent.withValues(alpha: .14),
              ),
              child: Text(
                '${day.count}',
                maxLines: 1,
                style: TextStyle(
                  color: selected ? K.glowTop : K.text,
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            const SizedBox(height: 5),
            Container(
              width: 5,
              height: 5,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: !today
                    ? Colors.transparent
                    : selected
                    ? Colors.white
                    : K.accent,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
