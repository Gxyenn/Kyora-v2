import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/config.dart';
import '../../core/title_pref.dart';
import '../../data/media_upload.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../theme.dart';
import 'kyora_komponen.dart';
import 'kyora_logo.dart';
import '../kyora_icons.dart';
import 'mode_ringan.dart';

export 'kyora_komponen.dart';
export 'kyora_logo.dart';

/// Kunci navigator akar aplikasi (dipasang di MaterialApp `main.dart`).
final kunciNavigatorKyora = GlobalKey<NavigatorState>();

/// Konteks untuk dialog/sheet dari permukaan overlay global (Kyroom)
/// yang hidup di atas Navigator: Navigator tidak ada di leluhurnya,
/// jadi pakai konteks navigator akar. Di dalam route biasa konteks
/// asal dipakai apa adanya.
BuildContext konteksDialogKyora(BuildContext context) =>
    Navigator.maybeOf(context, rootNavigator: true)?.context ??
    kunciNavigatorKyora.currentContext ??
    context;

void message(BuildContext context, Object error) {
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(content: Text(error is String ? error : friendlyError(error))),
  );
}

/// Bahasa gerak Kyora: fade + geser sangat tipis + scale nyaris 1,
/// kurva easeOutQuart, tanpa pantulan. Dipakai transisi route, tab,
/// dan animasi masuk konten supaya semuanya terasa satu keluarga.
const Duration durasiGerakKyora = Duration(milliseconds: 320);

/// Buka halaman dengan transisi premium Kyora (semua halaman yang
/// dibuka lewat sini terasa sama). Halaman yang ditinggalkan ikut
/// menyusut sangat tipis lewat animasi sekunder.
Future<T?> openPage<T>(
  BuildContext context,
  Widget page, {
  bool ringan = false,
}) => Navigator.of(context).push<T>(
  PageRouteBuilder<T>(
    transitionDuration: _durasiRoute(context, ringan ? 170 : 280, 150),
    reverseTransitionDuration: _durasiRoute(context, ringan ? 140 : 220, 120),
    pageBuilder: (context, animation, secondary) => page,
    transitionsBuilder: (context, animation, secondary, child) =>
        transisiHalamanKyora(
          context,
          animation,
          secondary,
          child,
          ringan: ringan,
        ),
  ),
);

Duration _durasiRoute(BuildContext context, int penuh, int ringan) {
  if (MediaQuery.disableAnimationsOf(context)) return Duration.zero;
  final hemat = context.getInheritedWidgetOfExactType<ModeRingan>()?.aktif;
  return Duration(milliseconds: hemat == true ? ringan : penuh);
}

/// Animasi masuk konten sekali tampil: fade + naik sedikit, berurutan
/// halus menurut [urutan] (0, 1, 2, …) untuk kelompok utama halaman.
/// Hanya jalan sekali saat pertama dibangun — rebuild/scroll tidak
/// mengulang. Reduced-motion: tampil langsung.
class MasukHalus extends StatefulWidget {
  const MasukHalus({super.key, this.urutan = 0, required this.child});
  final int urutan;
  final Widget child;
  @override
  State<MasukHalus> createState() => _MasukHalusState();
}

class _MasukHalusState extends State<MasukHalus>
    with SingleTickerProviderStateMixin {
  late final AnimationController _kontrol = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 460),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context) ||
        ModeRingan.aktifDi(context)) {
      _kontrol.value = 1;
    } else if (!_kontrol.isAnimating && _kontrol.value == 0) {
      _kontrol.forward();
    }
  }

  @override
  void dispose() {
    _kontrol.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final jeda = (widget.urutan.clamp(0, 6) * 45) / 460;
    final gerak = CurvedAnimation(
      parent: _kontrol,
      curve: Interval(jeda, 1, curve: Curves.easeOutQuart),
    );
    return FadeTransition(
      opacity: gerak,
      child: SlideTransition(
        position: Tween(
          begin: const Offset(0, .035),
          end: Offset.zero,
        ).animate(gerak),
        child: widget.child,
      ),
    );
  }
}

/// Transisi isi tab utama: saat tab menjadi aktif, kontennya masuk
/// dengan fade + geser tipis searah perpindahan tab + scale 0.98→1.
/// State tab tetap utuh (IndexedStack), animasi hanya di permukaan.
class TabMasukHalus extends StatefulWidget {
  const TabMasukHalus({
    super.key,
    required this.aktif,
    this.arah = 1,
    this.penuh = false,
    required this.child,
  });
  final bool aktif;

  /// Animasi penuh hanya untuk Explore; tab lain fade singkat saja
  /// supaya pindah tab terasa seketika di HP kelas bawah.
  final bool penuh;

  /// 1 bila pindah ke tab kanan, -1 ke tab kiri.
  final int arah;
  final Widget child;
  @override
  State<TabMasukHalus> createState() => _TabMasukHalusState();
}

