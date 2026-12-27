import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../../core/config.dart';
import '../../data/cloud_api.dart';
import '../../data/media_upload.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../kyora_icons.dart';
import '../theme.dart';
import '../widgets/avatar_frame.dart';
import '../widgets/common.dart';
import '../widgets/profile_backdrop.dart';
import '../widgets/tag_user.dart';
import '../widgets/verified_badge.dart';
import '../widgets/warna_nama.dart';
import 'background_adjust_screen.dart';
import 'image_crop_screen.dart';
import 'premium_screen.dart';

/// Edit Profil — port `ProfileSettingsScreen.kt`: foto/avatar (potong + ikon),
/// banner/background (blur, zoom, geser), nama/bio/username, lencana & bingkai,
/// serta privasi aktivitas publik.
class ProfileSettingsScreen extends StatefulWidget {
  const ProfileSettingsScreen({super.key});
  @override
  State<ProfileSettingsScreen> createState() => _ProfileSettingsScreenState();
}

class _ProfileSettingsScreenState extends State<ProfileSettingsScreen> {
  final _picker = ImagePicker();
  final _nama = TextEditingController();
  final _bio = TextEditingController();
  final _handle = TextEditingController();
  late bool _initialized = false;

  String _avatarUrl = '';
  String _bgUrl = '';
  String _bgType = 'image';
  bool _blur = false;
  double _scale = 1, _shiftX = 0, _shiftY = 0;
  // Media terunggah yang belum disimpan; dihapus bila diganti/dibuang.
  String? _bgDrafUrl;
  String? _avatarDrafUrl;
  String _frame = '';
  int _tab = 0;
  int _tabBadge = 0;
  CloudApi? _cloud;
  bool _busy = false;

  String? _pesan;
  bool _galat = false;
  List<({String id, String url, String label})> _avatarIcons = [];

  // Editor tag rakitan bebas: pilihan lokal + kode tersimpan di server.
  GayaTagUser? _tagDipilih;
  String _tagTersimpan = '';

  bool? _activityPublic;
  bool? _activityTersimpan;
  String? _activityError;

  @override
  void initState() {
    super.initState();
    for (final c in [_nama, _bio, _handle]) {
      c.addListener(_segarkanForm);
    }
  }

