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
  bool _bgDirty = false;
  // Banner terunggah yang belum disimpan: draf media yang wajib dibersihkan
  // bila diganti/dibuang/layar ditutup (paritas drafMedia Kotlin).
  String? _bgDrafUrl;
  CloudApi? _cloud;
  bool _busy = false;

  /// Kunci aksi simpan yang sedang berjalan ('nama'/'bio'/'handle'/
  /// 'banner') supaya spinner hanya tampil di tombol aksi itu.
  String? _aksiSibuk;
  String? _pesan;
  bool _galat = false;
  List<({String id, String url, String label})> _avatarIcons = [];

  // Editor tag rakitan bebas: pilihan lokal + kode tersimpan di server.
  GayaTagUser? _tagDipilih;
  String _tagTersimpan = '';
  String _tagUserId = '';

  bool? _activityPublic;
  bool _activityBusy = false;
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
    }
    _loadExtras();
  }

  @override
  void dispose() {
    // Keluar layar dengan banner draf belum disimpan: hapus di latar.
    final draf = _bgDrafUrl;
    if (draf != null) _cloud?.hapusSemuaDiLatar([draf]);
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
      if (mounted) setState(() => _activityPublic = activity.isPublic);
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
        await app.updateAvatar(url);
        if (!mounted) return;
        setState(() {
          _avatarUrl = url;
          _busy = false;
        });
        _info('Foto profil tersimpan.');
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
      try {
        await app.updateAvatar(url);
      } catch (_) {
        app.cloud.hapusDiLatar(url);
        rethrow;
      }
      if (!mounted) return;
      setState(() {
        _avatarUrl = url;
        _busy = false;
      });
      _info('Foto profil tersimpan.');
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      _info(friendlyError(e), error: true);
    }
  }

  Future<void> _pakaiIkon(String url) async {
    if (_busy || url == _avatarUrl) return;
    setState(() => _busy = true);
    try {
      await context.read<AppState>().updateAvatar(url);
      if (!mounted) return;
      setState(() {
        _avatarUrl = url;
        _busy = false;
      });
      _info('Foto profil tersimpan.');
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      _info(friendlyError(e), error: true);
    }
  }

  Future<void> _hapusFoto() async {
    final app = context.read<AppState>();
    final user = app.user;
    if (user == null || _busy) return;
    final bawaan = user.googleAvatar.isNotEmpty
        ? user.googleAvatar
        : (_avatarIcons.isNotEmpty ? _avatarIcons.first.url : '');
    if (bawaan.isEmpty) {
      _info('Tidak ada foto bawaan untuk dikembalikan.', error: true);
      return;
    }
    setState(() => _busy = true);
    try {
      await app.updateAvatar(bawaan);
      if (!mounted) return;
      setState(() {
        _avatarUrl = bawaan;
        _busy = false;
      });
      _info('Foto profil dikembalikan ke bawaan.');
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      _info(friendlyError(e), error: true);
    }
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
        _bgDirty = true;
        _busy = false;
      });
      _info('Banner siap. Atur tampilan lalu tekan Simpan tampilan.');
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
        _bgDirty = true;
        _busy = false;
      });
      _info('Video siap. Atur tampilan lalu tekan Simpan tampilan.');
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      _info(friendlyError(e), error: true);
    }
  }

  Future<void> _simpanBanner() async {
    if (_busy || !_bgDirty) return;
    setState(() {
      _busy = true;
      _aksiSibuk = 'banner';
    });
    try {
      await context.read<AppState>().updateBackground(
        url: _bgUrl,
        blur: _blur,
        type: _bgType,
        scale: _scale,
        shiftX: _shiftX,
        shiftY: _shiftY,
      );
      _bgDrafUrl = null;
      if (!mounted) return;
      setState(() {
        _bgDirty = false;
        _busy = false;
        _aksiSibuk = null;
      });
      _info('Banner profil tersimpan.');
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _aksiSibuk = null;
      });
      _info(friendlyError(e), error: true);
    }
  }

  Future<void> _hapusBanner() async {
    if (_busy) return;
    // Draf banner yang belum disimpan ikut dibuang.
    if (_bgDrafUrl != null) {
      context.read<AppState>().cloud.hapusDiLatar(_bgDrafUrl);
      _bgDrafUrl = null;
    }
    setState(() => _busy = true);
    try {
      await context.read<AppState>().updateBackground(
        url: '',
        blur: false,
        type: 'image',
        scale: 1,
        shiftX: 0,
        shiftY: 0,
      );
      if (!mounted) return;
      setState(() {
        _bgUrl = '';
        _bgType = 'image';
        _blur = false;
        _scale = 1;
        _shiftX = 0;
        _shiftY = 0;
        _bgDirty = false;
        _busy = false;
      });
      _info('Banner profil dihapus.');
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      _info(friendlyError(e), error: true);
    }
  }

  Future<void> _simpanNama() async {
    if (_busy) return;
    final app = context.read<AppState>();
    final nama = _nama.text.trim();
    if (nama == app.user?.name) return;
    setState(() {
      _busy = true;
      _aksiSibuk = 'nama';
    });
    try {
      await app.rename(nama);
      if (!mounted) return;
      setState(() {
        _busy = false;
        _aksiSibuk = null;
      });
      _info('Nama tampilan tersimpan.');
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _aksiSibuk = null;
      });
      _info(friendlyError(e), error: true);
    }
  }

  Future<void> _simpanBio() async {
    if (_busy) return;
    final app = context.read<AppState>();
    if (_bio.text.trim() == app.user?.bio) return;
    setState(() {
      _busy = true;
      _aksiSibuk = 'bio';
    });
    try {
      await app.updateBio(_bio.text);
      if (!mounted) return;
      setState(() {
        _busy = false;
        _aksiSibuk = null;
      });
      _info('Bio tersimpan.');
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _aksiSibuk = null;
      });
      _info(friendlyError(e), error: true);
    }
  }

  Future<void> _simpanHandle() async {
    if (_busy) return;
    final app = context.read<AppState>();
    final raw = _handle.text.trim().replaceFirst(RegExp(r'^@+'), '');
    if (raw == app.user?.handle) return;
    setState(() {
      _busy = true;
      _aksiSibuk = 'handle';
    });
    try {
      await app.setHandle(raw);
      if (!mounted) return;
      setState(() {
        _busy = false;
        _aksiSibuk = null;
      });
      _info('Username tersimpan.');
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _aksiSibuk = null;
      });
      _info(friendlyError(e), error: true);
    }
  }

  Future<void> _pilihFrame(String id) async {
    if (_busy) return;
    final app = context.read<AppState>();
    if ((app.user?.avatarFrame ?? '') == id) return;
    setState(() => _busy = true);
    try {
      await app.setAvatarFrame(id);
      if (!mounted) return;
      setState(() => _busy = false);
      _info('Bingkai avatar diterapkan.');
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      _info(friendlyError(e), error: true);
    }
  }

  Future<void> _pilihTag(String code) async {
    if (_busy) return;
    final app = context.read<AppState>();
    final user = app.user;
    if (user == null) return;
    final current = user.isDeveloper ? user.devTagStyle : user.adminTagStyle;
    if (current == code) return;
    setState(() => _busy = true);
    try {
      await app.setTagStyle(code);
      if (!mounted) return;
      setState(() {
        _busy = false;
        _tagTersimpan = code;
      });
      _info('Gaya badge diterapkan.');
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      _info(friendlyError(e), error: true);
    }
  }

  Future<void> _ubahPrivasi(bool value) async {
    if (_activityBusy) return;
    setState(() {
      _activityBusy = true;
      _activityPublic = value;
      _activityError = null;
    });
    try {
      await context.read<AppState>().cloud.setActivityPublic(value);
    } catch (_) {
      if (mounted) {
        setState(() {
          _activityPublic = !value;
          _activityError = 'Gagal menyimpan. Coba lagi.';
        });
      }
    } finally {
      if (mounted) setState(() => _activityBusy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final user = app.user;
    final pad = KyoraDimensScope.of(context).paddingLayar;
    return Scaffold(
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
                      // Slot tetap supaya judul tidak bergeser saat sibuk.
                      SizedBox(
                        width: 44,
                        height: 44,
                        child: _busy
                            ? const Center(
                                child: SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                ),
                              )
                            : null,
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
                            _avatarCard(context, user),
                            const SizedBox(height: 16),
                            _bannerCard(context, user),
                            const SizedBox(height: 16),
                            _identitasCard(user),
                            const SizedBox(height: 16),
                            _kartu(
                              Icons.workspace_premium_rounded,
                              'Lencana & bingkai',
                              _lencanaCard(context, user),
      warna: K.gold,
      keterangan: 'Hiasan nama dan avatar',
    ),
                            const SizedBox(height: 16),
                            _kartu(
                              Icons.shield_rounded,
                              'Privasi aktivitas',
                              _privasiCard(context),
      warna: const Color(0xFFF472B6),
      keterangan: 'Siapa yang bisa melihat',
    ),
                          ],
                        ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Satu kartu identitas: nama, bio, username dengan label di atas
  /// kolom dan tombol simpan masing-masing (endpoint-nya memang
  /// terpisah). Tombol hanya aktif bila isi berubah dari tersimpan.
  Widget _identitasCard(UserProfile user) {
    final namaKotor = _nama.text.trim() != user.name;
    final bioKotor = _bio.text.trim() != user.bio;
    final handleKotor =
        _handle.text.trim().replaceFirst(RegExp(r'^@+'), '') != user.handle;
    return _kartu(
      Icons.badge_rounded,
      'Identitas',
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _labelField('Nama tampilan', '${_nama.text.length}/24'),
          TextField(
            controller: _nama,
            maxLength: 24,
            textInputAction: TextInputAction.next,
            textCapitalization: TextCapitalization.words,
            decoration: InputDecoration(
              hintText: 'Nama tampilan',
              prefixIcon: Icon(Icons.person_rounded, size: 19, color: K.accent),
              counterText: '',
            ),
          ),
          const SizedBox(height: 10),
          Align(
            alignment: Alignment.centerRight,
            child: _tombolSimpan(
              label: 'Simpan nama',
              kunci: 'nama',
              aktif: namaKotor,
              onTap: _simpanNama,
            ),
          ),
          const SizedBox(height: 18),
          _labelField('Bio', '${_bio.text.length}/160'),
          TextField(
            controller: _bio,
            maxLength: 160,
            minLines: 2,
            maxLines: 4,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(
              hintText: 'Bio singkat',
              prefixIcon: Icon(Icons.notes_rounded, size: 19, color: K.accent),
              counterText: '',
            ),
          ),
          const SizedBox(height: 10),
          Align(
            alignment: Alignment.centerRight,
            child: _tombolSimpan(
              label: 'Simpan bio',
              kunci: 'bio',
              aktif: bioKotor,
              onTap: _simpanBio,
            ),
          ),
          const SizedBox(height: 18),
          _labelField('Username', '${_handle.text.length}/20'),
          TextField(
            controller: _handle,
            maxLength: 20,
            autocorrect: false,
            enableSuggestions: false,
            textInputAction: TextInputAction.done,
            decoration: InputDecoration(
              hintText: 'username',
              prefixIcon: Icon(Icons.alternate_email_rounded, size: 19, color: K.accent),
              counterText: '',
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'Huruf dan angka 3–20 karakter. Ganti username dibatasi '
            '1× per 7 hari oleh server.',
            style: TextStyle(color: K.muted, fontSize: 11.5, height: 16 / 11.5),
          ),
          const SizedBox(height: 10),
          Align(
            alignment: Alignment.centerRight,
            child: _tombolSimpan(
              label: 'Simpan username',
              kunci: 'handle',
              aktif: handleKotor,
              onTap: _simpanHandle,
            ),
          ),
        ],
      ),
      warna: const Color(0xFF34D399),
      keterangan: 'Nama, bio, dan username',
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

  /// Tombol simpan: gradien saat ada perubahan, redup saat tidak ada
  /// yang disimpan, spinner + "Menyimpan…" saat aksinya berjalan.
  Widget _tombolSimpan({
    required String label,
    required String kunci,
    required bool aktif,
    required VoidCallback onTap,
    bool penuh = false,
  }) {
    final memuat = _aksiSibuk == kunci;
    final bisa = aktif && !_busy;
    return SizedBox(
      width: penuh ? double.infinity : null,
      height: 44,
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: bisa || memuat ? K.primaryBrush : null,
          color: bisa || memuat ? null : K.secondary,
          borderRadius: BorderRadius.circular(50),
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(50),
            onTap: bisa ? onTap : null,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Row(
                mainAxisSize: penuh ? MainAxisSize.max : MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (memuat) ...[
                    const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(width: 8),
                  ],
                  if (!memuat) ...[
                    Icon(
                      Icons.check_rounded,
                      size: 16,
                      color: bisa ? Colors.white : K.muted,
                    ),
                    const SizedBox(width: 6),
                  ],
                  Flexible(
                    child: Text(
                      memuat ? 'Menyimpan…' : label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: bisa || memuat ? Colors.white : K.muted,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w800,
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

  /// Ikon kaca: isian gradasi transparan sewarna ikon dengan glow lembut.
  Widget _ikonKaca(IconData icon, Color warna, {double ukuran = 40}) =>
      Container(
        width: ukuran,
        height: ukuran,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(ukuran * .36),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              warna.withValues(alpha: .32),
              warna.withValues(alpha: .08),
            ],
          ),
          boxShadow: [
            BoxShadow(
              color: warna.withValues(alpha: .22),
              blurRadius: 14,
              blurStyle: BlurStyle.outer,
            ),
          ],
        ),
        child: Icon(icon, color: warna, size: ukuran * .52),
      );

  Widget _kartu(
    IconData icon,
    String judul,
    Widget child, {
    Color? warna,
    String keterangan = '',
  }) => Container(
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: K.surface,
      borderRadius: BorderRadius.circular(K.radiusKartu),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            _ikonKaca(icon, warna ?? K.accent),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    judul,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: K.text,
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  if (keterangan.isNotEmpty)
                    Text(
                      keterangan,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: K.muted, fontSize: 11.5),
                    ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        child,
      ],
    ),
  );

  Widget _avatarCard(BuildContext context, UserProfile user) {
    final busy = _busy;
    final namaPratinjau = _nama.text.trim().isEmpty
        ? user.name
        : _nama.text.trim();
    final handlePratinjau = _handle.text.trim().replaceFirst(
      RegExp(r'^@+'),
      '',
    );
    return _kartu(
      Icons.account_circle_rounded,
      'Foto profil',
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Pratinjau seperti header profil asli: banner, avatar
          // berbingkai di tengah, nama + @username yang sedang diedit.
          Container(
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: const Color(0x0AFFFFFF),
              borderRadius: BorderRadius.circular(18),
            ),
            padding: const EdgeInsets.only(bottom: 14),
            child: Column(
              children: [
                SizedBox(
                  height: 132,
                  width: double.infinity,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      ProfileBackdrop(
                        url: _bgUrl,
                        blur: _blur,
                        type: _bgType,
                        scale: _scale,
                        shiftX: _shiftX,
                        shiftY: _shiftY,
                        radius: 0,
                      ),
                      Align(
                        alignment: Alignment.bottomCenter,
                        child: Container(
                          height: 64,
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [
                                Colors.transparent,
                                // Menyatu ke permukaan pratinjau di bawahnya.
                                Color.alphaBlend(
                                  const Color(0x0AFFFFFF),
                                  Color.alphaBlend(K.surface, K.latarTengah),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      Align(
                        alignment: Alignment.bottomCenter,
                        child: Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: FramedAvatar(
                            url: _avatarUrl,
                            size: 84,
                            frameId: user.avatarFrame,
                            userId: user.id,
                            badgeColor: user.isDeveloper || user.isAdmin
                                ? K.gold
                                : null,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: NamaWarna(
                    namaPratinjau,
                    id: idWarnaNama(user.avatarFrame),
                    cadangan: K.text,
                    ukuran: 17,
                    fontWeight: FontWeight.w800,
                    textAlign: TextAlign.center,
                  ),
                ),
                if (handlePratinjau.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 2, 16, 0),
                    child: Text(
                      '@$handlePratinjau',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: K.muted, fontSize: 12),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _tombolKecil(
                'Ganti foto',
                Icons.photo_camera_rounded,
                busy ? null : _gantiAvatar,
                utama: true,
              ),
              _tombolKecil(
                'Hapus foto',
                Icons.delete_rounded,
                busy ? null : _hapusFoto,
                bahaya: true,
              ),
            ],
          ),
          const SizedBox(height: 10),
          const Text(
            'Foto dipotong 1:1 lalu diunggah ke server. '
            'Penggantian dibatasi 1× per 24 jam.',
            style: TextStyle(color: K.muted, fontSize: 11.5, height: 16 / 11.5),
          ),
          if (_avatarIcons.isNotEmpty) ...[
            const SizedBox(height: 16),
            const Text(
              'Ikon pilihan',
              style: TextStyle(
                color: K.secondaryText,
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 10),
            SizedBox(
              height: 62,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: _avatarIcons.length,
                separatorBuilder: (_, _) => const SizedBox(width: 8),
                itemBuilder: (context, i) {
                  final ikon = _avatarIcons[i];
                  final aktif = _avatarUrl == ikon.url;
                  return GestureDetector(
                    onTap: busy ? null : () => _pakaiIkon(ikon.url),
                    child: Container(
                      width: 58,
                      height: 58,
                      padding: const EdgeInsets.all(3),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: aktif ? K.pilihanBrush : K.surface,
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
                  );
                },
              ),
            ),
          ],
        ],
      ),
      warna: K.accent,
      keterangan: 'Tampil di semua tempat',
    );
  }

  Widget _tombolKecil(
    String label,
    IconData icon,
    VoidCallback? onTap, {
    bool utama = false,
    bool bahaya = false,
  }) {
    final warna = utama
        ? K.accent
        : bahaya
        ? K.rose
        : K.text;
    return Opacity(
      opacity: onTap == null ? 0.45 : 1,
      child: Material(
        color: utama
            ? K.accent.withValues(alpha: .22)
            : bahaya
            ? K.rose.withValues(alpha: .12)
            : K.elevated,
        borderRadius: BorderRadius.circular(50),
        child: InkWell(
          borderRadius: BorderRadius.circular(50),
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: 40),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 24,
                  height: 24,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: warna.withValues(alpha: .18),
                  ),
                  child: Icon(icon, size: 14, color: warna),
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: warna,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _bannerCard(BuildContext context, UserProfile user) {
    final boleh = context.read<AppState>().premiumAccess;
    return _kartu(
      Icons.wallpaper_rounded,
      'Banner profil',
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (!boleh)
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: K.gold.withValues(alpha: .10),
                borderRadius: BorderRadius.circular(16),
              ),
              child: const Row(
                children: [
                  Icon(KyoraIcons.lock, color: K.gold, size: 18),
                  SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Banner gambar/GIF khusus Premium, admin, dan Developer. '
                      'Buka Premium untuk memasang banner di profilmu.',
                      style: TextStyle(color: K.muted, fontSize: 11.5),
                    ),
                  ),
                ],
              ),
            )
          else ...[
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _tombolKecil(
                  _bgUrl.isEmpty ? 'Unggah banner' : 'Ganti banner',
                  Icons.add_photo_alternate_rounded,
                  _busy ? null : _pilihBanner,
                  utama: true,
                ),
                if (_bgUrl.isNotEmpty)
                  _tombolKecil(
                    'Atur posisi',
                    Icons.crop_rounded,
                    _busy
                        ? null
                        : () async {
                            final res = await Navigator.of(context)
                                .push<BackgroundAdjustResult>(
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
                            if (res != null && mounted) {
                              setState(() {
                                _scale = res.scale;
                                _shiftX = res.shiftX;
                                _shiftY = res.shiftY;
                                _blur = res.blur;
                              });
                            }
                          },
                  ),
                if (_bgUrl.isNotEmpty)
                  _tombolKecil(
                    'Hapus banner',
                    Icons.delete_rounded,
                    _busy ? null : _hapusBanner,
                    bahaya: true,
                  ),
              ],
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              decoration: BoxDecoration(
                color: const Color(0x0AFFFFFF),
                borderRadius: BorderRadius.circular(16),
              ),
              child: SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                secondary: _ikonKaca(
                  Icons.blur_on_rounded,
                  const Color(0xFF38BDF8),
                  ukuran: 36,
                ),
                title: const Text(
                  'Buramkan banner',
                  style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
                ),
                value: _blur,
                onChanged: (v) => setState(() {
                  _blur = v;
                  _bgDirty = true;
                }),
              ),
            ),
            const SizedBox(height: 10),
            _slider(
              'Zoom',
              _scale,
              1,
              2.5,
              (v) => setState(() {
                _scale = v;
                _bgDirty = true;
              }),
              '${_scale.toStringAsFixed(2)}×',
            ),
            _slider(
              'Geser horizontal',
              _shiftX,
              -0.5,
              0.5,
              (v) => setState(() {
                _shiftX = v;
                _bgDirty = true;
              }),
              _shiftX.toStringAsFixed(2),
            ),
            _slider(
              'Geser vertikal',
              _shiftY,
              -0.5,
              0.5,
              (v) => setState(() {
                _shiftY = v;
                _bgDirty = true;
              }),
              _shiftY.toStringAsFixed(2),
            ),
            const SizedBox(height: 4),
            _tombolSimpan(
              label: _bgDirty ? 'Simpan tampilan' : 'Tampilan tersimpan',
              kunci: 'banner',
              aktif: _bgDirty,
              penuh: true,
              onTap: _simpanBanner,
            ),
            const SizedBox(height: 6),
            TextButton.icon(
              onPressed: _busy ? null : _pilihVideoBanner,
              icon: const Icon(Icons.movie_creation_rounded, size: 16),
              label: const Text('Pilih video MP4 (tanpa suara)'),
            ),
            const Text(
              'Gambar/GIF/MP4 di bawah 10 MB. Penggantian banner dibatasi 1× per 24 jam. '
              'Video diputar tanpa suara dan berulang.',
              style: TextStyle(color: K.muted, fontSize: 11),
            ),
          ],
        ],
      ),
      warna: const Color(0xFF38BDF8),
      keterangan: 'Latar halaman profilmu',
    );
  }

  Widget _slider(
    String label,
    double value,
    double min,
    double max,
    ValueChanged<double> onChanged,
    String teks,
  ) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: const TextStyle(color: K.muted, fontSize: 11.5),
            ),
          ),
          Text(
            teks,
            style: const TextStyle(
              color: K.text,
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
      Slider(
        value: value.clamp(min, max),
        min: min,
        max: max,
        activeColor: K.accent,
        inactiveColor: K.elevated,
        onChanged: _busy ? null : onChanged,
      ),
    ],
  );

  Widget _lencanaCard(BuildContext context, UserProfile user) {
    final admin = user.isDeveloper || user.isAdmin;
    final currentFrame = frameById(user.avatarFrame)?.id ?? '';
    final currentTag = user.isDeveloper ? user.devTagStyle : user.adminTagStyle;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            FramedAvatar(
              url: _avatarUrl,
              size: 58,
              frameId: user.avatarFrame,
              userId: user.id,
              badgeColor: user.isDeveloper || user.isAdmin ? K.gold : null,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Wrap(
                spacing: 6,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  NamaWarna(
                    user.name,
                    id: idWarnaNama(user.avatarFrame),
                    cadangan: K.text,
                    ukuran: 14,
                    fontWeight: FontWeight.w800,
                  ),
                  if (user.isDeveloper || user.isAdmin)
                    RoleTag(
                      label: user.tag.isNotEmpty
                          ? user.tag
                          : user.isDeveloper
                          ? 'Developer'
                          : 'Admin',
                      styleCode: _tagDipilih?.kode ?? currentTag,
                      fontSize: 9.5,
                    ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        const Text(
          'Gaya badge',
          style: TextStyle(
            color: K.secondaryText,
            fontSize: 12.5,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 8),
        if (!admin)
          const Text(
            'Gaya badge dan bingkai avatar khusus Developer/admin. '
            'Pengguna Premium memakai centang biru bawaan.',
            style: TextStyle(color: K.muted, fontSize: 11.5),
          )
        else ...[
          _editorTag(user),
          const SizedBox(height: 16),
          const Text(
            'Bingkai avatar',
            style: TextStyle(
              color: K.secondaryText,
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _frameTile('', 'Tanpa', const [], currentFrame),
              for (final f in avatarFrames)
                if (!f.premium || user.isDeveloper)
                  _frameTile(f.id, f.name, f.colors, currentFrame),
            ],
          ),
          const SizedBox(height: 6),
          const Text(
            'Bingkai langsung diterapkan ke server.',
            style: TextStyle(color: K.muted, fontSize: 11),
          ),
        ],
      ],
    );
  }

  /// Editor tag rakitan bebas (port kartu "Gaya Badge" ProfileSettingsScreen
  /// Kotlin, dilengkapi pemilih ikon/tema/bingkai dari katalog DevTag.kt):
  /// warna x bentuk x ikon x tema x bingkai centang x warna centang, dengan
  /// pratinjau langsung. Simpan lewat POST /profile/dev-tag-style yang sama.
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
    if (_tagUserId != user.id || _tagDipilih == null) {
      _tagUserId = user.id;
      final kodeAwal = adalahDev
          ? user.devTagStyle
          : (user.adminTagStyle.isEmpty
                ? 'azure.kapsul.perisai'
                : user.adminTagStyle);
      _tagDipilih = gayaTagUser(kodeAwal);
      _tagTersimpan = _tagDipilih!.kode;
    }
    final gaya = _tagDipilih!;
    final teksBadge = user.tag.trim().isEmpty
        ? (adalahDev ? 'DEVELOPER' : 'ADMIN')
        : user.tag.trim().toUpperCase();
    final warnaCek = warnaCentangDariGaya(gaya.kode);
    final berubah = gaya.kode != _tagTersimpan;

    void ubah(GayaTagUser g) => setState(() => _tagDipilih = g);

    Widget label(String teks) => Padding(
      padding: const EdgeInsets.only(top: 16, bottom: 8),
      child: Text(
        teks,
        style: const TextStyle(
          color: K.secondaryText,
          fontSize: 12.5,
          fontWeight: FontWeight.w700,
        ),
      ),
    );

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
        label('Warna pita'),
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
        label('Bentuk pita'),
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
                            painter: _BentukPreviewPainter(b, gaya.warna.warna),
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
        label('Ikon pita'),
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
        label('Tema pita'),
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
        label('Bingkai centang'),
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
        label('Centang di samping nama'),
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
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: SizedBox(
                height: 44,
                child: TextButton(
                  onPressed: berubah && !_busy
                      ? () => ubah(gayaTagUser(_tagTersimpan))
                      : null,
                  child: const Text('Batal'),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: SizedBox(
                height: 44,
                child: FilledButton(
                  onPressed: berubah && !_busy
                      ? () => _pilihTag(gaya.kode)
                      : null,
                  child: const Text('Simpan Badge'),
                ),
              ),
            ),
          ],
        ),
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
      onTap: _busy ? null : () => _pilihFrame(id),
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
            secondary: _ikonKaca(
              (_activityPublic ?? true)
                  ? Icons.public_rounded
                  : Icons.lock_rounded,
              const Color(0xFFF472B6),
              ukuran: 36,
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
            onChanged: _activityBusy ? null : _ubahPrivasi,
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