class _TabMasukHalusState extends State<TabMasukHalus>
    with SingleTickerProviderStateMixin {
  late final AnimationController _kontrol = AnimationController(
    vsync: this,
    duration: widget.penuh
        ? durasiGerakKyora
        : const Duration(milliseconds: 180),
    value: 1,
  );
  late final CurvedAnimation _gerak = CurvedAnimation(
    parent: _kontrol,
    curve: Curves.easeOutQuart,
  );
  bool _pernahAktif = false;

  void _mainkan() {
    if (MediaQuery.disableAnimationsOf(context)) {
      _kontrol.value = 1;
      return;
    }
    _kontrol.forward(from: 0);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (widget.aktif && !_pernahAktif) {
      _pernahAktif = true;
      _mainkan();
    }
  }

  @override
  void didUpdateWidget(TabMasukHalus old) {
    super.didUpdateWidget(old);
    if (widget.aktif && !old.aktif) {
      _pernahAktif = true;
      _mainkan();
    }
  }

  @override
  void dispose() {
    _gerak.dispose();
    _kontrol.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.penuh || ModeRingan.aktifDi(context)) {
      return FadeTransition(opacity: _gerak, child: widget.child);
    }
    return FadeTransition(
      opacity: _gerak,
      child: SlideTransition(
        position: Tween(
          begin: Offset(.03 * widget.arah, 0),
          end: Offset.zero,
        ).animate(_gerak),
        child: RepaintBoundary(child: widget.child),
      ),
    );
  }
}

/// Animasi muncul saat item masuk layar ketika scroll: fade + naik
/// sangat tipis + scale nyaris 1, easeOutQuart ~340ms, bahasa gerak
/// yang sama dengan [MasukHalus]. Hanya sekali per [penanda] selama
/// sesi — scroll naik-turun/rebuild tidak mengulang. Item yang masih
/// di luar viewport (cache daftar) menunggu sampai benar-benar
/// terlihat; pemeriksaannya satu listener posisi scroll yang dilepas
/// begitu item muncul, jadi tidak membebani scroll. Setelah selesai
/// tidak ada lapisan transform/opacity yang tertinggal.
/// Reduced-motion: tampil langsung.
class MunculSaatScroll extends StatefulWidget {
  const MunculSaatScroll({
    super.key,
    required this.penanda,
    this.urutan = 0,
    required this.child,
  });

  /// Identitas item (mis. slug anime) untuk penanda sekali jalan.
  final String penanda;

  /// Urutan sebaris untuk stagger sangat tipis (0, 1, 2, …).
  final int urutan;
  final Widget child;

  static final Set<String> _sudahMuncul = {};

  @override
  State<MunculSaatScroll> createState() => _MunculSaatScrollState();
}

class _MunculSaatScrollState extends State<MunculSaatScroll>
    with SingleTickerProviderStateMixin {
  late final AnimationController _kontrol = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 260),
    value: MunculSaatScroll._sudahMuncul.contains(widget.penanda) ? 1 : 0,
  );
  ScrollPosition? _posisi;
  bool _cekTerjadwal = false;

  bool get _sudah => MunculSaatScroll._sudahMuncul.contains(widget.penanda);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_sudah ||
        MediaQuery.disableAnimationsOf(context) ||
        ModeRingan.aktifDi(context)) {
      _kontrol.value = 1;
      _lepasListener();
    } else if (_kontrol.value == 0 && !_kontrol.isAnimating) {
      _jadwalkanCek();
    }
  }

  @override
  void didUpdateWidget(MunculSaatScroll old) {
    super.didUpdateWidget(old);
    if (old.penanda == widget.penanda) return;
    _lepasListener();
    if (_sudah ||
        MediaQuery.disableAnimationsOf(context) ||
        ModeRingan.aktifDi(context)) {
      _kontrol.value = 1;
    } else {
      _kontrol.value = 0;
      _jadwalkanCek();
    }
  }

  void _lepasListener() {
    _posisi?.removeListener(_jadwalkanCek);
    _posisi = null;
  }

  void _jadwalkanCek() {
    if (_cekTerjadwal || !mounted) return;
    _cekTerjadwal = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _cekTerjadwal = false;
      _cek();
    });
  }

  void _cek() {
    if (!mounted || _sudah || _kontrol.isAnimating) return;
    final kotak = context.findRenderObject();
    final gulir = Scrollable.maybeOf(context);
    var terlihat = true;
    if (kotak is RenderBox && gulir != null) {
      final layar = gulir.context.findRenderObject();
      if (layar is RenderBox && kotak.hasSize && layar.hasSize) {
        final awal = kotak.localToGlobal(Offset.zero);
        final layarAwal = layar.localToGlobal(Offset.zero);
        terlihat =
            awal.dy < layarAwal.dy + layar.size.height - 8 &&
            awal.dy + kotak.size.height > layarAwal.dy + 8 &&
            awal.dx < layarAwal.dx + layar.size.width - 8 &&
            awal.dx + kotak.size.width > layarAwal.dx + 8;
      }
    }
    if (terlihat) {
      _mainkan();
    } else if (_posisi == null && gulir != null) {
      _posisi = gulir.position..addListener(_jadwalkanCek);
    }
  }

  void _mainkan() {
    _lepasListener();
    final sudah = MunculSaatScroll._sudahMuncul;
    sudah.add(widget.penanda);
    // Jaga penanda tetap ringan selama sesi panjang.
    if (sudah.length > 800) sudah.removeAll(sudah.take(200).toList());
    _kontrol.forward();
  }

  @override
  void dispose() {
    _lepasListener();
    _kontrol.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _kontrol,
    builder: (context, child) {
      if (_kontrol.value >= 1) return child!;
      final jeda = (widget.urutan.clamp(0, 5) * 25) / 260;
      final gerak = CurvedAnimation(
        parent: _kontrol,
        curve: Interval(jeda, 1, curve: Curves.easeOutQuart),
      );
      return FadeTransition(
        opacity: gerak,
        child: SlideTransition(
          position: Tween(
            begin: const Offset(0, .025),
            end: Offset.zero,
          ).animate(gerak),
          child: child,
        ),
      );
    },
    child: RepaintBoundary(child: widget.child),
  );
}

