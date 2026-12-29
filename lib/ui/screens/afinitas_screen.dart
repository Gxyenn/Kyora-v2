import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/config.dart';
import '../../data/extra_models.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../kyora_icons.dart';
import '../theme.dart';
import '../widgets/warna_nama.dart';
import '../widgets/afinitas_orbit.dart';
import '../widgets/avatar_frame.dart';
import '../widgets/clan_badge.dart';
import '../widgets/common.dart';
import '../widgets/tag_user.dart';
import '../widgets/verified_badge.dart';
import 'public_profile_screen.dart';

/// Afinitas — peta hubungan Partner/Best Friend/Sibling/Trusted.
class AfinitasScreen extends StatefulWidget {
  const AfinitasScreen({super.key});
  @override
  State<AfinitasScreen> createState() => _AfinitasScreenState();
}

class _AfinitasScreenState extends State<AfinitasScreen> {
  AffinityState? _state;
  bool _loading = true, _busy = false;
  int _tab = 0;
  // Arah geser isi: 1 ke tab kanan, -1 ke tab kiri.
  int _arah = 1;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      // Muat ulang tidak mengosongkan isi yang sudah tampil.
      _loading = _state == null;
      _error = null;
    });
    try {
      final state = await context.read<AppState>().cloud.affinityState();
      if (!mounted) return;
      setState(() {
        _state = state;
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

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
      await _load();
    } catch (e) {
      if (mounted) message(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Tambah afinitas: pencarian khusus teman — disaring dari daftar
  /// teman sendiri (Kotlin AfinitasScreen.kt:322-326), bukan pencarian
  /// semua akun, karena server mensyaratkan berteman.
  Future<void> _tambah([AffinityKind? awal]) async {
    final cloud = context.read<AppState>().cloud;
    List<ChatPerson> teman = [];
    try {
      teman = (await cloud.friends()).friends;
    } catch (_) {}
    if (!mounted) return;
    final pilihan =
        await showSheetHalus<({ChatPerson user, AffinityKind kind})>(
          context: context,
          isScrollControlled: true,
          backgroundColor: K.sheetSurface,
          builder: (_) => _SheetTambahAfinitas(teman: teman, awal: awal),
        );
    if (pilihan == null || !mounted) return;
    await _run(() => cloud.requestAffinity(pilihan.user.id, pilihan.kind));
  }

  /// Akhiri hubungan aktif selalu lewat dialog konfirmasi + jeda 24 jam
  /// (Kotlin AfinitasScreen.kt:158-172).
  Future<void> _akhiri(AffinityEntry e) async {
    final yakin = await showDialogHalus<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        backgroundColor: K.sheetSurface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: const Text('Akhiri hubungan?'),
        content: Text(
          'Afinitas ${e.kind.label.toLowerCase()} dengan ${e.name} akan '
          'berakhir. Permintaan baru bisa dikirim setelah 24 jam.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: const Text('Batal'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: const Text('Akhiri', style: TextStyle(color: K.rose)),
          ),
        ],
      ),
    );
    if (yakin != true || !mounted) return;
    await _run(() => context.read<AppState>().cloud.endAffinity(e.id));
  }

  Widget _entry(AffinityEntry e, String mode) => Container(
    margin: const EdgeInsets.only(bottom: 10),
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: K.surface,
      borderRadius: BorderRadius.circular(18),
    ),
    child: Row(
      children: [
        GestureDetector(
          onTap: e.userId.isEmpty
              ? null
              : () => openPage(context, PublicProfileScreen(userId: e.userId)),
          child: FramedAvatar(
            url: e.avatarUrl,
            size: 42,
            frameId: e.avatarFrame,
            userId: e.userId,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Flexible(
                    child: NamaBercentangUser(
                      nama: e.name,
                      centang: warnaCentang(
                        developer: e.isDeveloper,
                        admin: e.role == 'admin',
                        premium: e.premium,
                        tag: e.tag,
                        devTagStyle: e.devTagStyle,
                        adminTagStyle: e.adminTagStyle,
                      ),
                      bingkai: bingkaiCentangUntuk(
                        developer: e.isDeveloper,
                        admin: e.role == 'admin',
                        tag: e.tag,
                        devTagStyle: e.devTagStyle,
                        adminTagStyle: e.adminTagStyle,
                      ),
                      avatarFrame: e.avatarFrame,
                      warna: K.text,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(width: 6),
                  LencanaPeranUser(
                    developer: e.isDeveloper,
                    admin: e.role == 'admin',
                    tag: e.tag,
                    devTagStyle: e.devTagStyle,
                    adminTagStyle: e.adminTagStyle,
                    fontSize: 9.5,
                  ),
                  // Badge clan (bila diketahui): diketuk masuk clan-nya.
                  LencanaClanUser(e.userId, tinggi: 32),
                ],
              ),
              const SizedBox(height: 2),
              Row(
                children: [
                  IkonRelasiAfinitas(e.kind, ukuran: 13),
                  const SizedBox(width: 4),
                  Flexible(
                    child: Text(
                      '${e.kind.label} · ${e.active ? 'aktif' : (e.fromMe ? 'menunggu jawaban' : 'mengirim permintaan')}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: gayaAfinitas(e.kind).$1,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        if (mode == 'incoming') ...[
          IconButton(
            tooltip: 'Tolak',
            onPressed: _busy
                ? null
                : () => _run(
                    () => context.read<AppState>().cloud.decideAffinity(
                      e.id,
                      e.kind,
                      false,
                    ),
                  ),
            icon: const Icon(KyoraIcons.close, size: 19, color: K.rose),
          ),
          IconButton(
            tooltip: 'Terima',
            onPressed: _busy
                ? null
                : () => _run(
                    () => context.read<AppState>().cloud.decideAffinity(
                      e.id,
                      e.kind,
                      true,
                    ),
                  ),
            icon: Icon(KyoraIcons.checkCircle, size: 21, color: K.success),
          ),
        ] else
          IconButton(
            tooltip: mode == 'outgoing' ? 'Batalkan' : 'Akhiri afinitas',
            onPressed: _busy
                ? null
                : () => mode == 'outgoing'
                      ? _run(
                          () => context.read<AppState>().cloud.cancelAffinity(
                            e.id,
                          ),
                        )
                      : _akhiri(e),
            icon: Icon(KyoraIcons.close, size: 19, color: K.muted),
          ),
      ],
    ),
  );

  List<Widget> _peta(AffinityState state) {
    final user = context.read<AppState>().user;
    void tambah(AffinityKind kind) {
      final jumlah = state.active.where((e) => e.kind.wire == kind.wire).length;
      if (!_busy && jumlah < kind.limit) _tambah(kind);
    }

    return [
      AfinitasOrbit(
        avatarUrl: user?.avatar ?? '',
        avatarFrame: user?.avatarFrame ?? '',
        userId: user?.id ?? '',
        aktif: state.active,
        onBuka: (e) {
          if (e.userId.isNotEmpty) {
            openPage(context, PublicProfileScreen(userId: e.userId));
          }
        },
        onTambah: tambah,
      ),
      const SizedBox(height: 16),
      for (final k in AffinityKind.semua)
        KartuJenisAfinitas(
          kind: k,
          jumlah: state.active.where((e) => e.kind.wire == k.wire).length,
          onTap: () => tambah(k),
        ),
    ];
  }

  void _pilihTab(int i) {
    if (i == _tab) return;
    setState(() {
      _arah = i > _tab ? 1 : -1;
      _tab = i;
    });
  }

  Duration get _lama => MediaQuery.disableAnimationsOf(context)
      ? Duration.zero
      : const Duration(milliseconds: 320);

  /// Pil tab dengan penanda yang meluncur ke tab terpilih.
  Widget _bilahTab() => Container(
    padding: const EdgeInsets.all(4),
    decoration: BoxDecoration(
      color: K.surface,
      borderRadius: BorderRadius.circular(50),
    ),
    child: SizedBox(
      height: 34,
      child: Stack(
        children: [
          AnimatedAlign(
            duration: _lama,
            curve: Curves.easeOutCubic,
            alignment: Alignment(_tab - 1.0, 0),
            child: FractionallySizedBox(
              widthFactor: 1 / 3,
              heightFactor: 1,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: K.primaryBrush,
                  borderRadius: BorderRadius.circular(50),
                ),
              ),
            ),
          ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < 3; i++)
                Expanded(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => _pilihTab(i),
                    child: Center(
                      child: AnimatedDefaultTextStyle(
                        duration: _lama,
                        style: DefaultTextStyle.of(context).style.copyWith(
                          color: _tab == i ? Colors.white : K.muted,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                        child: Text(const ['Aktif', 'Masuk', 'Keluar'][i]),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    ),
  );

  /// Popup pengaturan afinitas (ikon gear di samping +): dua saklar
  /// yang dulu nempel di tab Aktif/Masuk sekarang di sini.
  Future<void> _pengaturan() async {
    final state = _state;
    if (state == null) return;
    var publik = state.publicEnabled;
    var permintaan = state.requestsEnabled;
    await showSheetHalus<void>(
      context: context,
      backgroundColor: K.sheetSurface,
      builder: (sheet) => StatefulBuilder(
        builder: (sheet, setSheet) => Padding(
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Row(
                children: [
                  Icon(KyoraIcons.settings, size: 17, color: K.accent),
                  SizedBox(width: 8),
                  Text(
                    'Pengaturan Afinitas',
                    style: TextStyle(
                      color: K.text,
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                title: const Text(
                  'Tampilkan afinitas di profil',
                  style: TextStyle(fontSize: 13.5),
                ),
                subtitle: const Text(
                  'Hubunganmu terlihat di Overview profil',
                  style: TextStyle(color: K.muted, fontSize: 11.5),
                ),
                value: publik,
                onChanged: _busy
                    ? null
                    : (v) {
                        setSheet(() => publik = v);
                        _aturPreferensi(v, permintaan);
                      },
              ),
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                title: const Text(
                  'Terima permintaan afinitas',
                  style: TextStyle(fontSize: 13.5),
                ),
                subtitle: const Text(
                  'Teman bisa mengajakmu berafinitas',
                  style: TextStyle(color: K.muted, fontSize: 11.5),
                ),
                value: permintaan,
                onChanged: _busy
                    ? null
                    : (v) {
                        setSheet(() => permintaan = v);
                        _aturPreferensi(publik, v);
                      },
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _aturPreferensi(bool publik, bool permintaan) => _run(
    () => context.read<AppState>().cloud.setAffinityPreferences(
      publicEnabled: publik,
      requestsEnabled: permintaan,
    ),
  );

  @override
  Widget build(BuildContext context) {
    final state = _state;
    final list = state == null
        ? const <AffinityEntry>[]
        : _tab == 0
        ? state.active
        : _tab == 1
        ? state.incoming
        : state.outgoing;
    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        title: const Text('Afinitas'),
        actions: [
          IconButton(
            tooltip: 'Pengaturan afinitas',
            onPressed: state == null || _busy ? null : _pengaturan,
            icon: const Icon(KyoraIcons.settings, color: K.muted),
          ),
          IconButton(
            tooltip: 'Tambah afinitas',
            onPressed: _loading || _busy ? null : () => _tambah(),
            icon: Icon(KyoraIcons.plus, color: K.accent),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
          children: [
            _bilahTab(),
            const SizedBox(height: 14),
            AnimatedSwitcher(
              duration: _lama,
              switchInCurve: Curves.easeOutCubic,
              switchOutCurve: Curves.easeInCubic,
              layoutBuilder: (sekarang, lama) => Stack(
                alignment: Alignment.topCenter,
                children: [...lama, ?sekarang],
              ),
              transitionBuilder: (child, animasi) {
                // Isi baru masuk dari arah tab yang dituju, isi lama keluar
                // ke arah sebaliknya.
                final masuk = child.key == ValueKey(_tab);
                return FadeTransition(
                  opacity: animasi,
                  child: SlideTransition(
                    position: Tween(
                      begin: Offset((masuk ? _arah : -_arah) * .18, 0),
                      end: Offset.zero,
                    ).animate(animasi),
                    child: child,
                  ),
                );
              },
              child: Column(
                key: ValueKey(_tab),
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (_tab == 0 && state != null && !_loading) ..._peta(state),
                  if (_loading)
                    const AnimeListSkeleton(count: 4)
                  else if (_error != null)
                    StatusPanel(title: _error!, onRetry: _load)
                  else if (list.isEmpty && _tab != 0)
                    StatusPanel(
                      title: _tab == 1
                          ? 'Tidak ada permintaan masuk'
                          : 'Tidak ada permintaan keluar',
                      subtitle: 'Tekan tombol + untuk mengundang teman.',
                      icon: KyoraIcons.favoriteBorder,
                    )
                  else
                    for (final e in list)
                      _entry(
                        e,
                        _tab == 0
                            ? 'active'
                            : (_tab == 1 ? 'incoming' : 'outgoing'),
                      ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Isi sheet tambah afinitas: pilih jenis + saring teman lokal.
class _SheetTambahAfinitas extends StatefulWidget {
  const _SheetTambahAfinitas({required this.teman, this.awal});
  final List<ChatPerson> teman;
  final AffinityKind? awal;
  @override
  State<_SheetTambahAfinitas> createState() => _SheetTambahAfinitasState();
}

class _SheetTambahAfinitasState extends State<_SheetTambahAfinitas> {
  final _cari = TextEditingController();
  late AffinityKind _kind = widget.awal ?? AffinityKind.friend;
  String _kata = '';

  @override
  void dispose() {
    _cari.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final hasil = saringTemanAfinitas(widget.teman, _kata);
    return Padding(
      padding: EdgeInsets.fromLTRB(
        16,
        16,
        16,
        MediaQuery.viewInsetsOf(context).bottom + 16,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Tambah afinitas',
            style: TextStyle(
              color: K.text,
              fontSize: 16,
              fontWeight: FontWeight.w800,
            ),
          ),
          const Text(
            'Hanya teman yang bisa diajak',
            style: TextStyle(color: K.muted, fontSize: 11.5),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final k in AffinityKind.semua)
                ChoiceChip(
                  avatar: IkonRelasiAfinitas(k, ukuran: 15),
                  label: Text(k.label),
                  selected: _kind == k,
                  selectedColor: gayaAfinitas(k).$1.withValues(alpha: .22),
                  onSelected: (_) => setState(() => _kind = k),
                ),
            ],
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _cari,
            onChanged: (v) => setState(() => _kata = v),
            decoration: const InputDecoration(
              hintText: 'Cari nama teman atau ID',
              prefixIcon: Icon(KyoraIcons.search, size: 18),
            ),
          ),
          const SizedBox(height: 6),
          if (hasil.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Text(
                widget.teman.isEmpty
                    ? 'Belum ada teman. Tambah teman di Chat.'
                    : 'Tidak ada teman yang cocok.',
                style: const TextStyle(color: K.muted, fontSize: 12),
              ),
            )
          else
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 320),
              child: ListView(
                shrinkWrap: true,
                children: [
                  for (final p in hasil)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: FramedAvatar(
                        url: p.avatar,
                        size: 36,
                        frameId: p.avatarFrame,
                        userId: p.id,
                      ),
                      title: NamaWarna(
p.name,
id: idWarnaNama(p.avatarFrame),
cadangan: K.text,
ukuran: 15,
),
                      subtitle: p.publicId.isEmpty
                          ? null
                          : Text('#${p.publicId}'),
                      trailing: Icon(
                        KyoraIcons.chevronRight,
                        size: 16,
                        color: K.muted,
                      ),
                      onTap: () =>
                          Navigator.pop(context, (user: p, kind: _kind)),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