  void _segarkanForm() {
    if (mounted) setState(() {});
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialized) return;
    _initialized = true;
    final app = context.read<AppState>();
    _cloud = app.cloud;
    final user = app.user;
    if (user != null) {
      _avatarUrl = user.avatar;
      _bgUrl = user.background;
      _bgType = user.backgroundType;
      _blur = user.backgroundBlur;
      _scale = user.backgroundScale.clamp(1, 3);
      _shiftX = user.backgroundShiftX.clamp(-0.5, 0.5);
      _shiftY = user.backgroundShiftY.clamp(-0.5, 0.5);
      _nama.text = user.name;
      _bio.text = user.bio;
      _handle.text = user.handle;
      _frame = user.avatarFrame;
      _siapkanTag(user);
    }
    _loadExtras();
  }

  @override
  void dispose() {
    // Keluar layar dengan banner draf belum disimpan: hapus di latar.
    final draf = [?_bgDrafUrl, ?_avatarDrafUrl];
    if (draf.isNotEmpty) _cloud?.hapusSemuaDiLatar(draf);
    for (final c in [_nama, _bio, _handle]) {
      c.removeListener(_segarkanForm);
    }
    _nama.dispose();
    _bio.dispose();
    _handle.dispose();
    super.dispose();
  }

  Future<void> _loadExtras() async {
    final app = context.read<AppState>();
    final user = app.user;
    if (user == null) return;
    try {
      final settings = await app.cloud.remoteSettings();
      final items = objectsOf(objectOf(settings['avatar_icons'])['items']);
      if (mounted) {
        setState(() {
          _avatarIcons = [
            for (final it in items)
              if (textOf(it['url'], textOf(it['link'])).isNotEmpty)
                (
                  id: textOf(it['id']),
                  url: textOf(it['url'], textOf(it['link'])),
                  label: textOf(it['label']),
                ),
          ];
        });
      }
    } catch (_) {
      // Ikon pilihan bersifat pelengkap.
    }
    try {
      final activity = await app.cloud.profileActivity(user.id);
      if (mounted) {
        setState(() {
          _activityPublic = activity.isPublic;
          _activityTersimpan = activity.isPublic;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _activityError = 'Gagal memuat pengaturan privasi.';
        });
      }
    }
  }

  void _info(String text, {bool error = false}) {
    if (!mounted) return;
    setState(() {
      _pesan = text;
      _galat = error;
    });
  }

  bool _isGif(XFile file, List<int> bytes) =>
      adalahGif(mime: file.mimeType, nama: file.name, bytes: bytes);

  /// Dialog gate Premium (`infoJeda` Kotlin): judul "Khusus Premium",
  /// tombol "Tutup" + "Buka Premium".
  Future<void> _dialogKhususPremium(String isi) async {
    final buka = await showKyoraDialog<bool>(
      context,
      judul: 'Khusus Premium',
      isi: isi,
      labelBatal: 'Tutup',
      labelKonfirmasi: 'Buka Premium',
    );
    if (buka == true && mounted) {
      await openPage(context, const PremiumScreen());
    }
  }

  Future<void> _gantiAvatar() async {
    if (_busy) return;
    try {
      final file = await _picker.pickImage(source: ImageSource.gallery);
      if (file == null || !mounted) return;
      final bytes = await file.readAsBytes();
      if (!mounted) return;
      final app = context.read<AppState>();
      if (_isGif(file, bytes)) {
        // GIF khusus Premium/admin/Developer; diunggah apa adanya (tanpa
        // potong) supaya animasinya tetap jalan — persis Kotlin. Pengguna
        // biasa ditolak dengan dialog gate, bukan dipotong jadi PNG.
        final galat = galatGifAvatar(
          bytes: bytes,
          aksesPremium: app.premiumAccess,
        );
        if (galat != null) {
          if (!app.premiumAccess) {
            await _dialogKhususPremium(galat);
          } else {
            _info(galat, error: true);
          }
          return;
        }
        setState(() => _busy = true);
        _info('Mengunggah foto profil…');
        final url = await app.cloud.uploadMedia(bytes, 'image/gif', 'avatar');
        _drafAvatar(url);
        return;
      }
      final cropped = await Navigator.of(context).push<Uint8List>(
        MaterialPageRoute(
          builder: (_) => ImageCropScreen(
            bytes: bytes,
            title: 'Atur foto profil',
            aspectRatio: 1,
          ),
        ),
      );
      if (cropped == null || !mounted) return;
      setState(() => _busy = true);
      _info('Mengunggah foto profil…');
      final url = await app.cloud.uploadMedia(cropped, 'image/png', 'avatar');
      _drafAvatar(url);
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      _info(friendlyError(e), error: true);
    }
  }

  void _drafAvatar(String url) {
    if (!mounted) {
      _cloud?.hapusDiLatar(url);
      return;
    }
    _buangDrafAvatar();
    setState(() {
      _avatarDrafUrl = url;
      _avatarUrl = url;
      _busy = false;
      _pesan = null;
    });
  }

  void _buangDrafAvatar() {
    if (_avatarDrafUrl != null) _cloud?.hapusDiLatar(_avatarDrafUrl);
    _avatarDrafUrl = null;
  }

  void _pakaiIkon(String url) {
    _buangDrafAvatar();
    setState(() => _avatarUrl = url);
  }

  void _hapusFoto() {
    final user = context.read<AppState>().user;
    if (user == null) return;
    final bawaan = user.googleAvatar.isNotEmpty
        ? user.googleAvatar
        : (_avatarIcons.isNotEmpty ? _avatarIcons.first.url : '');
    if (bawaan.isEmpty) {
      _info('Tidak ada foto bawaan untuk dikembalikan.', error: true);
      return;
    }
    _pakaiIkon(bawaan);
  }

  Future<void> _pilihBanner() async {
    final app = context.read<AppState>();
    final user = app.user;
    if (user == null || _busy) return;
    if (!app.premiumAccess) {
      await _dialogKhususPremium(
        'Banner gambar/GIF khusus Premium, admin, dan Developer. '
        'Buka Premium untuk memasang banner di profilmu.',
      );
      return;
    }
    try {
      final file = await _picker.pickImage(source: ImageSource.gallery);
      if (file == null || !mounted) return;
      final bytes = await file.readAsBytes();
      if (!mounted) return;
      Uint8List kirim = bytes;
      String mime = 'image/png';
      String tipe = 'image';
      if (_isGif(file, bytes)) {
        final galat = galatBannerBergerak(
          bytes: bytes,
          aksesPremium: app.premiumAccess,
          video: false,
        );
        if (galat != null) {
          _info(galat, error: true);
          return;
        }
        tipe = 'gif';
        mime = 'image/gif';
      } else {
        final cropped = await Navigator.of(context).push<Uint8List>(
          MaterialPageRoute(
            builder: (_) => ImageCropScreen(
              bytes: bytes,
              title: 'Atur banner profil',
              aspectRatio: 16 / 9,
            ),
          ),
        );
        if (cropped == null || !mounted) return;
        kirim = cropped;
      }
      setState(() => _busy = true);
      _info('Mengunggah banner…');
      final url = await app.cloud.uploadMedia(kirim, mime, 'background');
      if (!mounted) {
        app.cloud.hapusDiLatar(url);
        return;
      }
      // Ganti media: draf banner sebelumnya dibuang.
      if (_bgDrafUrl != null && _bgDrafUrl != url) {
        app.cloud.hapusDiLatar(_bgDrafUrl);
      }
      setState(() {
        _bgDrafUrl = url;
        _bgUrl = url;
        _bgType = tipe;
        _busy = false;
        _pesan = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      _info(friendlyError(e), error: true);
    }
  }

  Future<void> _pilihVideoBanner() async {
    final app = context.read<AppState>();
    final user = app.user;
    if (user == null || _busy) return;
    if (!app.premiumAccess) {
      await _dialogKhususPremium(
        'Banner gambar/GIF khusus Premium, admin, dan Developer. '
        'Buka Premium untuk memasang banner di profilmu.',
      );
      return;
    }
    try {
      final file = await _picker.pickVideo(source: ImageSource.gallery);
      if (file == null || !mounted) return;
      final bytes = await file.readAsBytes();
      if (!mounted) return;
      final galat = galatBannerBergerak(
        bytes: bytes,
        aksesPremium: app.premiumAccess,
        video: true,
      );
      if (galat != null) {
        _info(galat, error: true);
        return;
      }
      setState(() => _busy = true);
      _info('Mengunggah video banner…');
      final url = await app.cloud.uploadMedia(
        Uint8List.fromList(bytes),
        'video/mp4',
        'background',
      );
      if (!mounted) {
        app.cloud.hapusDiLatar(url);
        return;
      }
      if (_bgDrafUrl != null && _bgDrafUrl != url) {
        app.cloud.hapusDiLatar(_bgDrafUrl);
      }
      setState(() {
        _bgDrafUrl = url;
        _bgUrl = url;
        _bgType = 'video';
        _busy = false;
        _pesan = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      _info(friendlyError(e), error: true);
    }
  }

  void _hapusBanner() {
    if (_bgDrafUrl != null) _cloud?.hapusDiLatar(_bgDrafUrl);
    setState(() {
      _bgDrafUrl = null;
      _bgUrl = '';
      _bgType = 'image';
      _blur = false;
      _scale = 1;
      _shiftX = 0;
      _shiftY = 0;
    });
  }

  String get _handleBersih =>
      _handle.text.trim().replaceFirst(RegExp(r'^@+'), '');

  void _siapkanTag(UserProfile user) {
    final dev =
        AppConfig.isOwner(user.email) ||
        user.isOwner ||
        user.isDeveloper ||
        user.tag.trim().toLowerCase() == 'developer';
    final kode = dev
        ? user.devTagStyle
        : (user.adminTagStyle.isEmpty
              ? 'azure.kapsul.perisai'
              : user.adminTagStyle);
    _tagDipilih = gayaTagUser(kode);
    _tagTersimpan = _tagDipilih!.kode;
  }

  bool _bannerBerubah(UserProfile u) =>
      _bgUrl != u.background ||
      (_bgUrl.isNotEmpty &&
          (_bgType != u.backgroundType ||
              _blur != u.backgroundBlur ||
              _scale != u.backgroundScale.clamp(1, 3) ||
              _shiftX != u.backgroundShiftX.clamp(-0.5, 0.5) ||
              _shiftY != u.backgroundShiftY.clamp(-0.5, 0.5)));

  /// Hanya bagian yang berubah yang dikirim ke server.
  List<Future<void> Function()> _perubahan(AppState app, UserProfile u) => [
    if (_avatarUrl != u.avatar)
      () async {
        await app.updateAvatar(_avatarUrl);
        _avatarDrafUrl = null;
      },
    if (_bannerBerubah(u))
      () async {
        await app.updateBackground(
          url: _bgUrl,
          blur: _blur,
          type: _bgType,
          scale: _scale,
          shiftX: _shiftX,
          shiftY: _shiftY,
        );
        _bgDrafUrl = null;
      },
    if (_nama.text.trim() != u.name) () => app.rename(_nama.text),
    if (_bio.text.trim() != u.bio) () => app.updateBio(_bio.text),
    if (_handleBersih != u.handle) () => app.setHandle(_handleBersih),
    if (_frame != u.avatarFrame) () => app.setAvatarFrame(_frame),
    if ((u.isDeveloper || u.isAdmin) && _tagDipilih!.kode != _tagTersimpan)
      () async {
        await app.setTagStyle(_tagDipilih!.kode);
        _tagTersimpan = _tagDipilih!.kode;
      },
    if (_activityPublic != _activityTersimpan)
      () async {
        await app.cloud.setActivityPublic(_activityPublic!);
        _activityTersimpan = _activityPublic;
      },
  ];

  Future<void> _simpanSemua() async {
    final app = context.read<AppState>();
    final user = app.user;
    if (user == null || _busy) return;
    FocusScope.of(context).unfocus();
    final daftar = _perubahan(app, user);
    setState(() => _busy = true);
    final galat = <String>[];
    // Satu gagal tidak membatalkan yang lain; yang gagal tetap bisa diulang.
    for (final simpan in daftar) {
      try {
        await simpan();
      } catch (e) {
        galat.add(friendlyError(e));
      }
    }
    if (!mounted) return;
    setState(() => _busy = false);
    _info(
      galat.isEmpty ? 'Profil tersimpan.' : galat.join('\n'),
      error: galat.isNotEmpty,
    );
  }

  Future<void> _konfirmasiKeluar() async {
    if (_busy) return;
    final buang = await showKyoraDialog<bool>(
      context,
      judul: 'Buang perubahan?',
      isi: 'Perubahanmu belum disimpan.',
      labelBatal: 'Lanjut edit',
      labelKonfirmasi: 'Buang',
      bahaya: true,
    );
    if (buang == true && mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final user = app.user;
    final pad = KyoraDimensScope.of(context).paddingLayar;
    final berubah = user != null && _perubahan(app, user).isNotEmpty;
    return PopScope(
      canPop: !berubah && !_busy,
      onPopInvokedWithResult: (keluar, _) {
        if (!keluar) _konfirmasiKeluar();
      },
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                maxWidth: K.lebarMaksPengaturan,
              ),
              child: Column(
                children: [
                  Padding(
                    padding: EdgeInsets.fromLTRB(pad, 8, pad, 4),
                    child: Row(
                      children: [
                        KyoraTombolIkon(
                          ikon: KyoraIcons.arrowBack,
                          label: 'Kembali',
                          ukuran: 44,
                          ukuranIkon: 20,
                          onTap: () => Navigator.of(context).maybePop(),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            'Edit Profil',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: KyoraTeks.headline,
                          ),
                        ),
                        const SizedBox(width: 12),
                        KyoraTombol(
                          label: 'Simpan',
                          memuat: _busy,
                          onTap: berubah && !_busy ? _simpanSemua : null,
                        ),
                      ],
                    ),
                  ),
                  if (_pesan != null)
                    Padding(
                      padding: EdgeInsets.fromLTRB(pad, 8, pad, 0),
                      // Banner status §7.5, teks penuh (galat bisa
                      // beberapa baris) + X tutup.
                      child: KyoraSurface(
                        level: KyoraSurfaceLevel.bar,
                        borderRadius: BorderRadius.circular(
                          K.radiusBannerStatus,
                        ),
                        padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
                        child: Row(
                          children: [
                            Icon(
                              _galat ? KyoraIcons.info : KyoraIcons.checkCircle,
                              size: 20,
                              color: _galat ? K.dangerText : K.successText,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                _pesan!,
                                style: TextStyle(
                                  color: K.textPrimary,
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                  height: 17 / 12.5,
                                ),
                              ),
                            ),
                            KyoraTombolTutup(
                              onTap: () => setState(() => _pesan = null),
                            ),
                          ],
                        ),
                      ),
                    ),
                  Expanded(
                    child: user == null
                        ? const StatusPanel(
                            title: 'Masuk untuk mengedit profil',
                            icon: KyoraIcons.person,
                          )
                        : ListView(
                            padding: EdgeInsets.fromLTRB(pad, 12, pad, 32),
                            children: [
                              _pratinjau(user),
                              const SizedBox(height: 16),
                              KyoraTabDalam(
                                label: const [
                                  'Profil',
                                  'Badge',
                                  'Bingkai',
                                  'Privasi',
                                ],
                                terpilih: _tab,
                                onPilih: (i) => setState(() => _tab = i),
                              ),
                              const SizedBox(height: 16),
                              IgnorePointer(
                                ignoring: _busy,
                                child: switch (_tab) {
                                  0 => _identitas(),
                                  1 => _badge(user),
                                  2 => _bingkai(user),
                                  _ => _privasiCard(context),
                                },
                              ),
                            ],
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

  /// Subkategori editor badge: chip filter §7.2 (terpilih
  /// accentTint + centang), membungkus di layar sempit/font besar.
  Widget _baris(List<String> nama, int aktif, ValueChanged<int> pilih) => Wrap(
    spacing: 8,
    runSpacing: 8,
    children: [
      for (var i = 0; i < nama.length; i++)
        KyoraChip(
          label: nama[i],
          terpilih: aktif == i,
          onTap: () => setState(() => pilih(i)),
        ),
    ],
  );

  Widget _identitas() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _labelField('Nama tampilan', '${_nama.text.length}/24'),
      KyoraKolom(
        controller: _nama,
        hint: 'Nama tampilan',
        maxLength: 24,
        textCapitalization: TextCapitalization.words,
      ),
      const SizedBox(height: 16),
      _labelField('Username', '${_handle.text.length}/20'),
      KyoraKolom(
        controller: _handle,
        hint: '@username',
        maxLength: 20,
        autocorrect: false,
        enableSuggestions: false,
      ),
      const SizedBox(height: 8),
      Text('Bisa diganti 1× per 7 hari', style: KyoraTeks.caption),
      const SizedBox(height: 16),
      _labelField('Bio', '${_bio.text.length}/160'),
      KyoraKolom(
        controller: _bio,
        hint: 'Ceritakan tentang dirimu',
        maxLength: 160,
        minLines: 2,
        maxLines: 4,
        textCapitalization: TextCapitalization.sentences,
      ),
    ],
  );

  Widget _labelField(String teks, String hitungan) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Row(
      children: [
        Expanded(
          child: Text(
            teks,
            style: TextStyle(
              color: K.textSecondary,
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        Text(
          hitungan,
          style: KyoraTeks.caption.copyWith(
            fontFeatures: KyoraTeks.fiturAngkaTabular,
          ),
        ),
      ],
    ),
  );

  Widget _pratinjau(UserProfile user) => Column(
    children: [
      // Banner blok warna + scrim bawah 60% (§2.3); avatar menumpang
      // tepi bawah tanpa ter-clip (§7.6), ketuk untuk ganti.
      SizedBox(
        height: 140 + 42,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              height: 140,
              child: Semantics(
                button: true,
                label: 'Ubah banner',
                child: KyoraClickable(
                  onTap: _busy ? null : _menuBanner,
                  borderRadius: BorderRadius.circular(K.radiusKartu),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(K.radiusKartu),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        ColoredBox(color: K.surface2),
                        ProfileBackdrop(
                          url: _bgUrl,
                          blur: _blur,
                          type: _bgType,
                          scale: _scale,
                          shiftX: _shiftX,
                          shiftY: _shiftY,
                          radius: 0,
                        ),
                        const DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              stops: [0.45, 1],
                              colors: [Colors.transparent, K.mediaScrim],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            Positioned(
              top: 8,
              right: 8,
              child: Semantics(
                button: true,
                label: 'Ubah banner',
                child: KyoraClickable(
                  tight: true,
                  onTap: _busy ? null : _menuBanner,
                  borderRadius: BorderRadius.circular(K.radiusPil),
                  child: Container(
                    width: 40,
                    height: 40,
                    decoration: const BoxDecoration(
                      color: K.mediaScrim,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      KyoraIcons.image,
                      size: 20,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
            ),
            Align(
              alignment: Alignment.bottomCenter,
              child: Semantics(
                button: true,
                label: 'Ubah foto profil',
                child: KyoraClickable(
                  tight: true,
                  onTap: _busy ? null : _menuFoto,
                  borderRadius: BorderRadius.circular(K.radiusPil),
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      FramedAvatar(
                        url: _avatarUrl,
                        size: 84,
                        frameId: _frame,
                        userId: user.id,
                        badgeColor: user.isDeveloper || user.isAdmin
                            ? K.premium
                            : null,
                      ),
                      Positioned(
                        right: 0,
                        bottom: 0,
                        child: Container(
                          width: 26,
                          height: 26,
                          decoration: BoxDecoration(
                            color: K.accent,
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            KyoraIcons.image,
                            size: 14,
                            color: K.onAccent,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
      const SizedBox(height: 8),
      NamaWarna(
        _nama.text.trim().isEmpty ? user.name : _nama.text.trim(),
        id: idWarnaNama(_frame),
        cadangan: K.textPrimary,
        ukuran: 17,
        fontWeight: FontWeight.w800,
        textAlign: TextAlign.center,
      ),
      if (_handleBersih.isNotEmpty)
        Text('@$_handleBersih', style: KyoraTeks.caption),
    ],
  );

  Future<void> _lembar(
    String judul,
    List<(IconData, String, VoidCallback)> menu, {
    Widget? tambahan,
  }) => showKyoraSheet<void>(
    context,
    tinggiMaks: 0.75,
    builder: (ctx) => Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        KyoraSheetHeader(
          judul: judul,
          ikon: KyoraIcons.image,
          onClose: () => Navigator.pop(ctx),
        ),
        ?tambahan,
        KyoraListGroup(
          jarakBawah: 0,
          baris: [
            for (final (ikon, label, aksi) in menu)
              KyoraListRow(
                judul: label,
                ikon: ikon,
                jenis: label.startsWith('Hapus')
                    ? KyoraJenisBaris.merusak
                    : KyoraJenisBaris.aksi,
                onTap: () {
                  Navigator.pop(ctx);
                  aksi();
                },
              ),
          ],
        ),
      ],
    ),
  );

  void _menuFoto() => _lembar(
    'Foto profil',
    [
      (KyoraIcons.image, 'Pilih dari galeri', _gantiAvatar),
      (KyoraIcons.deleteSweep, 'Hapus foto', _hapusFoto),
    ],
    tambahan: _avatarIcons.isEmpty
        ? null
        : SizedBox(
            height: 72,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.all(8),
              children: [
                for (final ikon in _avatarIcons)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: Semantics(
                      button: true,
                      selected: _avatarUrl == ikon.url,
                      label: ikon.label.isEmpty ? 'Ikon profil' : ikon.label,
                      child: KyoraClickable(
                        tight: true,
                        onTap: () {
                          Navigator.pop(context);
                          _pakaiIkon(ikon.url);
                        },
                        borderRadius: BorderRadius.circular(K.radiusPil),
                        child: Container(
                          padding: const EdgeInsets.all(2),
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: _avatarUrl == ikon.url
                                  ? K.accent
                                  : Colors.transparent,
                              width: 2,
                            ),
                          ),
                          child: ClipOval(
                            child: Poster(
                              ikon.url,
                              width: 52,
                              height: 52,
                              label: ikon.label.isEmpty
                                  ? 'Ikon profil'
                                  : ikon.label,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
  );

  void _menuBanner() {
    if (!context.read<AppState>().premiumAccess) {
      _dialogKhususPremium(
        'Banner gambar/GIF/video khusus Premium, admin, dan Developer.',
      );
      return;
    }
    _lembar('Banner profil', [
      (KyoraIcons.image, 'Pilih gambar atau GIF', _pilihBanner),
      (KyoraIcons.movieCreation, 'Pilih video MP4', _pilihVideoBanner),
      if (_bgUrl.isNotEmpty && _bgType != 'video')
        (KyoraIcons.settings, 'Atur posisi, zoom, dan blur', _aturBanner),
      if (_bgUrl.isNotEmpty && _bgType == 'video')
        (
          Icons.blur_on_rounded,
          _blur ? 'Matikan blur' : 'Buramkan video',
          () => setState(() => _blur = !_blur),
        ),
      if (_bgUrl.isNotEmpty)
        (KyoraIcons.deleteSweep, 'Hapus banner', _hapusBanner),
    ]);
  }

  Future<void> _aturBanner() async {
    final res = await Navigator.of(context).push<BackgroundAdjustResult>(
      MaterialPageRoute(
        builder: (_) => BackgroundAdjustScreen(
          imageUrl: _bgUrl,
          initialScale: _scale,
          initialShiftX: _shiftX,
          initialShiftY: _shiftY,
          initialBlur: _blur,
        ),
      ),
    );
    if (res == null || !mounted) return;
    setState(() {
      _scale = res.scale;
      _shiftX = res.shiftX;
      _shiftY = res.shiftY;
      _blur = res.blur;
    });
  }

  static const _khusus = KyoraBannerRingkas(
    ikon: KyoraIcons.lock,
    judul: 'Khusus Developer/admin',
    pesan: 'Gaya badge dan bingkai hanya untuk Developer/admin.',
  );

  Widget _badge(UserProfile user) =>
      user.isDeveloper || user.isAdmin ? _editorTag(user) : _khusus;

  Widget _bingkai(UserProfile user) => user.isDeveloper || user.isAdmin
      ? Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _frameTile('', 'Tanpa', const [], _frame),
            for (final f in avatarFrames)
              if (!f.premium || user.isDeveloper)
                _frameTile(f.id, f.name, f.colors, _frame),
          ],
        )
      : _khusus;

  Widget _editorTag(UserProfile user) {
    final pemilik = AppConfig.isOwner(user.email) || user.isOwner;
    final adalahDev =
        pemilik ||
        user.isDeveloper ||
        user.tag.trim().toLowerCase() == 'developer';
    final izin = izinTagUser(
      developer: adalahDev,
      admin: user.isAdmin,
      pemilik: pemilik,
      tag: user.tag,
    );
    final gaya = _tagDipilih!;
    final teksBadge = user.tag.trim().isEmpty
        ? (adalahDev ? 'DEVELOPER' : 'ADMIN')
        : user.tag.trim().toUpperCase();
    final warnaCek = warnaCentangDariGaya(gaya.kode);

    void ubah(GayaTagUser g) => setState(() => _tagDipilih = g);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Pratinjau: pita + centang, persis kotak preview Kotlin.
        KyoraSurface(
          level: KyoraSurfaceLevel.surface1,
          borderRadius: BorderRadius.circular(K.radiusBaris),
          padding: const EdgeInsets.symmetric(vertical: 18, horizontal: 6),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Flexible(
                child: TagUserBanner(gaya: gaya, teks: teksBadge, fontSize: 11),
              ),
              if (warnaCek != null) ...[
                const SizedBox(width: 8),
                CentangUser(warna: warnaCek, ukuran: 20, bingkai: gaya.bingkai),
              ],
            ],
          ),
        ),
        const SizedBox(height: 12),
        _baris(
          const ['Warna', 'Bentuk', 'Ikon', 'Tema', 'Bingkai', 'Centang'],
          _tabBadge,
          (i) => _tabBadge = i,
        ),
        const SizedBox(height: 12),
        if (_tabBadge == 0) ...[
          for (var i = 0; i < warnaTagUser.length; i += 7)
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                for (final w in warnaTagUser.skip(i).take(7))
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    // Memilih warna mereset tema (perilaku editor Kotlin).
                    onTap: () => ubah(gaya.copyWith(warna: w, hapusTema: true)),
                    child: Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: gaya.warna.id == w.id
                            ? w.warna.withValues(alpha: .22)
                            : Colors.transparent,
                      ),
                      alignment: Alignment.center,
                      child: Container(
                        width: 16,
                        height: 16,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: w.warna.withValues(alpha: .85),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
        ],
        if (_tabBadge == 1) ...[
          for (var i = 0; i < BentukTagUser.values.length; i += 4)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(
                children: [
                  for (final b in BentukTagUser.values.skip(i).take(4))
                    Expanded(
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => ubah(gaya.copyWith(bentuk: b)),
                        child: Column(
                          children: [
                            CustomPaint(
                              size: const Size(54, 24),
                              painter: _BentukPreviewPainter(
                                b,
                                gaya.warna.warna,
                              ),
                            ),
                            const SizedBox(height: 5),
                            Text(
                              b.nama,
                              style: TextStyle(
                                color: gaya.bentuk == b
                                    ? K.textPrimary
                                    : K.textMuted,
                                fontSize: 9.5,
                                fontWeight: gaya.bentuk == b
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  for (
                    var sisa = 4 - BentukTagUser.values.skip(i).take(4).length;
                    sisa > 0;
                    sisa--
                  )
                    const Expanded(child: SizedBox()),
                ],
              ),
            ),
        ],
        if (_tabBadge == 2) ...[
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final ikon in ikonTagUser)
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => ubah(gaya.copyWith(ikon: ikon)),
                  child: Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(14),
                      color: gaya.ikon.id == ikon.id
                          ? gaya.warna.warna.withValues(alpha: .22)
                          : K.surface2,
                    ),
                    alignment: Alignment.center,
                    child: ikon.ikon == null
                        ? Text(
                            '—',
                            style: TextStyle(
                              color: gaya.ikon.id == ikon.id
                                  ? K.textPrimary
                                  : K.textMuted,
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                            ),
                          )
                        : Icon(
                            ikon.ikon,
                            size: 18,
                            color: gaya.ikon.id == ikon.id
                                ? warnaTeksTag(gaya.warna.warna)
                                : K.textMuted,
                            semanticLabel: ikon.nama,
                          ),
                  ),
                ),
            ],
          ),
        ],
        if (_tabBadge == 3) ...[
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final tema in izin.temaBolehDipilih)
                _chipPilihan(
                  label: tema.nama,
                  terpilih: (gaya.tema?.id ?? 'klasik') == tema.id,
                  warna: gaya.warna.warna,
                  onTap: () => ubah(
                    tema.id == 'klasik'
                        ? gaya.copyWith(hapusTema: true)
                        : gaya.copyWith(tema: tema),
                  ),
                  awalan: Container(
                    width: 14,
                    height: 14,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: LinearGradient(
                        colors: [
                          gaya.warna.warna,
                          tema.id == 'klasik'
                              ? warnaPasanganTag(gaya.warna.warna)
                              : tema.warnaKedua,
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
        if (_tabBadge == 4) ...[
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final bingkai in izin.bingkaiBolehDipilih)
                _chipPilihan(
                  label: bingkai.nama,
                  terpilih: (gaya.bingkai ?? BingkaiTagUser.bawaan) == bingkai,
                  warna: gaya.warna.warna,
                  onTap: () => ubah(
                    bingkai == BingkaiTagUser.bawaan
                        ? gaya.copyWith(hapusBingkai: true)
                        : gaya.copyWith(bingkai: bingkai),
                  ),
                  awalan: CentangUser(
                    warna: warnaCek ?? warnaCentangBiru,
                    ukuran: 15,
                    bingkai: bingkai,
                  ),
                ),
            ],
          ),
        ],
        if (_tabBadge == 5) ...[
          Row(
            children: [
              for (final (id, _, warna) in [
                ...warnaCentangTagUser,
                ('off', 'Off', K.textMuted),
              ])
                Expanded(
                  child: Center(
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => ubah(gaya.copyWith(centang: id)),
                      child: Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: gaya.centang == id
                              ? warna.withValues(alpha: .22)
                              : Colors.transparent,
                        ),
                        alignment: Alignment.center,
                        child: id == 'off'
                            ? Text(
                                'Off',
                                style: TextStyle(
                                  color: warna,
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700,
                                ),
                              )
                            : Icon(KyoraIcons.verified, size: 20, color: warna),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ],
    );
  }

  Widget _chipPilihan({
    required String label,
    required bool terpilih,
    required Color warna,
    required VoidCallback onTap,
    required Widget awalan,
  }) => Semantics(
    button: true,
    selected: terpilih,
    label: label,
    child: KyoraClickable(
      tight: true,
      onTap: onTap,
      borderRadius: BorderRadius.circular(K.radiusPil),
      child: Container(
        constraints: const BoxConstraints(minHeight: 36),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: terpilih ? K.accentTint : K.surface2,
          borderRadius: BorderRadius.circular(K.radiusPil),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            awalan,
            const SizedBox(width: 6),
            if (terpilih) ...[
              Icon(KyoraIcons.checkCircle, size: 16, color: K.accentText),
              const SizedBox(width: 6),
            ],
            Text(
              label,
              style: TextStyle(
                color: terpilih ? K.textPrimary : K.textSecondary,
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    ),
  );

  Widget _frameTile(
    String id,
    String name,
    List<Color> colors,
    String current,
  ) {
    final aktif = current == id;
    return Semantics(
      button: true,
      selected: aktif,
      label: name,
      child: KyoraClickable(
        tight: true,
        onTap: () => setState(() => _frame = id),
        borderRadius: BorderRadius.circular(K.radiusMedia),
        child: Container(
          width: 72,
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
          decoration: BoxDecoration(
            color: aktif ? K.accentTint : K.surface2,
            borderRadius: BorderRadius.circular(K.radiusMedia),
          ),
          child: Column(
            children: [
              FramedAvatar(
                url: _avatarUrl,
                size: 40,
                frameId: id,
                userId: context.read<AppState>().user?.id ?? '',
                badgeColor: colors.isEmpty ? K.textMuted : colors.first,
              ),
              const SizedBox(height: 5),
              Text(
                name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: aktif ? K.textPrimary : K.textMuted,
                  fontSize: 11,
                  fontWeight: aktif ? FontWeight.w700 : FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _privasiCard(BuildContext context) => KyoraListGroup(
    label: 'Privasi',
    jarakBawah: 0,
    baris: [
      if (_activityPublic == null && _activityError == null)
        const KyoraListRow(
          judul: 'Aktivitas publik',
          subjudul: 'Memuat pengaturan privasi…',
          ikon: KyoraIcons.lock,
          jenis: KyoraJenisBaris.info,
        )
      else if (_activityError != null && _activityPublic == null)
        KyoraListRow(
          judul: 'Coba lagi',
          subjudul: _activityError,
          ikon: KyoraIcons.refresh,
          warnaIkon: K.dangerText,
          jenis: KyoraJenisBaris.aksi,
          onTap: () {
            setState(() {
              _activityError = null;
              _activityPublic = null;
            });
            _loadExtras();
          },
        )
      else
        KyoraListRow(
          judul: 'Aktivitas publik',
          subjudul: (_activityPublic ?? true)
              ? 'Orang lain bisa melihat komentar dan riwayat tontonmu.'
              : 'Hanya kamu yang bisa melihat komentar dan riwayat tontonmu.',
          ikon: KyoraIcons.lock,
          jenis: KyoraJenisBaris.sakelar,
          sakelar: _activityPublic ?? true,
          onSakelar: (v) => setState(() => _activityPublic = v),
        ),
      if (_activityError != null && _activityPublic != null)
        const KyoraListRow(
          judul: 'Gagal memuat pengaturan privasi',
          subjudul: 'Perubahan tetap bisa disimpan.',
          ikon: KyoraIcons.info,
          jenis: KyoraJenisBaris.info,
        ),
    ],
  );
}

/// Pratinjau bentuk pita 54x24 (`PilihanBentuk` Kotlin): isian gradien
/// `isianTag` — warna dasar & pasangannya digelapkan 18%/26%.
class _BentukPreviewPainter extends CustomPainter {
  _BentukPreviewPainter(this.bentuk, this.warna);
  final BentukTagUser bentuk;
  final Color warna;

  @override
  void paint(Canvas canvas, Size size) {
    final kedua = warnaPasanganTag(warna);
    canvas.drawPath(
      pathBentukTag(bentuk, size),
      Paint()
        ..shader = LinearGradient(
          colors: [
            Color.lerp(warna, Colors.black, .18)!,
            Color.lerp(kedua, Colors.black, .26)!,
          ],
        ).createShader(Offset.zero & size),
    );
  }

  @override
  bool shouldRepaint(_BentukPreviewPainter old) =>
      old.bentuk != bentuk || old.warna != warna;
}