class Brand extends StatelessWidget {
  const Brand({super.key, this.small = false, this.subtitle});
  final bool small;
  final String? subtitle;

  @override
  Widget build(BuildContext context) => KyoraLogo(
    markSize: small ? 34 : 38,
    titleSize: small ? 18 : 20,
    subtitle: subtitle,
  );
}

class Poster extends StatefulWidget {
  const Poster(
    this.url, {
    super.key,
    this.width,
    this.height,
    this.fit = BoxFit.cover,
    this.label = 'Poster anime',
    this.slug = '',
  });
  final String url, label;

  /// Bila diisi dan [url] kosong/gagal, poster diambil dari detail judul ini.
  final String slug;
  final double? width, height;
  final BoxFit fit;

  @override
  State<Poster> createState() => _PosterState();
}

class _PosterState extends State<Poster> {
  /// Jeda muat ulang 2, 4, 8, 16, lalu tiap 30 detik. Tidak dibatasi:
  /// selama poster masih tampil di layar, ia terus dicoba sampai berhasil.

  /// Unduhan poster tanpa batas waktu bawaan cache gambar: koneksi/CDN
  /// yang macet membuat kartu abu-abu selamanya (retry tidak pernah
  /// jalan karena tidak ada error), padahal membuka detail — satu
  /// gambar, antrean sepi — berhasil. Pengawas ini memutus percobaan
  /// yang tidak selesai lalu mencoba lagi dari cache bersih.
  /// Batasnya melonggar tiap percobaan (20, 40, lalu 60 detik) supaya
  /// koneksi lambat tidak terus diputus sebelum gambar selesai.
  Duration get _batasMuat => Duration(seconds: 20 * (_ulang + 1).clamp(1, 3));
  int _ulang = 0;
  bool _tampil = false;
  int? _lebarCache;
  Timer? _jadwal;
  Timer? _pengawas;

  /// Poster dari detail, dipakai bila URL dari daftar tidak bisa dimuat.
  String? _pengganti;
  bool _sudahCari = false;
  static final Map<String, String> _posterDetail = {};

  String get _url => _pengganti ?? _posterDetail[widget.slug] ?? widget.url;

  bool get _bisaDimuat =>
      _url.startsWith('http://') || _url.startsWith('https://');

  Future<void> _cariPengganti() async {
    final slug = widget.slug;
    if (slug.isEmpty || _sudahCari) return;
    _sudahCari = true;
    try {
      final detail = await context.read<AppState>().catalog.detail(slug);
      final baru = detail.anime.poster;
      if (!mounted || widget.slug != slug || baru.isEmpty || baru == _url) {
        return;
      }
      _posterDetail[slug] = baru;
      _jadwal?.cancel();
      _jadwal = null;
      setState(() {
        _pengganti = baru;
        _ulang = 0;
        _tampil = false;
      });
      _awasi();
    } catch (_) {
      // Detail tidak tersedia; percobaan ulang URL asli tetap berjalan.
    }
  }

  @override
  void initState() {
    super.initState();
    _awasi();
    if (!_bisaDimuat) unawaited(_cariPengganti());
  }

  @override
  void didUpdateWidget(Poster old) {
    super.didUpdateWidget(old);
    if (old.url != widget.url || old.slug != widget.slug) {
      _pengganti = null;
      _sudahCari = false;
      _jadwal?.cancel();
      _jadwal = null;
      _ulang = 0;
      _tampil = false;
      _awasi();
    }
  }

  @override
  void dispose() {
    _jadwal?.cancel();
    _pengawas?.cancel();
    super.dispose();
  }

  void _awasi() {
    _pengawas?.cancel();
    _pengawas = null;
    if (!_bisaDimuat || _tampil) return;
    _pengawas = Timer(_batasMuat, _jadwalkanUlang);
  }

