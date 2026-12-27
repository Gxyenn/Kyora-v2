import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/config.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../kyora_icons.dart';
import '../theme.dart';
import '../widgets/common.dart';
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
  final _page = PageController();
  final _strip = ScrollController();
  final _headerKey = GlobalKey();

  /// Geser header lipat: 0 tampil penuh, -tinggi tersembunyi
  /// (port `HeaderLipat.geser`). Notifier supaya fisika gulir bisa
  /// menggerakkannya tanpa membangun ulang seluruh layar.
  final _geserHeader = ValueNotifier<double>(0);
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
    _geserHeader.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    // Kotlin `LaunchedEffect(selected, loading) { lipat.tampilkan() }`:
    // header muncul lagi setiap pemuatan mulai/selesai.
    _geserHeader.value = 0;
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
      _geserHeader.value = 0;
      // Begitu data siap, langsung buka hari ini.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        if (_page.hasClients && _selected > 0) {
          _page.jumpToPage(_selected);
        }
        _tengahkanStrip();
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = friendlyError(e);
        _loading = false;
      });
      _geserHeader.value = 0;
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
    // Kotlin `rapikan`: huruf saja (unicode), sisanya dibuang.
    String clean(String value) =>
        value.toLowerCase().replaceAll(RegExp(r'[^\p{L}]', unicode: true), '');
    return days.indexWhere(
      (d) => names.contains(clean(d.day)) || names.contains(clean(d.slug)),
    );
  }

  void _pilihHari(int i) {
    if (i == _selected) return;
    // Kotlin: `selected` adalah `tabs.currentPage`, jadi kapsul/judul hari
    // baru berpindah saat pager melewati tengah jalan (onPageChanged),
    // bukan seketika saat kapsul diketuk.
    if (_page.hasClients) {
      _page.animateToPage(i, duration: K.motion, curve: Curves.easeOutCubic);
    }
  }

  /// Kapsul terpilih otomatis berada di tengah strip (port `DayStrip`).
  /// Target dibatasi ujung gulir seperti `animateScrollTo` Kotlin yang
  /// meng-coerce ke `maxValue`; tanpa itu hari terakhir membuat strip
  /// tergulir melewati ujung dan menyisakan ruang kosong.
  void _tengahkanStrip() {
    if (!_strip.hasClients) return;
    final dimens = KyoraDimensScope.of(context);
    final lebar = _lebarKapsul(dimens);
    final langkah = lebar + 8;
    final posisi = _strip.position;
    final tengah =
        posisi.viewportDimension / 2 - lebar / 2 - dimens.paddingLayar;
    final tujuan = (langkah * _selected - tengah).clamp(
      0.0,
      posisi.maxScrollExtent,
    );
    _strip.animateTo(tujuan, duration: K.motion, curve: Curves.easeOutCubic);
  }

  double _lebarKapsul(KyoraDimens dimens) =>
      dimens.kompak ? 58 : (dimens.kelas == KelasLayar.tablet ? 70 : 62);

  @override
  Widget build(BuildContext context) {
    final catalog = context.read<AppState>().catalog;
    final komik = catalog.komik;
    final kata = catalog.mode;
    final siap = !_loading && _error == null && _days.isNotEmpty;
    final idx = _days.isEmpty ? 0 : _selected.clamp(0, _days.length - 1);
    final current = siap ? _days[idx] : null;
    // Kotlin menghitung hari ini di badan komposisi, jadi penanda titik
    // dan label "· Today" ikut berganti lewat tengah malam.
    final hariIni = _indeksHariIni(_days);

    final header = Column(
      key: _headerKey,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: _JudulHalaman(komik ? 'Rilis Terbaru' : 'Jadwal Rilis'),
        ),
        if (siap) ...[
          _stripHari(idx, hariIni),
          if (current != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      idx == hariIni
                          ? '${current.day} · Hari ini'
                          : current.day,
                      style: const TextStyle(
                        color: K.text,
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -.3,
                      ),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 7,
                    ),
                    decoration: BoxDecoration(
                      color: K.accent.withValues(alpha: .14),
                      borderRadius: BorderRadius.circular(50),
                    ),
                    child: Text(
                      '${current.items.length} judul',
                      style: TextStyle(
                        color: K.accent,
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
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

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Header lipat: isi naik dan bertambah tinggi saat header pergi
        // (port `KerangkaHeaderLipat`).
        ValueListenableBuilder<double>(
          valueListenable: _geserHeader,
          builder: (context, geser, _) {
            if (_tinggiHeader <= 0) return header;
            final g = geser.clamp(-_tinggiHeader, 0.0);
            return SizedBox(
              height: _tinggiHeader + g,
              child: ClipRect(
                child: OverflowBox(
                  alignment: Alignment.topCenter,
                  // Tinggi header tidak dikunci ke hasil ukur terakhir:
                  // saat data siap header bertambah tinggi (strip hari +
                  // baris judul), dan pengukuran berikutnya harus membaca
                  // tinggi alaminya, bukan tinggi terkunci saat memuat.
                  minHeight: 0,
                  maxHeight: double.infinity,
                  child: Transform.translate(
                    offset: Offset(0, g),
                    child: header,
                  ),
                ),
              ),
            );
          },
        ),
        Expanded(child: _isi(komik, kata)),
      ],
    );
  }

  Widget _stripHari(int idx, int hariIni) {
    final dimens = KyoraDimensScope.of(context);
    final pad = dimens.paddingLayar;
    final lebar = _lebarKapsul(dimens);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: LayoutBuilder(
        builder: (context, batas) {
          // Kotlin: strip di dalam kolom ber-padding 16 lalu
          // `lebarkan(paddingLayar)` menembus padding itu, jadi viewport
          // selebar layar-32+2*pad dan kapsul pertama selalu di x=16
          // berapa pun padding layarnya. OverflowBox di tengah meniru
          // persis geometri itu; isi strip terpotong di tepi viewport.
          final lebarViewport = math.max(0.0, batas.maxWidth - 32 + pad * 2);
          return IntrinsicHeight(
            child: OverflowBox(
              alignment: Alignment.center,
              minWidth: lebarViewport,
              maxWidth: lebarViewport,
              child: SingleChildScrollView(
                controller: _strip,
                scrollDirection: Axis.horizontal,
                padding: EdgeInsets.symmetric(horizontal: pad),
                child: Row(
                  children: [
                    for (var i = 0; i < _days.length; i++) ...[
                      if (i > 0) const SizedBox(width: 8),
                      _KapsulHari(
                        day: _days[i],
                        lebar: lebar,
                        selected: i == idx,
                        today: i == hariIni,
                        onTap: () => _pilihHari(i),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _isi(bool komik, String kata) {
    final bawah = MediaQuery.paddingOf(context).bottom;
    final fisika = _FisikaLipat(
      geser: _geserHeader,
      tinggi: () => _tinggiHeader,
    );
    if (_loading) {
      // Kotlin: kolom tak bisa digulir, skeleton strip 96 di tepi 16 lalu
      // daftar skeleton yang dilebarkan sehingga kartunya di tepi 13,
      // sama dengan kartu asli; sisanya terpotong di bawah layar.
      return ClipRect(
        child: OverflowBox(
          alignment: Alignment.topCenter,
          minHeight: 0,
          maxHeight: double.infinity,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: const [
              Padding(
                padding: EdgeInsets.fromLTRB(16, 0, 16, 12),
                child: Skeleton(height: 108, radius: 28),
              ),
              AnimeListSkeleton(count: 8, tepi: 13),
            ],
          ),
        ),
      );
    }
    if (_error != null) {
      // Port `ErrorState`: pesan teknis tidak ditampilkan mentah.
      final kosong = _error!.toLowerCase().contains('server streaming');
      return Align(
        alignment: Alignment.topCenter,
        child: _PanelStatus(
          title: kosong ? 'Episode belum tersedia' : 'Belum bisa memuat',
          subtitle: kosong
              ? 'Server videonya sedang kosong. Coba lagi nanti, ya.'
              : 'Periksa internetmu, lalu coba lagi.',
          icon: KyoraIcons.cloudOff,
          onRetry: _load,
        ),
      );
    }
    if (_days.isEmpty) {
      return Align(
        alignment: Alignment.topCenter,
        child: _PanelStatus(
          title: 'Belum ada jadwal',
          subtitle: komik
              ? 'Belum ada rilis chapter dalam 7 hari terakhir.'
              : 'Belum ada $kata yang terjadwal.',
          icon: KyoraIcons.calendarMonth,
        ),
      );
    }
    return PageView.builder(
      // Pager hari direstorasi (rememberPagerState saveable Kotlin).
      restorationId: 'schedule',
      controller: _page,
      itemCount: _days.length,
      onPageChanged: (i) {
        if (i == _selected) return;
        setState(() => _selected = i);
        _geserHeader.value = 0;
        _tengahkanStrip();
      },
      itemBuilder: (context, i) {
        final day = _days[i];
        if (day.items.isEmpty) {
          // Kotlin: pesan di dalam LazyColumn, jadi tetap bisa digulir
          // untuk melipat header.
          return ListView(
            restorationId: 'schedule-hari-$i',
            physics: fisika,
            padding: EdgeInsets.fromLTRB(0, 4, 0, bawah),
            children: [
              _PanelStatus(
                title: 'Tidak ada $kata tayang hari ${day.day}',
                icon: KyoraIcons.calendarMonth,
              ),
            ],
          );
        }
        return ListView.separated(
          // Posisi gulir tiap hari direstorasi (LazyListState saveable).
          restorationId: 'schedule-hari-$i',
          physics: fisika,
          // Tepi kartu 13 seperti AnimeListRow Kotlin (tepi = 13.dp).
          padding: EdgeInsets.fromLTRB(13, 4, 13, bawah),
          itemCount: day.items.length,
          separatorBuilder: (_, _) => const SizedBox(height: 12),
          itemBuilder: (context, j) {
            final anime = day.items[j];
            return AnimeListRow(
              // Kunci Kotlin: slug + judul.
              key: ValueKey('${anime.slug}${anime.title}'),
              anime: anime,
              onTap: () => openPage(context, DetailScreen(slug: anime.slug)),
            );
          },
        );
      },
    );
  }
}

/// Fisika gulir daftar hari — port `HeaderLipat` (NestedScrollConnection
/// `onPreScroll`): delta gulir **dikonsumsi header dulu** dua arah,
/// termasuk lemparan (fling), baru sisanya menggerakkan daftar.
/// Menggulir ke atas menyembunyikan header sebelum daftar bergerak;
/// menggulir ke bawah memunculkannya lagi sebelum daftar turun.
class _FisikaLipat extends ClampingScrollPhysics {
  const _FisikaLipat({required this.geser, required this.tinggi, super.parent});

  /// Geser header: 0 tampil penuh, -tinggi tersembunyi.
  final ValueNotifier<double> geser;
  final double Function() tinggi;

  @override
  _FisikaLipat applyTo(ScrollPhysics? ancestor) =>
      _FisikaLipat(geser: geser, tinggi: tinggi, parent: buildParent(ancestor));

  /// Daftar pendek/kosong pun tetap menerima seretan supaya header bisa
  /// melipat, sama seperti LazyColumn + nested scroll Kotlin.
  @override
  bool shouldAcceptUserOffset(ScrollMetrics position) => true;

  @override
  double applyPhysicsToUserOffset(ScrollMetrics position, double offset) {
    final h = tinggi();
    if (h <= 0 || offset == 0) return offset;
    // offset = gerakan jari: negatif ke atas (sembunyikan header),
    // positif ke bawah (munculkan lagi).
    final awal = geser.value.clamp(-h, 0.0);
    final baru = (awal + offset).clamp(-h, 0.0);
    final terpakai = baru - awal;
    if (terpakai != 0) geser.value = baru;
    return offset - terpakai;
  }

  @override
  Simulation? createBallisticSimulation(
    ScrollMetrics position,
    double velocity,
  ) {
    final dalam = super.createBallisticSimulation(position, velocity);
    final h = tinggi();
    if (dalam == null || h <= 0 || position.outOfRange) return dalam;
    final awal = geser.value.clamp(-h, 0.0);
    // Ruang header searah lemparan: ke ujung daftar menyembunyikan,
    // ke awal daftar memunculkan. Habis ruangnya = lemparan biasa.
    final ruang = velocity > 0 ? awal + h : -awal;
    if (ruang <= 0) return dalam;
    return _SimulasiLipat(
      dalam: dalam,
      pixelsAwal: position.pixels,
      geserAwal: awal,
      tinggi: h,
      geser: geser,
    );
  }
}

/// Lemparan yang jarak tempuhnya lebih dulu dipakai melipat/membuka
/// header; daftar baru bergerak setelah header mentok.
class _SimulasiLipat extends Simulation {
  _SimulasiLipat({
    required this.dalam,
    required this.pixelsAwal,
    required this.geserAwal,
    required this.tinggi,
    required this.geser,
  }) : super(tolerance: dalam.tolerance);

  final Simulation dalam;
  final double pixelsAwal;
  final double geserAwal;
  final double tinggi;
  final ValueNotifier<double> geser;

  @override
  double x(double time) {
    final tempuh = dalam.x(time) - pixelsAwal;
    // Bagian tempuh yang dimakan header: dibatasi ruang sembunyi
    // (geserAwal+tinggi) dan ruang muncul (-geserAwal, negatif).
    final terpakai = tempuh.clamp(geserAwal, geserAwal + tinggi);
    final baru = geserAwal - terpakai;
    if (baru != geser.value) geser.value = baru;
    return pixelsAwal + tempuh - terpakai;
  }

  /// Kecepatan penuh (header + daftar). Viewport daftar membesar saat
  /// header melipat, dan Flutter memulai ulang ballistic dengan
  /// kecepatan ini setiap dimensi berubah; melaporkan 0 selama header
  /// bergerak akan membunuh lemparan di tengah jalan.
  @override
  double dx(double time) => dalam.dx(time);

  @override
  bool isDone(double time) => dalam.isDone(time);
}

/// Judul halaman ringkas — port `KyoraPageTitle(ringkas = true)`:
/// 26sp ExtraBold ls -0.6, padding atas 6 bawah 10.
class _JudulHalaman extends StatelessWidget {
  const _JudulHalaman(this.judul);
  final String judul;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 10, bottom: 16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'JADWAL TAYANG',
          style: TextStyle(
            color: K.accent,
            fontSize: 10.5,
            fontWeight: FontWeight.w800,
            letterSpacing: 1.8,
          ),
        ),
        const SizedBox(height: 5),
        Row(
          children: [
            Container(
              width: 5,
              height: 34,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [K.accent, const Color(0xFFF97316)],
                ),
                borderRadius: BorderRadius.circular(50),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                judul,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: K.text,
                  fontSize: 32,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -.7,
                  height: 1.05,
                ),
              ),
            ),
          ],
        ),
      ],
    ),
  );
}

/// Kapsul hari — port `DayCapsule`: radius 22, terpilih gradien aksen,
/// jumlah judul di lingkaran 36, titik penanda hari ini 5. Sentuhan
/// mengecil 0,96 (`kyoraClickable`).
class _KapsulHari extends StatelessWidget {
  const _KapsulHari({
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
    label: today ? 'Hari ini' : null,
    child: KyoraClickable(
      onTap: onTap,
      borderRadius: BorderRadius.circular(26),
      child: AnimatedContainer(
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 240),
        curve: Curves.easeOutCubic,
        width: lebar,
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(
          gradient: selected ? K.primaryBrush : null,
          color: selected ? null : K.surface,
          borderRadius: BorderRadius.circular(26),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              day.day.length > 3 ? day.day.substring(0, 3) : day.day,
              maxLines: 1,
              style: TextStyle(
                color: selected ? Colors.white : K.text,
                fontSize: 14,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 6),
            Container(
              width: 40,
              height: 40,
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
                softWrap: false,
                overflow: TextOverflow.clip,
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

/// Panel kosong/error — port `StateMessage` Kotlin: rata atas, padding
/// vertikal 56 horizontal 24, ikon di kotak 56 radius 18, judul 13,5
/// SemiBold, subjudul 11,5 tengah, tombol gradien radius 12.
class _PanelStatus extends StatelessWidget {
  const _PanelStatus({
    required this.title,
    this.subtitle,
    required this.icon,
    this.onRetry,
  });
  final String title;
  final String? subtitle;
  final IconData icon;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 56, horizontal: 24),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 72,
          height: 72,
          decoration: BoxDecoration(
            color: K.accent.withValues(alpha: .16),
            shape: BoxShape.circle,
          ),
          child: Icon(icon, size: 32, color: K.accent),
        ),
        const SizedBox(height: 14),
        Text(
          title,
          style: const TextStyle(
            color: K.text,
            fontSize: 20,
            fontWeight: FontWeight.w800,
            letterSpacing: -.3,
          ),
        ),
        if (subtitle != null) ...[
          const SizedBox(height: 4),
          Text(
            subtitle!,
            textAlign: TextAlign.center,
            style: const TextStyle(color: K.muted, fontSize: 13, height: 1.45),
          ),
        ],
        if (onRetry != null) ...[
          const SizedBox(height: 16),
          Container(
            decoration: BoxDecoration(
              gradient: K.primaryBrush,
              borderRadius: BorderRadius.circular(50),
            ),
            child: Material(
              color: Colors.transparent,
              borderRadius: BorderRadius.circular(50),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: onRetry,
                child: const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 24, vertical: 13),
                  child: Text(
                    'Coba Lagi',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ],
    ),
  );
}
