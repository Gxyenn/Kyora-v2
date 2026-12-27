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

/// Sisa jeda ganti nama/username dari `*_change_available_at` (epoch ms):
/// `Bisa diganti lagi dalam X hari Y jam`, kosong bila sudah boleh diganti
/// (cerminan `teksSisaHari` + `handleCooldownLeft` Kotlin).
String teksSisaJedaProfil(int availableAt, {int? sekarang}) {
  final sisa =
      availableAt - (sekarang ?? DateTime.now().millisecondsSinceEpoch);
  if (availableAt <= 0 || sisa <= 0) return '';
  final hari = sisa ~/ 86400000;
  final jam = (sisa % 86400000) ~/ 3600000;
  final teks = hari > 0
      ? '$hari hari $jam jam'
      : jam > 0
      ? '$jam jam'
      : '${(sisa ~/ 60000).clamp(1, 59)} menit';
  return 'Bisa diganti lagi dalam $teks';
}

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
    final buka = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Khusus Premium'),
        content: Text(isi),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Tutup'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Buka Premium'),
          ),
        ],
      ),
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
    final buang = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Buang perubahan?'),
        content: const Text('Perubahanmu belum disimpan.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Lanjut edit'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Buang'),
          ),
        ],
      ),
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
              constraints: const BoxConstraints(maxWidth: 680),
              child: Column(
                children: [
                  Padding(
                    padding: EdgeInsets.fromLTRB(pad, 8, pad, 4),
                    child: Row(
                      children: [
                        Material(
                          color: K.kartuTipis,
                          shape: const CircleBorder(),
                          clipBehavior: Clip.antiAlias,
                          child: InkWell(
                            onTap: () => Navigator.of(context).maybePop(),
                            child: const SizedBox(
                              width: 44,
                              height: 44,
                              child: Icon(
                                KyoraIcons.arrowBack,
                                size: 18,
                                color: K.text,
                                semanticLabel: 'Kembali',
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        const Expanded(
                          child: Text(
                            'Edit Profil',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: K.text,
                              fontSize: 20,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -0.4,
                            ),
                          ),
                        ),
                        FilledButton(
                          onPressed: berubah && !_busy ? _simpanSemua : null,
                          child: _busy
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Text('Simpan'),
                        ),
                      ],
                    ),
                  ),
                  if (_pesan != null)
                    Padding(
                      padding: EdgeInsets.fromLTRB(pad, 8, pad, 0),
                      child: Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: (_galat ? K.rose : K.success).withValues(
                            alpha: 0.12,
                          ),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              _galat ? KyoraIcons.info : KyoraIcons.checkCircle,
                              size: 17,
                              color: _galat ? K.rose : K.success,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                _pesan!,
                                style: TextStyle(
                                  color: _galat ? K.rose : K.text,
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                  height: 17 / 12.5,
                                ),
                              ),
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
                              _baris(
                                const ['Profil', 'Badge', 'Bingkai', 'Privasi'],
                                _tab,
                                (i) => _tab = i,
                              ),
                              const SizedBox(height: 16),
                              IgnorePointer(
                                ignoring: _busy,
                                child: switch (_tab) {
                                  0 => _identitas(user),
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

  Widget _baris(List<String> nama, int aktif, ValueChanged<int> pilih) =>
      SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            for (var i = 0; i < nama.length; i++)
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: ChoiceChip(
                  label: Text(nama[i]),
                  selected: aktif == i,
                  showCheckmark: false,
                  onSelected: (_) => setState(() => pilih(i)),
                ),
              ),
          ],
        ),
      );

  Widget _identitas(UserProfile user) {
    // Sisa jeda dari `/me` (`name/handle_change_available_at`, epoch ms)
    // yang ikut tersimpan mentah di `user.data`; pemilik bebas jeda.
    final bebasJeda = AppConfig.isOwner(user.email) || user.isOwner;
    final sisaNama = bebasJeda
        ? ''
        : teksSisaJedaProfil(intOf(user.data['name_change_available_at']));
    final sisaHandle = bebasJeda
        ? ''
        : teksSisaJedaProfil(intOf(user.data['handle_change_available_at']));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _labelField('Nama tampilan', '${_nama.text.length}/24'),
        TextField(
          controller: _nama,
          maxLength: 24,
          enabled: sisaNama.isEmpty,
          textCapitalization: TextCapitalization.words,
          decoration: InputDecoration(
            counterText: '',
            helperText: sisaNama.isEmpty ? null : sisaNama,
          ),
        ),
        const SizedBox(height: 16),
        _labelField('Username', '${_handle.text.length}/20'),
        TextField(
          controller: _handle,
          maxLength: 20,
          enabled: sisaHandle.isEmpty,
          autocorrect: false,
          enableSuggestions: false,
          decoration: InputDecoration(
            prefixText: '@',
            counterText: '',
            helperText: sisaHandle.isEmpty
                ? 'Bisa diganti 1× per 7 hari'
                : sisaHandle,
          ),
        ),
        const SizedBox(height: 16),
        _labelField('Bio', '${_bio.text.length}/160'),
        TextField(
          controller: _bio,
          maxLength: 160,
          minLines: 2,
          maxLines: 4,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(counterText: ''),
        ),
      ],
    );
  }

  Widget _labelField(String teks, String hitungan) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Row(
      children: [
        Expanded(
          child: Text(
            teks,
            style: const TextStyle(
              color: K.secondaryText,
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        Text(hitungan, style: const TextStyle(color: K.muted, fontSize: 11)),
      ],
    ),
  );

  Widget _pratinjau(UserProfile user) => Column(
    children: [
      SizedBox(
        height: 180,
        child: Stack(
          children: [
            Positioned.fill(
              bottom: 40,
              child: GestureDetector(
                onTap: _busy ? null : _menuBanner,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(18),
                  child: ColoredBox(
                    color: K.surface,
                    child: ProfileBackdrop(
                      url: _bgUrl,
                      blur: _blur,
                      type: _bgType,
                      scale: _scale,
                      shiftX: _shiftX,
                      shiftY: _shiftY,
                      radius: 0,
                    ),
                  ),
                ),
              ),
            ),
            Positioned(
              top: 8,
              right: 8,
              child: IconButton.filledTonal(
                tooltip: 'Ubah banner',
                onPressed: _busy ? null : _menuBanner,
                icon: const Icon(Icons.photo_camera_rounded, size: 18),
              ),
            ),
            Align(
              alignment: Alignment.bottomCenter,
              child: GestureDetector(
                onTap: _busy ? null : _menuFoto,
                child: Stack(
                  children: [
                    FramedAvatar(
                      url: _avatarUrl,
                      size: 84,
                      frameId: _frame,
                      userId: user.id,
                      badgeColor: user.isDeveloper || user.isAdmin
                          ? K.gold
                          : null,
                    ),
                    Positioned(
                      right: 0,
                      bottom: 0,
                      child: CircleAvatar(
                        radius: 13,
                        backgroundColor: K.accent,
                        child: const Icon(
                          Icons.photo_camera_rounded,
                          size: 14,
                          color: Colors.white,
                          semanticLabel: 'Ubah foto profil',
                        ),
                      ),
                    ),
                  ],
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
        cadangan: K.text,
        ukuran: 17,
        fontWeight: FontWeight.w800,
        textAlign: TextAlign.center,
      ),
      if (_handleBersih.isNotEmpty)
        Text(
          '@$_handleBersih',
          style: const TextStyle(color: K.muted, fontSize: 12),
        ),
    ],
  );

  Future<void> _lembar(
    String judul,
    List<(IconData, String, VoidCallback)> menu, {
    Widget? tambahan,
  }) => showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (ctx) => SafeArea(
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(judul, style: const TextStyle(fontWeight: FontWeight.w800)),
            ?tambahan,
            for (final (ikon, label, aksi) in menu)
              ListTile(
                leading: Icon(ikon),
                title: Text(label),
                onTap: () {
                  Navigator.pop(ctx);
                  aksi();
                },
              ),
          ],
        ),
      ),
    ),
  );

  void _menuFoto() => _lembar(
    'Foto profil',
    [
      (Icons.image_rounded, 'Pilih dari galeri', _gantiAvatar),
      (Icons.delete_rounded, 'Hapus foto', _hapusFoto),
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
                    child: GestureDetector(
                      onTap: () {
                        Navigator.pop(context);
                        _pakaiIkon(ikon.url);
                      },
                      child: ClipOval(
                        child: Poster(
                          ikon.url,
                          width: 56,
                          height: 56,
                          label: ikon.label.isEmpty
                              ? 'Ikon profil'
                              : ikon.label,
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
      (Icons.image_rounded, 'Pilih gambar atau GIF', _pilihBanner),
      (Icons.movie_rounded, 'Pilih video MP4', _pilihVideoBanner),
      if (_bgUrl.isNotEmpty && _bgType != 'video')
        (Icons.tune_rounded, 'Atur posisi, zoom, dan blur', _aturBanner),
      if (_bgUrl.isNotEmpty && _bgType == 'video')
        (
          Icons.blur_on_rounded,
          _blur ? 'Matikan blur' : 'Buramkan video',
          () => setState(() => _blur = !_blur),
        ),
      if (_bgUrl.isNotEmpty)
        (Icons.delete_rounded, 'Hapus banner', _hapusBanner),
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

  static const _khusus = Text(
    'Gaya badge dan bingkai khusus Developer/admin.',
    style: TextStyle(color: K.muted, fontSize: 12),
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
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(vertical: 18, horizontal: 6),
          decoration: BoxDecoration(
            color: const Color(0x0AFFFFFF),
            borderRadius: BorderRadius.circular(16),
          ),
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
                      width: 36,
                      height: 36,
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
                                color: gaya.bentuk == b ? K.text : K.muted,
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
                      borderRadius: BorderRadius.circular(11),
                      color: gaya.ikon.id == ikon.id
                          ? gaya.warna.warna.withValues(alpha: .22)
                          : K.border.withValues(alpha: .22),
                    ),
                    alignment: Alignment.center,
                    child: ikon.ikon == null
                        ? Text(
                            '—',
                            style: TextStyle(
                              color: gaya.ikon.id == ikon.id ? K.text : K.muted,
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                            ),
                          )
                        : Icon(
                            ikon.ikon,
                            size: 18,
                            color: gaya.ikon.id == ikon.id
                                ? warnaTeksTag(gaya.warna.warna)
                                : K.muted,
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
                ('off', 'Off', K.muted),
              ])
                Expanded(
                  child: Center(
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => ubah(gaya.copyWith(centang: id)),
                      child: Container(
                        width: 38,
                        height: 38,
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
  }) => GestureDetector(
    behavior: HitTestBehavior.opaque,
    onTap: onTap,
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: terpilih ? warna.withValues(alpha: .24) : K.elevated,
        borderRadius: BorderRadius.circular(50),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          awalan,
          const SizedBox(width: 6),
          Text(
            label,
            style: TextStyle(
              color: terpilih ? warnaTeksTag(warna) : K.text,
              fontSize: 11,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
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
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => setState(() => _frame = id),
      child: Container(
        width: 66,
        padding: const EdgeInsets.symmetric(vertical: 7),
        decoration: BoxDecoration(
          color: aktif ? K.pilihanBrush : K.elevated,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(
          children: [
            FramedAvatar(
              url: _avatarUrl,
              size: 40,
              frameId: id,
              userId: context.read<AppState>().user?.id ?? '',
              badgeColor: colors.isEmpty ? K.muted : colors.first,
            ),
            const SizedBox(height: 5),
            Text(
              name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: aktif ? K.text : K.muted,
                fontSize: 10,
                fontWeight: aktif ? FontWeight.w800 : FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _privasiCard(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      if (_activityPublic == null && _activityError == null)
        const Text(
          'Memuat pengaturan privasi…',
          style: TextStyle(color: K.muted, fontSize: 12),
        )
      else if (_activityError != null && _activityPublic == null)
        Row(
          children: [
            Expanded(
              child: Text(
                _activityError!,
                style: const TextStyle(color: K.rose, fontSize: 12),
              ),
            ),
            TextButton(
              onPressed: () {
                setState(() {
                  _activityError = null;
                  _activityPublic = null;
                });
                _loadExtras();
              },
              child: const Text('Coba lagi'),
            ),
          ],
        )
      else
        Container(
          decoration: BoxDecoration(
            color: const Color(0x0AFFFFFF),
            borderRadius: BorderRadius.circular(16),
          ),
          child: SwitchListTile.adaptive(
            contentPadding: const EdgeInsets.symmetric(horizontal: 12),
            secondary: Icon(
              (_activityPublic ?? true)
                  ? Icons.public_rounded
                  : Icons.lock_rounded,
              color: K.secondaryText,
              size: 22,
            ),
            title: const Text(
              'Aktivitas publik',
              style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
            ),
            subtitle: Text(
              (_activityPublic ?? true)
                  ? 'Orang lain bisa melihat komentar dan riwayat tontonmu.'
                  : 'Hanya kamu yang bisa melihat komentar dan riwayat tontonmu.',
              style: const TextStyle(color: K.muted, fontSize: 11.5),
            ),
            value: _activityPublic ?? true,
            onChanged: (v) => setState(() => _activityPublic = v),
          ),
        ),
      if (_activityError != null && _activityPublic != null)
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text(
            _activityError!,
            style: const TextStyle(color: K.rose, fontSize: 11),
          ),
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