  void _jadwalkanUlang() {
    if (_tampil || _jadwal != null) return;
    unawaited(_cariPengganti());
    final url = _url;
    _jadwal = Timer(Duration(seconds: _ulang < 4 ? 2 << _ulang : 30), () async {
      try {
        await CachedNetworkImage.evictFromCache(url);
        // Dengan memCacheWidth, gambar di memori berkunci ResizeImage.
        // Tanpa ini percobaan baru menempel ke unduhan lama yang macet.
        await ResizeImage.resizeIfNeeded(
          _lebarCache,
          null,
          CachedNetworkImageProvider(url, headers: headerGambarKyora),
        ).evict();
      } catch (_) {
        // Cache tidak bisa dibersihkan; tetap coba muat lagi.
      }
      if (!mounted || _url != url) return;
      setState(() {
        _jadwal = null;
        _ulang++;
      });
      _awasi();
    });
  }

  @override
  Widget build(BuildContext context) {
    final url = _url;
    final width = widget.width;
    // Kerangka saat memuat; ikon hanya bila memang tidak ada gambar
    // atau semua percobaan gagal, supaya tidak berkedip saat memuat.
    // Kerangka berkilau yang sama dengan Search, sampai gambar tampil.
    // LimitedBox menjaga ukuran bila induknya tidak membatasi.
    final placeholder = ExcludeSemantics(
      child: LimitedBox(
        maxWidth: 300,
        maxHeight: 200,
        child: KyoraSkeleton(
          width: width,
          height: widget.height,
          radius: 0,
          dasar: const Color(0x24FFFFFF),
        ),
      ),
    );
    final kosong = Container(
      color: K.elevated,
      width: width,
      height: widget.height,
      alignment: Alignment.center,
      child: const Icon(Icons.image_outlined, color: K.muted, size: 26),
    );
    return Semantics(
      image: true,
      label: widget.label,
      child: !_bisaDimuat
          ? kosong
          : LayoutBuilder(
              builder: (context, batas) {
                // Dekode seukuran tampil, bukan 900px untuk semua:
                // tile kecil yang didekode 900px membebani memori
                // gambar dan membuat poster lain ikut terbuang/gagal.
                final lebarTampil = width != null && width.isFinite
                    ? width
                    : batas.maxWidth.isFinite
                    ? batas.maxWidth
                    : 300.0;
                final dpr = MediaQuery.devicePixelRatioOf(context);
                return CachedNetworkImage(
                  key: ValueKey('$url#$_ulang'),
                  imageUrl: url,
                  // Header gambar persis Kotlin (UA browser + Accept tanpa AVIF).
                  httpHeaders: headerGambarKyora,
                  width: width,
                  height: widget.height,
                  fit: widget.fit,
                  fadeInDuration: MediaQuery.disableAnimationsOf(context)
                      ? Duration.zero
                      : K.motion,
                  // Gambar beranimasi (GIF avatar Premium, foto Google, media
                  // server tanpa ekstensi) jangan di-resize: dekode ukuran
                  // cache membekukan animasinya di bingkai pertama.
                  memCacheWidth: _lebarCache = mungkinBeranimasi(url)
                      ? null
                      : (lebarTampil * dpr).round().clamp(1, 900),
                  placeholder: (_, _) => placeholder,
                  imageBuilder: (_, penyedia) {
                    if (!_tampil) {
                      _tampil = true;
                      _pengawas?.cancel();
                      _pengawas = null;
                    }
                    return Image(
                      image: penyedia,
                      width: width,
                      height: widget.height,
                      fit: widget.fit,
                    );
                  },
                  errorWidget: (_, _, _) {
                    _jadwalkanUlang();
                    return _ulang == 0 ? placeholder : kosong;
                  },
                );
              },
            ),
    );
  }
}

class StatusPanel extends StatelessWidget {
  const StatusPanel({
    super.key,
    required this.title,
    this.subtitle,
    this.icon = KyoraIcons.cloudOff,
    this.onRetry,
    this.action = 'Coba lagi',
  });
  final String title, action;
  final String? subtitle;
  final IconData icon;
  final VoidCallback? onRetry;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(28),
    child: Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 42, color: K.accent),
          const SizedBox(height: 18),
          Text(
            title,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleMedium,
          ),
          if (subtitle != null) ...[
            const SizedBox(height: 8),
            Text(
              subtitle!,
              textAlign: TextAlign.center,
              style: const TextStyle(color: K.muted),
            ),
          ],
          if (onRetry != null) ...[
            const SizedBox(height: 20),
            OutlinedButton.icon(
              onPressed: onRetry,
              icon: const Icon(KyoraIcons.refresh),
              label: Text(action),
            ),
          ],
        ],
      ),
    ),
  );
}

/// Blok skeleton shimmer — alias [KyoraSkeleton] (dasar 0x1AFFFFFF,
/// radius bawaan 10, sapuan 1,5 dtk) supaya pemanggil lama ikut paritas.
class Skeleton extends StatelessWidget {
  const Skeleton({super.key, this.height = 180, this.width, this.radius});
  final double height;
  final double? width;
  final double? radius;
  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Sedang memuat',
    child: KyoraSkeleton(width: width, height: height, radius: radius ?? 10),
  );
}

class LoadingPage extends StatelessWidget {
  const LoadingPage({super.key});
  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.all(24),
    children: const [
      Skeleton(height: 330),
      SizedBox(height: 24),
      Skeleton(height: 26, width: 160),
      SizedBox(height: 16),
      Skeleton(height: 200),
    ],
  );
}

class SectionTitle extends StatelessWidget {
  const SectionTitle(
    this.title, {
    super.key,
    this.subtitle,
    this.action,
    this.onTap,
  });
  final String title;
  final String? subtitle, action;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => MunculSaatScroll(
    penanda: 'judul:$title',
    child: Padding(
      padding: EdgeInsets.fromLTRB(
        KyoraDimensScope.of(context).paddingLayar,
        28,
        KyoraDimensScope.of(context).paddingLayar - 8,
        14,
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    color: K.text,
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -.2,
                  ),
                ),
                if (subtitle != null) ...[
                  const SizedBox(height: 3),
                  Text(
                    subtitle!,
                    style: const TextStyle(color: K.muted, fontSize: 12),
                  ),
                ],
              ],
            ),
          ),
          if (onTap != null)
            TextButton(
              onPressed: onTap,
              child: Text('${action ?? 'Lihat Semua'}  ›'),
            ),
        ],
      ),
    ),
  );
}

/// Nilai episode yang layak jadi badge (port `EpisodeBadgeText` Kotlin):
/// awalan Episode/Eps/Ep/Ch dibuang, sisanya harus mengandung angka.
String? episodeBadgeText(String raw) {
  var t = raw.trim();
  if (t.isEmpty) return null;
  final rendah = t.toLowerCase();
  for (final awalan in const ['episode', 'chapter', 'eps', 'ep', 'ch']) {
    if (rendah.startsWith(awalan)) {
      t = t.substring(awalan.length);
      break;
    }
  }
  t = t.trim().replaceFirst(RegExp(r'^[.:\-\s]+'), '');
  return (t.isNotEmpty && t.contains(RegExp(r'\d'))) ? t : null;
}

/// "9.30" -> "9.3"; bukan angka dibiarkan apa adanya (port `formatScore`).
String formatScore(String raw) {
  final v = double.tryParse(raw.trim());
  return v == null ? raw : v.toStringAsFixed(1);
}

/// Badge "EP n" / "CH n" di atas poster (port `EpisodeBadge` overPoster):
/// radius 8, hitam 62%, padding 7/3, 10sp w600 ls 0.3.
class EpisodeBadge extends StatelessWidget {
  const EpisodeBadge(this.nomor, {super.key, required this.komik});
  final String nomor;
  final bool komik;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
    decoration: BoxDecoration(
      color: Colors.black.withValues(alpha: .62),
      borderRadius: BorderRadius.circular(8),
    ),
    child: Text(
      komik ? 'CH $nomor' : 'EP $nomor',
      maxLines: 1,
      style: const TextStyle(
        color: Colors.white,
        fontSize: 10,
        fontWeight: FontWeight.w600,
        letterSpacing: .3,
      ),
    ),
  );
}

bool slugKomik(String slug) =>
    slug.startsWith('mg--') ||
    slug.startsWith('mw--') ||
    slug.startsWith('mh--');

/// Kartu anime — port `AnimeCard.kt`: poster 2:3 radius 14 mengapung tanpa
/// kotak/bingkai, scrim kaki poster, badge episode + skor di dalam poster,
/// judul di bawahnya.
class AnimeTile extends StatelessWidget {
  const AnimeTile(
    this.anime, {
    super.key,
    required this.onTap,
    this.rank,
    this.urutan = 0,
  });
  final Anime anime;
  final VoidCallback onTap;
  final int? rank;

  /// Urutan sebaris untuk stagger animasi scroll sangat tipis.
  final int urutan;
  @override
  Widget build(BuildContext context) {
    final ep = episodeBadgeText(anime.episode);
    final skor = anime.score.trim();
    final sub = anime.type.trim().isNotEmpty
        ? anime.type.trim()
        : anime.status.trim();
    return MunculSaatScroll(
      penanda: 'tile:${anime.slug}',
      urutan: urutan,
      child: Semantics(
        button: true,
        label: '${judul(anime)}${ep == null ? '' : ', episode $ep'}',
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              AspectRatio(
                aspectRatio: 2 / 3,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      ColoredBox(color: K.surface),
                      Poster(
                        anime.poster,
                        slug: anime.slug,
                        label: judul(anime),
                      ),
                      const DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            stops: [.62, 1],
                            colors: [Color(0x00000000), Color(0xB3000000)],
                          ),
                        ),
                      ),
                      if (ep != null)
                        Positioned(
                          left: 7,
                          bottom: 7,
                          child: EpisodeBadge(ep, komik: slugKomik(anime.slug)),
                        ),
                      if (skor.isNotEmpty)
                        Positioned(
                          right: 7,
                          top: 7,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: .68),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              spacing: 3,
                              children: [
                                const Text(
                                  '★',
                                  style: TextStyle(
                                    color: K.gold,
                                    fontSize: 10.5,
                                  ),
                                ),
                                Text(
                                  formatScore(skor),
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      if (rank != null)
                        Positioned(
                          left: 9,
                          top: 9,
                          child: Text(
                            '${rank!}'.padLeft(2, '0'),
                            style: TextStyle(
                              fontSize: 10,
                              color: Colors.white.withValues(alpha: .85),
                              fontWeight: FontWeight.w700,
                              letterSpacing: 1,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // minLines = 2 di Kotlin: tinggi judul selalu 2 baris.
                    SizedBox(
                      height: 32,
                      child: Text(
                        judul(anime),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: K.text,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          height: 16 / 12.5,
                        ),
                      ),
                    ),
                    if (sub.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        sub,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: K.muted, fontSize: 10),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class Tag extends StatelessWidget {
  const Tag(
    this.text, {
    super.key,
    this.accent = false,
    this.icon,
    this.iconColor = Colors.white,
  });
  final String text;
  final bool accent;
  final IconData? icon;
  final Color iconColor;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
    decoration: BoxDecoration(
      color: accent ? K.action : Colors.black.withValues(alpha: .65),
      borderRadius: BorderRadius.circular(8),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (icon != null) ...[
          Icon(icon, size: 11, color: iconColor),
          const SizedBox(width: 3),
        ],
        Flexible(
          child: Text(
            text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 10,
              color: Colors.white,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ],
    ),
  );
}

/// Port `KartuUpdate` Kotlin: kartu radius 22, poster penuh setinggi 174,
/// lencana episode di kiri bawah, judul dua baris di dalam kartu.
class KartuUpdate extends StatelessWidget {
  const KartuUpdate(
    this.anime, {
    super.key,
    required this.onTap,
    this.urutan = 0,
  });
  final Anime anime;
  final VoidCallback onTap;

  /// Urutan sebaris untuk stagger animasi scroll sangat tipis.
  final int urutan;

  @override
  Widget build(BuildContext context) {
    final ep = episodeBadgeText(anime.episode);
    final lencanaRilis = anime.countdownText.isNotEmpty
        ? anime.countdownText
        : anime.releaseDisplay;
    return MunculSaatScroll(
      penanda: 'update:${anime.slug}',
      urutan: urutan,
      child: Semantics(
        button: true,
        label: '${judul(anime)}${ep == null ? '' : ', episode $ep'}',
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(22),
            child: ColoredBox(
              color: K.kartuTipis,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(
                    height: 174,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        Poster(
                          anime.poster,
                          slug: anime.slug,
                          label: judul(anime),
                        ),
                        if (ep != null || lencanaRilis.isNotEmpty)
                          Positioned(
                            left: 9,
                            bottom: 9,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.black.withValues(alpha: .65),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Text(
                                ep != null
                                    ? (slugKomik(anime.slug)
                                          ? 'Ch $ep'
                                          : 'Ep $ep')
                                    : lencanaRilis,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(11, 9, 11, 9),
                      child: Text(
                        judul(anime),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: K.text,
                          fontSize: 12,
                          height: 15.5 / 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class AnimeRail extends StatelessWidget {
  const AnimeRail(
    this.items, {
    super.key,
    required this.onOpen,
    this.ranked = false,
    this.berkartu = false,
  });
  final List<Anime> items;
  final ValueChanged<Anime> onOpen;
  final bool ranked;

  /// Pakai [KartuUpdate] (rail Update Terbaru di Beranda).
  final bool berkartu;
  @override
  Widget build(BuildContext context) => SizedBox(
    // Lebar 130: poster 2:3 = 195, judul 2 baris + subjudul di bawahnya.
    height: berkartu ? 232 : 259,
    child: ListView.separated(
      padding: EdgeInsets.symmetric(
        horizontal: KyoraDimensScope.of(context).paddingLayar,
      ),
      scrollDirection: Axis.horizontal,
      itemCount: items.length,
      separatorBuilder: (_, _) => const SizedBox(width: 12),
      itemBuilder: (_, i) => SizedBox(
        width: 130,
        child: berkartu
            ? KartuUpdate(
                items[i],
                onTap: () => onOpen(items[i]),
                urutan: i % 4,
              )
            : AnimeTile(
                items[i],
                onTap: () => onOpen(items[i]),
                rank: ranked ? i + 1 : null,
                urutan: i % 4,
              ),
      ),
    ),
  );
}

/// Daftar kartu baris, sama dengan seksi Selesai Tayang di Beranda.
class AnimeRows extends StatelessWidget {
  const AnimeRows(
    this.items, {
    super.key,
    required this.onOpen,
    this.controller,
    this.footer,
    this.header,
  });
  final List<Anime> items;
  final ValueChanged<Anime> onOpen;
  final ScrollController? controller;
  final Widget? footer, header;
  @override
  Widget build(BuildContext context) {
    final pad = KyoraDimensScope.of(context).paddingLayar;
    return CustomScrollView(
      controller: controller,
      slivers: [
        if (header != null) SliverToBoxAdapter(child: header),
        SliverPadding(
          padding: EdgeInsets.fromLTRB(pad, 4, pad, 0),
          sliver: SliverList.separated(
            itemCount: items.length,
            separatorBuilder: (_, _) => const SizedBox(height: 10),
            itemBuilder: (context, i) => AnimeListRow(
              anime: items[i],
              onTap: () => onOpen(items[i]),
              urutan: i % 3,
            ),
          ),
        ),
        if (footer != null) SliverToBoxAdapter(child: footer),
        SliverToBoxAdapter(
          child: SizedBox(height: 24 + MediaQuery.paddingOf(context).bottom),
        ),
      ],
    );
  }
}

/// Satu baris kartu anime horizontal — port `AnimeListRow` di `AnimeCard.kt`.
/// Dipakai oleh seksi Selesai di Beranda dan daftar hasil di Pencarian supaya
/// judul utuh tidak terpotong seperti pada grid sempit.
class AnimeListRow extends StatelessWidget {
  const AnimeListRow({
    super.key,
    required this.anime,
    required this.onTap,
    this.index,
    this.urutan = 0,
    this.maksGenre = 2,
  });

  final Anime anime;
  final VoidCallback onTap;
  final int? index;

  /// Jumlah chip genre; sisanya diringkas jadi "+n" bila lebih dari 2.
  final int maksGenre;

  /// Urutan untuk stagger animasi scroll sangat tipis.
  final int urutan;

  String? _labelEpisode(Anime a) {
    // Kotlin: totalEpisodes ?: badge episode, lalu suffix " Eps".
    final t =
        (a.totalEpisodes.trim().isNotEmpty
                ? a.totalEpisodes.trim()
                : episodeBadgeText(a.episode) ?? '')
            .trim();
    if (t.isEmpty) return null;
    return t.toLowerCase().contains('eps') ? t : '$t Eps';
  }

  @override
  Widget build(BuildContext context) {
    final eps = _labelEpisode(anime);
    final status = anime.status.trim();
    final tanggal = anime.isUpcoming && anime.labelRilis.isNotEmpty
        ? anime.labelRilis
        : anime.tanggal.trim();
    final skor = anime.score.trim();

    final sinopsis = anime.synopsis.trim();
    final studio = anime.studio.trim();
    const kecil = TextStyle(color: K.muted, fontSize: 12);

    final isi = Padding(
      padding: const EdgeInsets.fromLTRB(12, 5, 12, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 5,
        children: [
          if (eps != null || status.isNotEmpty || tanggal.isNotEmpty)
            Row(
              spacing: 5,
              children: [
                if (eps != null) _InfoChip(eps),
                Expanded(
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: status.isEmpty
                        ? const SizedBox.shrink()
                        : _InfoChip(status),
                  ),
                ),
                if (tanggal.isNotEmpty) _InfoChip(tanggal),
              ],
            ),
          Text(
            judul(anime),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: K.text,
              fontSize: 16,
              fontWeight: FontWeight.w700,
              height: 21 / 16,
            ),
          ),
          if (anime.genres.isNotEmpty)
            Row(
              spacing: 6,
              children: [
                for (final g in anime.genres.take(maksGenre))
                  Flexible(child: _InfoChip(g, netral: true)),
                if (maksGenre > 2 && anime.genres.length > maksGenre)
                  _InfoChip(
                    '+${anime.genres.length - maksGenre}',
                    netral: true,
                  ),
              ],
            ),
          if (studio.isNotEmpty || skor.isNotEmpty)
            Row(
              children: [
                if (studio.isNotEmpty)
                  Flexible(
                    child: Text(
                      studio,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: kecil,
                    ),
                  ),
                if (studio.isNotEmpty && skor.isNotEmpty)
                  const Text('  •  ', style: kecil),
                if (skor.isNotEmpty) ...[
                  const Icon(KyoraIcons.star, size: 13, color: K.gold),
                  const SizedBox(width: 3),
                  Text(
                    formatScore(skor),
                    style: const TextStyle(
                      color: K.text,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ],
            ),
          if (sinopsis.isNotEmpty)
            Text(
              sinopsis,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: kecil.copyWith(height: 16 / 12),
            ),
        ],
      ),
    );

    return MunculSaatScroll(
      penanda: 'baris:${anime.slug}',
      urutan: urutan,
      child: Material(
        color: K.surface,
        borderRadius: BorderRadius.circular(22),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Stack(
            children: [
              Padding(
                padding: const EdgeInsets.only(left: 116),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    minHeight: 176,
                    minWidth: double.infinity,
                  ),
                  child: isi,
                ),
              ),
              Positioned(
                left: 0,
                top: 0,
                bottom: 0,
                width: 116,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    Poster(
                      anime.poster,
                      slug: anime.slug,
                      width: 116,
                      label: judul(anime),
                    ),
                    if (index != null)
                      Positioned(
                        left: 0,
                        top: 0,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 9,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.58),
                            borderRadius: const BorderRadius.only(
                              bottomRight: Radius.circular(12),
                            ),
                          ),
                          child: Text(
                            '${index! + 1}',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _InfoChip extends StatelessWidget {
  const _InfoChip(this.teks, {this.netral = false});
  final String teks;
  final bool netral;

  @override
  Widget build(BuildContext context) => Container(
    padding: EdgeInsets.symmetric(horizontal: netral ? 8 : 6.5, vertical: 2.5),
    decoration: BoxDecoration(
      color: K.tagIsi,
      borderRadius: BorderRadius.circular(50),
    ),
    child: Text(
      teks,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        color: netral ? K.muted : K.tagTeks,
        fontSize: netral ? 10 : 9.5,
        height: 13 / (netral ? 10 : 9.5),
        fontWeight: FontWeight.w600,
      ),
    ),
  );
}

/// Daftar skeleton baris — geometri `AnimeListSkeleton` Kotlin lewat
/// [KyoraListSkeleton]. [tepi] bawaan 0 karena pemanggil Flutter sudah
/// memberi padding layar sendiri (Kotlin: 13 di dalam lebarkan 16).
class AnimeListSkeleton extends StatelessWidget {
  const AnimeListSkeleton({
    super.key,
    this.count = 8,
    this.tepi = 0,
    this.jarak = 10,
  });
  final int count;
  final double tepi;
  final double jarak;

  @override
  Widget build(BuildContext context) =>
      KyoraListSkeleton(count: count, tepi: tepi, jarak: jarak);
}

/// Menjalankan animasi [child] (bingkai, warna nama, tag) hanya saat terlihat
/// di layar dan setelah transisi buka halaman selesai.
class AnimasiHemat extends StatefulWidget {
  const AnimasiHemat({super.key, required this.child});
  final Widget child;

  @override
  State<AnimasiHemat> createState() => _AnimasiHematState();
}

class _AnimasiHematState extends State<AnimasiHemat> {
  ScrollPosition? _posisi;
  Animation<double>? _transisi;
  bool _aktif = false;
  double _cekTerakhir = -1e9;
  bool _cekTerjadwal = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _posisi?.removeListener(_cek);
    _posisi = Scrollable.maybeOf(context)?.position?..addListener(_cek);
    _transisi?.removeStatusListener(_status);
    _transisi = ModalRoute.of(context)?.animation?..addStatusListener(_status);
    _nanti();
  }

  @override
  void didUpdateWidget(AnimasiHemat old) {
    super.didUpdateWidget(old);
    _nanti();
  }

  void _status(AnimationStatus _) => _nanti();

  void _nanti() {
    // Gulir memicu listener tiap frame untuk semua item chat; cukup
    // periksa ulang tiap ~120px geseran supaya scroll tidak berebut
    // dengan pengukuran posisi puluhan gelembung.
    final piksel = _posisi?.pixels;
    if (piksel != null &&
        _transisi?.isCompleted != false &&
        (piksel - _cekTerakhir).abs() < 120) {
      return;
    }
    if (_cekTerjadwal) return;
    _cekTerjadwal = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _cekTerjadwal = false;
      _cekTerakhir = _posisi?.pixels ?? _cekTerakhir;
      _cek();
    });
  }

  void _cek() {
    if (!mounted) return;
    final kotak = context.findRenderObject();
    final layar = Scrollable.maybeOf(context)?.context.findRenderObject();
    var terlihat = _transisi?.isCompleted ?? true;
    if (terlihat && kotak is RenderBox && layar is RenderBox) {
      final y = kotak.localToGlobal(Offset.zero, ancestor: layar).dy;
      terlihat = y < layar.size.height && y + kotak.size.height > 0;
    }
    if (terlihat != _aktif) setState(() => _aktif = terlihat);
  }

  @override
  void dispose() {
    _posisi?.removeListener(_cek);
    _transisi?.removeStatusListener(_status);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => TickerMode(
    enabled: _aktif,
    child: RepaintBoundary(child: widget.child),
  );
}

/// Badge disusun dua per baris. Baris yang terlalu lebar diperkecil utuh.
class BarisBadgeDua extends StatelessWidget {
  const BarisBadgeDua({
    super.key,
    required this.children,
    this.jarak = 8,
    this.tengah = false,
  });
  final List<Widget> children;
  final double jarak;
  final bool tengah;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: tengah
        ? CrossAxisAlignment.center
        : CrossAxisAlignment.start,
    children: [
      for (var i = 0; i < children.length; i += 2)
        Padding(
          padding: const EdgeInsets.only(top: 5),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              spacing: jarak,
              children: children.sublist(
                i,
                i + 2 > children.length ? children.length : i + 2,
              ),
            ),
          ),
        ),
    ],
  );
}
