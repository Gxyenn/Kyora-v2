import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../../core/config.dart';
import '../../data/cloud_api.dart' show ekstrakMediaId;
import '../../data/extra_models.dart';
import '../../data/media_upload.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../kyora_icons.dart';
import '../theme.dart';
import '../widgets/avatar_frame.dart';
import '../widgets/common.dart';
import '../widgets/gacha_ui.dart';
import '../widgets/ikon_edit.dart';
import '../widgets/profile_backdrop.dart';
import '../widgets/tag_user.dart';
import '../widgets/warna_nama.dart';
import 'background_adjust_screen.dart';
import 'image_crop_screen.dart';
import 'premium_screen.dart';

/// Batas karakter nama tampilan (sama dengan server, `MAKS_NAMA` Kotlin).
const int maksNamaProfil = 24;

/// Panjang maksimal bio (sama dengan server, `MAKS_BIO` Kotlin).
const int maksBioProfil = 160;

/// Sisa jeda ganti nama/username dari `*_change_available_at` (epoch ms):
/// `Bisa diganti lagi dalam X hari Y jam`, kosong bila sudah boleh diganti
/// (cerminan `teksSisaHari` + `handleCooldownLeft` Kotlin).
String teksSisaJedaProfil(int availableAt, {int? sekarang}) {
  final sisa =
      availableAt - (sekarang ?? DateTime.now().millisecondsSinceEpoch);
  if (availableAt <= 0 || sisa <= 0) return '';
  return 'Bisa diganti lagi dalam ${teksSisaHariProfil(sisa)}';
}

/// "X hari Y jam" / "Y jam" / "Y menit" (`teksSisaHari` Kotlin).
String teksSisaHariProfil(int ms) {
  final hari = ms ~/ 86400000;
  final jam = (ms % 86400000) ~/ 3600000;
  if (hari > 0) return '$hari hari $jam jam';
  if (jam > 0) return '$jam jam';
  final menit = ms ~/ 60000;
  return '${menit < 1 ? 1 : menit} menit';
}

/// "X jam Y menit" (atau "Y menit") untuk jeda ganti profil 24 jam,
/// dibulatkan ke atas (`teksSisaProfil` Kotlin).
String teksSisaProfil(int ms) {
  final totalMenit = ((ms + 59999) ~/ 60000).clamp(1, 1 << 62);
  final jam = totalMenit ~/ 60;
  final menit = totalMenit % 60;
  return jam > 0 ? '$jam jam $menit menit' : '$menit menit';
}

/// Media lokal hasil potong/pilih yang menunggu diunggah saat Simpan
/// (`MediaTertunda` Kotlin; kategori = header `X-Jenis`).
class _MediaTertunda {
  const _MediaTertunda(this.bytes, this.mime, this.kategori, {this.path});
  final Uint8List bytes;
  final String mime;
  final String kategori;

  /// Jalur berkas lokal (video) untuk pratinjau.
  final String? path;
}

/// Edit Profil — port `ProfileSettingsScreen.kt`.
///
/// Semua perubahan foto/banner ditahan dulu: memilih ikon atau foto hanya
/// mengubah pratinjau (media lokal belum diunggah); yang benar-benar
/// tersimpan saat tombol **Simpan** ditekan. Nama/username/bio disimpan
/// seketika lewat dialognya masing-masing, dan bingkai/badge/warna nama
/// berlaku seketika begitu dipilih — persis Kotlin.
///
/// Tab: Profil (baris nama/username/bio + ikon profil), Border (koleksi
/// gacha; Developer/admin juga bingkai peran), Warna (warna nama gacha),
/// dan Badge (khusus Developer/admin).
class ProfileSettingsScreen extends StatefulWidget {
  const ProfileSettingsScreen({super.key});
  @override
  State<ProfileSettingsScreen> createState() => _ProfileSettingsScreenState();
}

class _ProfileSettingsScreenState extends State<ProfileSettingsScreen> {
  final _picker = ImagePicker();
  bool _initialized = false;

  // Nilai yang benar-benar tersimpan (pembanding "sudah berubah").
  String _avatarTersimpan = '';
  String _namaTersimpan = '';
  String _bgTersimpan = '';
  bool _blurTersimpan = false;
  String _tipeTersimpan = 'image';
  double _skalaTersimpan = 1, _geserXTersimpan = 0, _geserYTersimpan = 0;
  String _bingkaiTersimpan = '';
  String _tagTersimpan = '';

  // Nilai yang sedang dipilih — belum tersimpan sampai Simpan ditekan
  // (bingkai & badge terkecuali: keduanya seketika).
  String _avatarDipilih = '';
  String _namaBaru = '';
  String _bgDipilih = '';
  bool _blurDipilih = false;
  String _tipeDipilih = 'image';
  double _skalaDipilih = 1, _geserXDipilih = 0, _geserYDipilih = 0;
  String _bingkaiDipilih = '';
  GayaTagUser? _tagDipilih;

  // Media lokal yang belum diunggah; unggahan baru saat Simpan.
  _MediaTertunda? _avatarTertunda;
  _MediaTertunda? _bgTertunda;

  bool _sibuk = false;
  double _progres = 0;
  String? _pesan;
  bool _galat = false;
  String _tab = 'Profil';
  bool _tabPeran = false;

  // Sisa jeda 24 jam foto/banner (lokal, per akun).
  int _sisaFoto = 0;
  int _sisaBanner = 0;
  Timer? _timerJeda;

  // Pekerjaan lencana terakhir: ketukan beruntun hanya menjalankan yang
  // paling baru dipilih (`pekerjaanLencana` Kotlin).
  int _generasiLencana = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialized) return;
    _initialized = true;
    final app = context.read<AppState>();
    final user = app.user;
    if (user != null) {
      _avatarTersimpan = _avatarDipilih = user.avatar;
      _namaTersimpan = _namaBaru = user.name;
      _bgTersimpan = _bgDipilih = user.background;
      _blurTersimpan = _blurDipilih = user.backgroundBlur;
      _tipeTersimpan = _tipeDipilih = user.backgroundType;
      _skalaTersimpan = _skalaDipilih = user.backgroundScale;
      _geserXTersimpan = _geserXDipilih = user.backgroundShiftX;
      _geserYTersimpan = _geserYDipilih = user.backgroundShiftY;
      _bingkaiTersimpan = _bingkaiDipilih = user.avatarFrame;
      _siapkanTag(user);
      _segarkanJeda();
    }
  }

  @override
  void dispose() {
    _timerJeda?.cancel();
    super.dispose();
  }

  void _siapkanTag(UserProfile user) {
    final dev = _adalahDev(user);
    final kode = dev
        ? user.devTagStyle
        : (user.adminTagStyle.isEmpty
              ? 'azure.kapsul.perisai'
              : user.adminTagStyle);
    _tagDipilih = gayaTagUser(kode);
    _tagTersimpan = _tagDipilih!.kode;
  }

  bool _pemilik(UserProfile user) =>
      AppConfig.isOwner(user.email) || user.isOwner;

  bool _adalahDev(UserProfile user) =>
      _pemilik(user) ||
      user.isDeveloper ||
      user.tag.trim().toLowerCase() == 'developer';

  bool _bolehAturTag(UserProfile user) => _adalahDev(user) || user.isAdmin;

  void _segarkanJeda() {
    final app = context.read<AppState>();
    _sisaFoto = app.sisaJedaGanti('foto');
    _sisaBanner = app.sisaJedaGanti('background');
    _timerJeda?.cancel();
    if (_sisaFoto > 0 || _sisaBanner > 0) {
      _timerJeda = Timer.periodic(const Duration(seconds: 15), (_) {
        if (!mounted) return;
        setState(_segarkanJeda);
      });
    }
  }

  bool get _fotoTerkunci => _sisaFoto > 0;
  bool get _bannerTerkunci => _sisaBanner > 0;

  void _info(String teks, {bool galat = false}) {
    if (!mounted) return;
    setState(() {
      _pesan = teks;
      _galat = galat;
    });
  }

  /// Popup pemberitahuan jeda 24 jam / aturan Premium (`infoJeda` Kotlin):
  /// judul, isi, dan tawaran Premium (Tutup + Buka Premium) atau
  /// Mengerti.
  Future<void> _popupInfo(
    String judul,
    String isi, {
    bool tawarPremium = false,
  }) async {
    final buka = await showKyoraDialog<bool>(
      context,
      judul: judul,
      isi: isi,
      labelBatal: tawarPremium ? 'Tutup' : null,
      labelKonfirmasi: tawarPremium ? 'Buka Premium' : 'Mengerti',
    );
    if (buka == true && tawarPremium && mounted) {
      await openPage(context, const PremiumScreen());
    }
  }

  bool get _adaPerubahan =>
      _avatarTertunda != null ||
      _avatarDipilih != _avatarTersimpan ||
      (_namaBaru.trim().isNotEmpty && _namaBaru.trim() != _namaTersimpan) ||
      _bgTertunda != null ||
      _bgDipilih != _bgTersimpan ||
      _blurDipilih != _blurTersimpan ||
      _tipeDipilih != _tipeTersimpan ||
      _skalaDipilih != _skalaTersimpan ||
      _geserXDipilih != _geserXTersimpan ||
      _geserYDipilih != _geserYTersimpan;

  bool get _bolehSimpan =>
      _adaPerubahan && !_sibuk && _namaBaru.trim().isNotEmpty;

  /* ---------------------------------------------------------- lencana ---- */

  /// Jalankan satu perubahan lencana seketika (`terapkanLencana` Kotlin).
  Future<void> _terapkanLencana(
    Future<void> Function() kerja, {
    required VoidCallback sukses,
    required VoidCallback gagal,
  }) async {
    final generasi = ++_generasiLencana;
    setState(() {
      _galat = false;
      _pesan = 'Menerapkan…';
    });
    try {
      await kerja();
      if (!mounted || generasi != _generasiLencana) return;
      setState(() {
        sukses();
        _pesan = 'Langsung diterapkan.';
      });
    } catch (e) {
      if (!mounted || generasi != _generasiLencana) return;
      setState(() {
        gagal();
        _galat = true;
        _pesan = friendlyError(e);
      });
    }
  }

  void _pakaiBingkai(String kode) {
    setState(() => _bingkaiDipilih = kode);
    if (kode == _bingkaiTersimpan) return;
    final app = context.read<AppState>();
    _terapkanLencana(
      () => app.setAvatarFrame(kode),
      sukses: () => _bingkaiTersimpan = kode,
      gagal: () => _bingkaiDipilih = _bingkaiTersimpan,
    );
  }

  void _pakaiTag(GayaTagUser gaya, UserProfile user) {
    setState(() => _tagDipilih = gaya);
    if (gaya.kode == _tagTersimpan) return;
    final app = context.read<AppState>();
    _terapkanLencana(
      () => app.setTagStyle(gaya.kode, sebagaiDev: _adalahDev(user)),
      sukses: () => _tagTersimpan = gaya.kode,
      gagal: () => _tagDipilih = gayaTagUser(_tagTersimpan),
    );
  }

  /* ------------------------------------------------------------- foto ---- */

  Future<void> _pilihFoto() async {
    if (_sibuk) return;
    final XFile? file;
    try {
      file = await _picker.pickImage(source: ImageSource.gallery);
    } catch (e) {
      _info(friendlyError(e), galat: true);
      return;
    }
    if (file == null || !mounted) return;
    final bytes = await file.readAsBytes();
    if (!mounted) return;
    final app = context.read<AppState>();
    if (adalahGif(mime: file.mimeType, nama: file.name, bytes: bytes)) {
      // GIF khusus Premium; dipakai apa adanya supaya tetap bergerak.
      if (!app.premiumAccess) {
        await _popupInfo(
          'Khusus Premium',
          'Foto profil GIF hanya untuk pengguna Premium. Buka Premium '
              'untuk memasang GIF sebagai foto profilmu.',
          tawarPremium: true,
        );
        return;
      }
      if (bytes.length >= maksBackgroundByte) {
        _info('Ukuran GIF harus di bawah 10 MB.', galat: true);
        return;
      }
      setState(() {
        _avatarTertunda = _MediaTertunda(bytes, 'image/gif', 'avatar');
        _galat = false;
        _pesan =
            'GIF dipilih. Tekan Simpan untuk mengunggah dan '
            'menerapkannya.';
      });
      return;
    }
    // Jangan langsung unggah — atur dulu di layar potong.
    final potongan = await Navigator.of(context).push<Uint8List>(
      MaterialPageRoute(
        builder: (_) => ImageCropScreen(
          bytes: bytes,
          judul: 'Atur Foto',
          labelGunakan: 'Gunakan Foto',
          lingkaran: true,
        ),
      ),
    );
    if (potongan == null || !mounted) return;
    setState(() {
      _avatarTertunda = _MediaTertunda(potongan, 'image/png', 'avatar');
      _galat = false;
      _pesan =
          'Foto dipilih. Tekan Simpan untuk mengunggah dan '
          'menerapkannya.';
    });
  }

  void _hapusFoto(UserProfile user, List<String> ikonPilihan) {
    // Kembali ke foto bawaan akun Google; kalau tidak ada, ikon pertama.
    final bawaan = user.googleAvatar.isNotEmpty
        ? user.googleAvatar
        : (ikonPilihan.isNotEmpty ? ikonPilihan.first : '');
    if (bawaan.isEmpty) {
      _info('Tidak ada foto bawaan untuk dikembalikan.', galat: true);
      return;
    }
    setState(() {
      _avatarTertunda = null;
      _avatarDipilih = bawaan;
      _galat = false;
      _pesan = 'Foto akan dikembalikan ke bawaan saat Simpan ditekan.';
    });
  }

  /* ----------------------------------------------------------- banner ---- */

  /// Jenis media background dari nama/MIME/isi (`jenisMediaBackground`
  /// Kotlin): gif, video, atau image.
  String _jenisMedia(XFile file, List<int> bytes) {
    final nama = file.name.toLowerCase();
    final mime = (file.mimeType ?? '').toLowerCase();
    if (mime == 'image/gif' || nama.endsWith('.gif')) return 'gif';
    if (mime.startsWith('video/') || nama.endsWith('.mp4')) return 'video';
    if (adalahGif(mime: file.mimeType, nama: file.name, bytes: bytes)) {
      return 'gif';
    }
    return 'image';
  }

  Future<void> _pilihBanner() async {
    if (_sibuk) return;
    final XFile? file;
    try {
      // Satu pemilih untuk gambar, GIF, dan MP4 (OpenDocument Kotlin).
      file = await _picker.pickMedia();
    } catch (e) {
      _info(friendlyError(e), galat: true);
      return;
    }
    if (file == null || !mounted) return;
    final bytes = await file.readAsBytes();
    if (!mounted) return;
    if (bytes.length >= maksBackgroundByte) {
      _info('Ukuran background harus di bawah 10 MB.', galat: true);
      return;
    }
    final jenis = _jenisMedia(file, bytes);
    if (jenis == 'image') {
      // Atur ukuran/posisi dulu; hasil potongan baru diunggah saat Simpan.
      final potongan = await Navigator.of(context).push<Uint8List>(
        MaterialPageRoute(
          builder: (_) => ImageCropScreen(
            bytes: bytes,
            judul: 'Atur Background',
            labelGunakan: 'Gunakan Background',
          ),
        ),
      );
      if (potongan == null || !mounted) return;
      setState(() {
        _bgTertunda = _MediaTertunda(potongan, 'image/png', 'background');
        _bgDipilih = '';
        _tipeDipilih = 'image';
        _skalaDipilih = 1;
        _geserXDipilih = 0;
        _geserYDipilih = 0;
        _galat = false;
        _pesan =
            'Background dipilih. Tekan Simpan untuk mengunggah dan '
            'menerapkannya.';
      });
      return;
    }
    // GIF/MP4: atur ukuran & posisi dulu (masih di perangkat).
    final tertunda = _MediaTertunda(
      bytes,
      jenis == 'video' ? 'video/mp4' : 'image/gif',
      'background',
      path: file.path,
    );
    _info(
      jenis == 'video'
          ? 'Video dipilih. Atur ukuran & posisinya dulu.'
          : 'GIF dipilih. Atur ukuran & posisinya dulu.',
    );
    await _aturBanner(tertunda: tertunda, jenis: jenis);
  }

  /// Layar atur ukuran & posisi GIF/MP4. [tertunda] terisi bila media baru
  /// dipilih; kosong bila mengatur ulang banner yang sedang aktif.
  Future<void> _aturBanner({
    _MediaTertunda? tertunda,
    required String jenis,
  }) async {
    final hasil = await Navigator.of(context).push<BackgroundAdjustResult>(
      MaterialPageRoute(
        builder: (_) => BackgroundAdjustScreen(
          url: tertunda == null ? _bgDipilih : '',
          bytes: tertunda != null && jenis == 'gif' ? tertunda.bytes : null,
          filePath: tertunda != null && jenis == 'video' ? tertunda.path : null,
          type: jenis,
          initialScale: _skalaDipilih,
          initialShiftX: _geserXDipilih,
          initialShiftY: _geserYDipilih,
        ),
      ),
    );
    if (hasil == null || !mounted) return;
    setState(() {
      if (tertunda != null) {
        _bgTertunda = tertunda;
        _bgDipilih = '';
      }
      _tipeDipilih = jenis;
      _skalaDipilih = hasil.scale;
      _geserXDipilih = hasil.shiftX;
      _geserYDipilih = hasil.shiftY;
      if (_tipeDipilih == 'video') _blurDipilih = false;
      _galat = false;
      _pesan = 'Background diatur. Tekan Simpan untuk menerapkannya.';
    });
  }

  /* ------------------------------------------------------------ simpan ---- */

  Future<void> _simpan({VoidCallback? setelah}) async {
    if (!_bolehSimpan) return;
    final app = context.read<AppState>();
    final fotoDiganti =
        _avatarTertunda != null ||
        (_avatarDipilih != _avatarTersimpan && _avatarDipilih.isNotEmpty);
    final bannerDiganti = _bgTertunda != null || _bgDipilih != _bgTersimpan;
    setState(() {
      _sibuk = true;
      _galat = false;
      _progres = 0;
      _pesan = 'Menyimpan…';
    });
    String? gagalPesan;
    final drafMedia = <String>[];

    // Unggah dulu media yang tadi hanya diatur di perangkat.
    var avatarKirim = _avatarDipilih;
    var backgroundKirim = _bgDipilih;
    if (_avatarTertunda != null) {
      _info('Mengunggah foto…');
      try {
        avatarKirim = await app.cloud.uploadMedia(
          _avatarTertunda!.bytes,
          _avatarTertunda!.mime,
          _avatarTertunda!.kategori,
          onProgress: (p) {
            if (mounted) setState(() => _progres = p);
          },
        );
        drafMedia.add(avatarKirim);
      } catch (e) {
        gagalPesan = friendlyError(e);
      }
    }
    if (gagalPesan == null && _bgTertunda != null) {
      _info('Mengunggah banner…');
      try {
        backgroundKirim = await app.cloud.uploadMedia(
          _bgTertunda!.bytes,
          _bgTertunda!.mime,
          _bgTertunda!.kategori,
          onProgress: (p) {
            if (mounted) setState(() => _progres = p);
          },
        );
        drafMedia.add(backgroundKirim);
      } catch (e) {
        gagalPesan = friendlyError(e);
      }
    }
    if (gagalPesan != null) {
      // Unggahan gagal: pilihan tetap ada di perangkat supaya bisa
      // dicoba lagi; draf yang sempat terunggah dihapus.
      if (drafMedia.isNotEmpty) app.cloud.hapusSemuaDiLatar(drafMedia);
      if (!mounted) return;
      setState(() => _sibuk = false);
      _info(gagalPesan, galat: true);
      return;
    }

    // Foto lebih dulu, baru nama — supaya pesan galat menunjuk bagian
    // yang salah. Urutan sisanya persis `simpan` Kotlin.
    Future<void> langkah(Future<void> Function() kerja, String bawaan) async {
      if (gagalPesan != null) return;
      try {
        await kerja();
      } catch (e) {
        gagalPesan = friendlyError(e);
        if (gagalPesan!.isEmpty) gagalPesan = bawaan;
      }
    }

    if (avatarKirim != _avatarTersimpan && avatarKirim.isNotEmpty) {
      await langkah(
        () => app.updateAvatar(avatarKirim),
        'Gagal menyimpan foto',
      );
    }
    if (_namaBaru.trim() != _namaTersimpan && _namaBaru.trim().isNotEmpty) {
      await langkah(() => app.rename(_namaBaru.trim()), 'Gagal menyimpan nama');
    }
    final user = app.user;
    if (user != null &&
        _bolehAturTag(user) &&
        _tagDipilih != null &&
        _tagDipilih!.kode != _tagTersimpan) {
      await langkah(
        () => app.setTagStyle(_tagDipilih!.kode, sebagaiDev: _adalahDev(user)),
        'Gagal menyimpan tag',
      );
    }
    if (user != null &&
        (_pemilik(user) || user.isAdmin) &&
        _bingkaiDipilih != _bingkaiTersimpan) {
      await langkah(
        () => app.setAvatarFrame(_bingkaiDipilih),
        'Gagal menyimpan bingkai',
      );
    }
    if (backgroundKirim != _bgTersimpan ||
        _blurDipilih != _blurTersimpan ||
        _tipeDipilih != _tipeTersimpan ||
        _skalaDipilih != _skalaTersimpan ||
        _geserXDipilih != _geserXTersimpan ||
        _geserYDipilih != _geserYTersimpan) {
      await langkah(
        () => app.updateBackground(
          url: backgroundKirim,
          blur: _blurDipilih,
          type: _tipeDipilih,
          scale: _skalaDipilih,
          shiftX: _geserXDipilih,
          shiftY: _geserYDipilih,
        ),
        'Gagal menyimpan background',
      );
    }

    if (!mounted) return;
    // Media yang sudah resmi tersimpan dilepas dari daftar draf; sisa
    // draf yang gagal/tak dipakai dihapus dari server.
    final terbaru = app.user;
    final idTersimpan = <String?>{
      ekstrakMediaId(terbaru?.avatar),
      ekstrakMediaId(terbaru?.background),
      if (gagalPesan == null) ekstrakMediaId(avatarKirim),
      if (gagalPesan == null) ekstrakMediaId(backgroundKirim),
    };
    final sisaDraf = drafMedia
        .where((u) => !idTersimpan.contains(ekstrakMediaId(u)))
        .toList();
    if (sisaDraf.isNotEmpty) app.cloud.hapusSemuaDiLatar(sisaDraf);

    setState(() {
      _avatarTertunda = null;
      _bgTertunda = null;
      if (terbaru != null) {
        _avatarTersimpan = _avatarDipilih = terbaru.avatar;
        _namaTersimpan = _namaBaru = terbaru.name;
        _bgTersimpan = _bgDipilih = terbaru.background;
        _blurTersimpan = _blurDipilih = terbaru.backgroundBlur;
        _tipeTersimpan = _tipeDipilih = terbaru.backgroundType;
        _skalaTersimpan = _skalaDipilih = terbaru.backgroundScale;
        _geserXTersimpan = _geserXDipilih = terbaru.backgroundShiftX;
        _geserYTersimpan = _geserYDipilih = terbaru.backgroundShiftY;
        _bingkaiTersimpan = _bingkaiDipilih = terbaru.avatarFrame;
        _siapkanTag(terbaru);
      }
      _sibuk = false;
      _progres = 0;
      _segarkanJeda();
    });

    if (gagalPesan == null) {
      _info('Perubahan disimpan.');
      // Foto/banner yang baru diganti langsung kena jeda 24 jam.
      final terkunciBaru = <String>[
        if (fotoDiganti && _sisaFoto > 0)
          'Foto profil bisa diganti lagi dalam ${teksSisaProfil(_sisaFoto)}.',
        if (bannerDiganti && _sisaBanner > 0)
          'Banner bisa diganti lagi dalam ${teksSisaProfil(_sisaBanner)}.',
      ];
      if (terkunciBaru.isNotEmpty) {
        await _popupInfo(
          'Perubahan disimpan',
          '${terkunciBaru.join('\n')}\n\nFoto profil dan banner hanya bisa '
              'diganti 1× per 24 jam.',
        );
      }
      setelah?.call();
    } else {
      _info(gagalPesan!, galat: true);
      final g = gagalPesan!;
      if (g.contains('24 jam')) {
        await _popupInfo('Belum bisa diganti', g);
      } else if (g.contains('khusus Premium')) {
        await _popupInfo('Khusus Premium', g, tawarPremium: true);
      }
    }
  }

  Future<void> _cobaKeluar() async {
    if (_adaPerubahan && !_sibuk) {
      final simpan = await showKyoraDialog<bool>(
        context,
        judul: 'Simpan perubahan?',
        isi:
            'Pilih Simpan untuk menyimpan perubahanmu, atau Batal untuk '
            'membuangnya.',
        labelKonfirmasi: 'Simpan',
      );
      if (!mounted) return;
      if (simpan == true) {
        await _simpan(setelah: () => Navigator.of(context).pop());
      } else if (simpan == false) {
        Navigator.of(context).pop();
      }
      // Ketuk di luar popup = tetap mengedit.
    } else {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final user = app.user;
    final bolehBadge = user != null && _bolehAturTag(user);
    final tab = <String>['Profil', 'Border', 'Warna', if (bolehBadge) 'Badge'];
    if (!tab.contains(_tab)) _tab = 'Profil';
    return PopScope(
      canPop: !_adaPerubahan || _sibuk,
      onPopInvokedWithResult: (keluar, _) {
        if (!keluar) _cobaKeluar();
      },
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 680),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Column(
                  children: [
                    _barAtas(),
                    Expanded(
                      child: user == null
                          ? const StatusPanel(
                              title: 'Masuk untuk mengedit profil',
                              icon: KyoraIcons.person,
                            )
                          : ListView(
                              padding: const EdgeInsets.only(bottom: 120),
                              children: [
                                _kartuPratinjau(app, user),
                                const SizedBox(height: 12),
                                _tabEdit(tab, _tab, (t) => _tab = t),
                                const SizedBox(height: 12),
                                if (_tab == 'Profil') ...[
                                  _kartuIdentitas(user),
                                  if ((app.remoteConfig?.avatarIcons ??
                                          const <String>[])
                                      .isNotEmpty) ...[
                                    const SizedBox(height: 12),
                                    _kartuIkonProfil(
                                      app.remoteConfig!.avatarIcons,
                                    ),
                                  ],
                                ],
                                if (_tab == 'Badge' && bolehBadge)
                                  _kartuBadge(user),
                                if (_tab == 'Border') _kartuBorder(user),
                                if (_tab == 'Warna') _kartuWarna(user),
                                const SizedBox(height: 12),
                                if (_adaPerubahan)
                                  Padding(
                                    padding: EdgeInsets.only(bottom: 8),
                                    child: Text(
                                      'Ada perubahan yang belum disimpan.',
                                      style: TextStyle(
                                        color: K.accent,
                                        fontSize: 10.5,
                                      ),
                                    ),
                                  ),
                                if (_pesan != null) ...[
                                  const SizedBox(height: 10),
                                  Text(
                                    _pesan!,
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      color: _galat ? K.rose : K.muted,
                                      fontSize: 11,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Bar atas `KyoraTopBar` + tombol Simpan pil gradien yang hanya tampil
  /// bila ada perubahan.
  Widget _barAtas() => Padding(
    padding: const EdgeInsets.fromLTRB(10, 10, 12, 12),
    child: Row(
      children: [
        Semantics(
          button: true,
          label: 'Kembali',
          child: KyoraClickable(
            onTap: _cobaKeluar,
            borderRadius: BorderRadius.circular(14),
            child: Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: K.kartuTipis,
                borderRadius: BorderRadius.circular(14),
              ),
              child: const Icon(KyoraIcons.arrowBack, size: 18, color: K.text),
            ),
          ),
        ),
        const SizedBox(width: 11),
        const Expanded(
          child: Text(
            'Edit Profil',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: K.text,
              fontSize: 19,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.3,
            ),
          ),
        ),
        if (_adaPerubahan)
          KyoraClickable(
            tight: true,
            enabled: _bolehSimpan,
            onTap: _bolehSimpan ? () => _simpan() : null,
            borderRadius: BorderRadius.circular(50),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 11),
              decoration: BoxDecoration(
                gradient: _bolehSimpan ? K.primaryBrush : null,
                color: _bolehSimpan ? null : K.border.withValues(alpha: 0.5),
                borderRadius: BorderRadius.circular(50),
              ),
              child: Text(
                _sibuk ? 'Menyimpan…' : 'Simpan',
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
  );

  /// Tab geser seperti tab Pesan: pil meluncur, ikon terisi saat aktif.
  Widget _tabEdit(
    List<String> label,
    String aktif,
    ValueChanged<String> pilih,
  ) {
    const ikon = {
      'Profil': EditIkon.profil,
      'Border': EditIkon.border,
      'Warna': EditIkon.warna,
      'Badge': EditIkon.badge,
    };
    final durasi = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 300);
    final posisi = label.indexOf(aktif);
    // Sub-tab (mis. Koleksi/Admin) tidak berikon, jadi lebih pendek.
    final berikon = label.every(ikon.containsKey);
    return Container(
      height: berikon ? 64 : 44,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: K.kartuTipis,
        borderRadius: BorderRadius.circular(24),
      ),
      child: Stack(
        children: [
          AnimatedAlign(
            duration: durasi,
            curve: Curves.easeOutBack,
            alignment: Alignment(-1 + 2 * posisi / (label.length - 1), 0),
            child: FractionallySizedBox(
              widthFactor: 1 / label.length,
              heightFactor: 1,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: K.surfaceTint,
                  borderRadius: BorderRadius.circular(20),
                ),
              ),
            ),
          ),
          Row(
            children: [
              for (final nama in label)
                Expanded(
                  child: Semantics(
                    button: true,
                    selected: nama == aktif,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => setState(() => pilih(nama)),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (berikon) ...[
                              KyoraEditIcon(
                                ikon[nama]!,
                                size: 24,
                                aktif: nama == aktif,
                              ),
                              const SizedBox(height: 2),
                            ],
                            Text(
                              nama,
                              maxLines: 1,
                              style: TextStyle(
                                color: nama == aktif ? K.text : K.muted,
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  /// Kartu bagian Edit Profil (`KartuEditProfil` Kotlin).
  Widget _kartu(EditIkon ikon, String judul, Widget isi) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: K.kartuTipis,
      borderRadius: BorderRadius.circular(24),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            _lencana(ikon),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                judul,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: K.text,
                  fontSize: 14.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        isi,
      ],
    ),
  );

  /// Kartu pratinjau: banner 156, foto menindih tepi bawah, nama,
  /// @handle, sisa jeda, chip ID publik, progres unggahan.
  Widget _kartuPratinjau(AppState app, UserProfile user) {
    final bolehBackground = app.premiumAccess;
    final adaBanner = _bgTertunda != null || _bgDipilih.isNotEmpty;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        color: K.kartuTipis,
        borderRadius: BorderRadius.circular(26),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          // Zona sampul 156 + tonjolan foto 46 (offset Kotlin); tonjolan
          // harus di dalam kotak supaya tombol edit foto bisa diketuk.
          SizedBox(
            height: 202,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  height: 156,
                  child: ProfileBackdrop(
                    url: _bgDipilih,
                    bytes: _bgTertunda != null && _tipeDipilih != 'video'
                        ? _bgTertunda!.bytes
                        : null,
                    filePath: _bgTertunda != null && _tipeDipilih == 'video'
                        ? _bgTertunda!.path
                        : null,
                    blur: _blurDipilih,
                    type: _tipeDipilih,
                    scale: _skalaDipilih,
                    shiftX: _geserXDipilih,
                    shiftY: _geserYDipilih,
                    radius: 0,
                  ),
                ),
                if (!adaBanner)
                  Positioned(
                    top: 0,
                    left: 0,
                    right: 0,
                    height: 156,
                    child: Center(
                      child: Text(
                        bolehBackground
                            ? 'Belum ada banner'
                            : 'Background profil khusus Premium',
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.72),
                          fontSize: 10.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                Positioned(
                  top: 10,
                  right: 10,
                  child: Semantics(
                    button: true,
                    label: bolehBackground ? 'Banner' : 'Banner khusus Premium',
                    child: GestureDetector(
                      onTap: _sibuk
                          ? null
                          : () {
                              if (!bolehBackground) {
                                _popupInfo(
                                  'Khusus Premium',
                                  'Background profil hanya untuk pengguna '
                                      'Premium. Buka Premium untuk memasang '
                                      'banner gambar, GIF, atau video di '
                                      'profilmu.',
                                  tawarPremium: true,
                                );
                              } else if (_bannerTerkunci) {
                                _popupInfo(
                                  'Banner belum bisa diganti',
                                  'Banner profil baru saja diganti. Kamu '
                                      'bisa menggantinya lagi dalam '
                                      '${teksSisaProfil(_sisaBanner)}.\n\n'
                                      'Banner hanya bisa diganti 1× per '
                                      '24 jam.',
                                );
                              } else {
                                _sheetBanner(user);
                              }
                            },
                      child: Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.42),
                          shape: BoxShape.circle,
                        ),
                        child: Center(
                          child: KyoraEditIcon(
                            !bolehBackground
                                ? EditIkon.kunci
                                : !adaBanner
                                ? EditIkon.foto
                                : EditIkon.pensil,
                            size: 19,
                            warna: bolehBackground ? Colors.white : K.gold,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                // Foto profil menindih tepi bawah banner.
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: Center(
                    child: SizedBox(
                      width: 124,
                      height: 124,
                      child: Stack(
                        clipBehavior: Clip.none,
                        children: [
                          Center(
                            child: Container(
                              width: 92,
                              height: 92,
                              decoration: const BoxDecoration(
                                color: K.latarAtas,
                                shape: BoxShape.circle,
                              ),
                            ),
                          ),
                          Center(
                            child: FramedAvatar(
                              url: _avatarDipilih,
                              bytes: _avatarTertunda?.bytes,
                              // Foto ±86dp di kotak bingkai 124dp
                              // (FramedAvatar: foto = size − 18%).
                              size: 106,
                              frameId: _bingkaiDipilih,
                              userId: user.id,
                            ),
                          ),
                          Positioned(
                            right: 14,
                            bottom: 14,
                            child: Semantics(
                              button: true,
                              label: 'Ganti foto',
                              child: GestureDetector(
                                onTap: _sibuk
                                    ? null
                                    : () {
                                        if (_fotoTerkunci) {
                                          _popupInfo(
                                            'Foto belum bisa diganti',
                                            'Foto profil baru saja diganti. '
                                                'Kamu bisa menggantinya lagi '
                                                'dalam '
                                                '${teksSisaProfil(_sisaFoto)}.'
                                                '\n\nFoto profil hanya bisa '
                                                'diganti 1× per 24 jam.',
                                          );
                                        } else {
                                          _sheetFoto(
                                            user,
                                            app.remoteConfig?.avatarIcons ??
                                                const [],
                                          );
                                        }
                                      },
                                child: Container(
                                  width: 32,
                                  height: 32,
                                  decoration: BoxDecoration(
                                    gradient: K.primaryBrush,
                                    shape: BoxShape.circle,
                                  ),
                                  child: const Center(
                                    child: KyoraEditIcon(
                                      EditIkon.pensil,
                                      size: 18,
                                    ),
                                  ),
                                ),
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
          const SizedBox(height: 4),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Text(
              _namaBaru.isEmpty ? user.name : _namaBaru,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: K.text,
                fontSize: 19,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          if (user.handle.isNotEmpty)
            Text(
              '@${user.handle}',
              maxLines: 1,
              style: const TextStyle(color: K.muted, fontSize: 12),
            ),
          if (_fotoTerkunci || (_bannerTerkunci && bolehBackground)) ...[
            const SizedBox(height: 8),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18),
              child: Column(
                children: [
                  if (_fotoTerkunci)
                    Text(
                      'Foto bisa diganti lagi dalam '
                      '${teksSisaProfil(_sisaFoto)}',
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: K.muted, fontSize: 10),
                    ),
                  if (_bannerTerkunci && bolehBackground)
                    Text(
                      'Banner bisa diganti lagi dalam '
                      '${teksSisaProfil(_sisaBanner)}',
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: K.muted, fontSize: 10),
                    ),
                ],
              ),
            ),
          ],
          if (user.publicId.isNotEmpty) ...[
            const SizedBox(height: 8),
            GestureDetector(
              onTap: () =>
                  Clipboard.setData(ClipboardData(text: user.publicId)),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(50),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'ID ${user.publicId}',
                      style: TextStyle(
                        color: K.accent,
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.4,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Semantics(
                      label: 'Salin ID',
                      child: KyoraEditIcon(
                        EditIkon.salin,
                        size: 14,
                        warna: K.accent,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
          if (_sibuk && _progres > 0.01 && _progres < 0.99) ...[
            const SizedBox(height: 10),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: LinearProgressIndicator(
                value: _progres.clamp(0, 1),
                color: K.accent,
                minHeight: 4,
              ),
            ),
          ],
        ],
      ),
    );
  }

  /* --------------------------------------------------------- tab Profil ---- */

  Widget _kartuIdentitas(UserProfile user) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(8),
    decoration: BoxDecoration(
      color: K.kartuTipis,
      borderRadius: BorderRadius.circular(24),
    ),
    child: Column(
      children: [
        _barisEdit(
          EditIkon.nama,
          'Nama Tampilan',
          _namaBaru.isEmpty ? user.name : _namaBaru,
          () => _dialogNama(user),
        ),
        const SizedBox(height: 4),
        _barisEdit(
          EditIkon.username,
          'Username',
          user.handle.isNotEmpty ? '@${user.handle}' : 'Belum diatur',
          () {
            if (!_sibuk) _dialogUsername(user);
          },
        ),
        const SizedBox(height: 4),
        _barisEdit(
          EditIkon.bio,
          'Bio',
          user.bio.isNotEmpty ? user.bio : 'Tambah bio',
          () => _dialogBio(user),
        ),
      ],
    ),
  );

  /// Lencana miring lembut di belakang ikon, sama dengan halaman Pengaturan.
  Widget _lencana(EditIkon ikon, {bool bahaya = false}) {
    final warna = bahaya ? K.rose : K.accent;
    return SizedBox.square(
      dimension: 42,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Transform.rotate(
            angle: -0.2,
            child: Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    warna.withValues(alpha: .38),
                    warna.withValues(alpha: .08),
                  ],
                ),
              ),
            ),
          ),
          KyoraEditIcon(ikon, size: 23),
        ],
      ),
    );
  }

  /// Satu baris menu bersih (`BarisEditProfil` Kotlin).
  Widget _barisEdit(
    EditIkon ikon,
    String judul,
    String nilai,
    VoidCallback onTap,
  ) => KyoraClickable(
    onTap: onTap,
    borderRadius: BorderRadius.circular(18),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      child: Row(
        children: [
          _lencana(ikon),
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
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 1),
                Text(
                  nilai,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: K.muted, fontSize: 11.5),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Icon(
            KyoraIcons.chevronRight,
            size: 16,
            color: K.muted.withValues(alpha: 0.7),
          ),
        ],
      ),
    ),
  );

  Widget _kartuIkonProfil(List<String> ikonPilihan) => _kartu(
    EditIkon.ikonProfil,
    'Ikon Profil',
    SizedBox(
      height: 58,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: ikonPilihan.length,
        separatorBuilder: (_, _) => const SizedBox(width: 10),
        itemBuilder: (context, i) {
          final url = ikonPilihan[i];
          final terpilih = _avatarTertunda == null && _avatarDipilih == url;
          return SizedBox(
            width: 58,
            height: 58,
            child: Stack(
              children: [
                GestureDetector(
                  onTap: _sibuk
                      ? null
                      : () => setState(() {
                          _avatarTertunda = null;
                          _avatarDipilih = url;
                          _galat = false;
                          _pesan =
                              'Ikon dipilih. Tekan Simpan untuk '
                              'menerapkannya.';
                        }),
                  child: ClipOval(
                    child: ColoredBox(
                      color: K.border.withValues(alpha: 0.4),
                      child: Poster(
                        url,
                        width: 58,
                        height: 58,
                        label: 'Ikon profil',
                      ),
                    ),
                  ),
                ),
                if (terpilih)
                  Positioned(
                    right: 0,
                    bottom: 0,
                    child: Container(
                      width: 20,
                      height: 20,
                      decoration: BoxDecoration(
                        gradient: K.primaryBrush,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        KyoraIcons.checkCircle,
                        size: 12,
                        color: Colors.white,
                        semanticLabel: 'Dipilih',
                      ),
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    ),
  );

  /* ---------------------------------------------------------- tab Badge ---- */

  /// Editor badge Developer/admin: warna pita, bentuk pita, centang di
  /// samping nama. Ikon/tema/bingkai centang tidak diatur di sini
  /// (parser Kotlin memaksa ikon `none`; tema/bingkai tersimpan tetap
  /// terbawa, memilih warna mereset tema).
  Widget _kartuBadge(UserProfile user) {
    final gaya = _tagDipilih!;
    final adalahDev = _adalahDev(user);
    final teksBadge = user.tag.trim().isEmpty
        ? (adalahDev ? 'DEVELOPER' : 'ADMIN')
        : user.tag.trim().toUpperCase();
    final warnaCek = warnaCentangDariGaya(gaya.kode);
    final berubah = gaya.kode != _tagTersimpan;
    void ubah(GayaTagUser g) => setState(() => _tagDipilih = g);
    return _kartu(
      EditIkon.badge,
      'Gaya Badge',
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(vertical: 18, horizontal: 6),
            decoration: BoxDecoration(
              color: K.secondary,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Flexible(
                  child: TagUserBanner(
                    gaya: gaya,
                    teks: teksBadge,
                    fontSize: 11,
                  ),
                ),
                if (warnaCek != null) ...[
                  const SizedBox(width: 8),
                  Icon(KyoraIcons.verified, size: 20, color: warnaCek),
                ],
              ],
            ),
          ),
          const SizedBox(height: 14),
          const Text(
            'Warna pita',
            style: TextStyle(
              color: K.text,
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          for (var i = 0; i < warnaTagUser.length; i += 7)
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                for (final w in warnaTagUser.skip(i).take(7))
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    // Memilih warna mereset tema (editor Kotlin).
                    onTap: () => ubah(gaya.copyWith(warna: w, hapusTema: true)),
                    child: Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: gaya.warna.id == w.id
                            ? w.warna.withValues(alpha: 0.22)
                            : Colors.transparent,
                      ),
                      alignment: Alignment.center,
                      child: Container(
                        width: 16,
                        height: 16,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: w.warna.withValues(alpha: 0.85),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          const SizedBox(height: 12),
          const Text(
            'Bentuk pita',
            style: TextStyle(
              color: K.text,
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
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
          const SizedBox(height: 4),
          const Text(
            'Centang di samping nama',
            style: TextStyle(
              color: K.text,
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              for (final (id, _, warna) in [
                ...warnaCentangTagUser,
                ('off', 'Off', K.muted),
              ])
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => ubah(gaya.copyWith(centang: id)),
                  child: Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: gaya.centang == id
                          ? warna.withValues(alpha: 0.22)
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
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: TextButton(
                  onPressed: berubah
                      ? () => setState(
                          () => _tagDipilih = gayaTagUser(_tagTersimpan),
                        )
                      : null,
                  child: const Text('Batal'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: FilledButton(
                  onPressed: berubah ? () => _pakaiTag(gaya, user) : null,
                  child: const Text('Simpan Badge'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  /* --------------------------------------------------------- tab Border ---- */

  Widget _kartuBorder(UserProfile user) {
    final bolehTag = _bolehAturTag(user);
    final peran = _adalahDev(user) ? 'Developer' : 'Admin';
    return _kartu(
      EditIkon.border,
      'Border & Bingkai',
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (bolehTag) ...[
            _tabEdit(
              ['Koleksi', peran],
              _tabPeran ? peran : 'Koleksi',
              (t) => _tabPeran = t == peran,
            ),
            const SizedBox(height: 10),
          ],
          if (!bolehTag || !_tabPeran)
            _KoleksiBorderProfil(
              kodeAktif: _bingkaiDipilih,
              avatar: _avatarTersimpan,
              onDipasang: (kode) => setState(() {
                _bingkaiTersimpan = kode;
                _bingkaiDipilih = kode;
              }),
            )
          else
            _bingkaiPeran(user),
        ],
      ),
    );
  }

  /// Bingkai peran Developer/admin + sakelar sayap (`TAB_BORDER` cabang
  /// peran Kotlin). Berlaku seketika begitu dipilih.
  Widget _bingkaiPeran(UserProfile user) {
    final adalahDev = _adalahDev(user);
    final aktif = frameById(_bingkaiDipilih);
    final aktifPeran = aktif != null && avatarFrames.contains(aktif)
        ? aktif
        : null;
    final tanpaSayap = _bingkaiDipilih
        .toLowerCase()
        .split(',')
        .map((t) => t.trim())
        .contains('nowing');
    final pilihan = <AvatarFrameStyle?>[null, ...avatarFrames];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (aktifPeran != null && aktifPeran.wing.isNotEmpty)
          GestureDetector(
            onTap: () => _pakaiBingkai(
              tanpaSayap ? aktifPeran.id : '${aktifPeran.id},nowing',
            ),
            child: Container(
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: BoxDecoration(
                color: K.secondary,
                borderRadius: BorderRadius.circular(50),
              ),
              child: Text(
                tanpaSayap
                    ? 'Sayap: disembunyikan (ketuk untuk tampilkan)'
                    : 'Sayap: tampil (ketuk untuk sembunyikan)',
                style: const TextStyle(
                  color: K.text,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        for (var i = 0; i < pilihan.length; i += 4)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (var j = i; j < i + 4; j++) ...[
                  if (j > i) const SizedBox(width: 8),
                  Expanded(
                    child: j < pilihan.length
                        ? _ubinBingkaiPeran(
                            pilihan[j],
                            terpilih: pilihan[j] == aktifPeran,
                            terkunci: pilihan[j]?.premium == true && !adalahDev,
                            tanpaSayap: tanpaSayap,
                          )
                        : const SizedBox(),
                  ),
                ],
              ],
            ),
          ),
      ],
    );
  }

  Widget _ubinBingkaiPeran(
    AvatarFrameStyle? b, {
    required bool terpilih,
    required bool terkunci,
    required bool tanpaSayap,
  }) => Opacity(
    opacity: terkunci ? 0.5 : 1,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        if (terkunci) {
          _info('Bingkai ini khusus Developer.', galat: true);
        } else {
          _pakaiBingkai(
            b != null && tanpaSayap ? '${b.id},nowing' : b?.id ?? '',
          );
        }
      },
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 7),
        decoration: BoxDecoration(
          color: terpilih ? K.accent.withValues(alpha: 0.22) : K.secondary,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(
          children: [
            SizedBox(
              height: 60,
              child: Center(
                child: FramedAvatar(
                  url: '',
                  // Foto ±40dp di kotak 60 (ubin peran Kotlin).
                  size: 49,
                  frameId: b == null
                      ? ''
                      : tanpaSayap
                      ? '${b.id},nowing'
                      : b.id,
                ),
              ),
            ),
            const SizedBox(height: 5),
            Text(
              b?.name ?? 'Tanpa',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: terpilih ? K.text : K.muted,
                fontSize: 10.5,
                fontWeight: terpilih ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    ),
  );

  /* ---------------------------------------------------------- tab Warna ---- */

  Widget _kartuWarna(UserProfile user) => _kartu(
    EditIkon.warna,
    'Warna Nama',
    _KoleksiWarnaProfil(
      nama: user.name,
      onDipasang: (kode) => setState(() {
        _bingkaiTersimpan = kode;
        _bingkaiDipilih = kode;
      }),
    ),
  );

  /* -------------------------------------------------------------- sheet ---- */

  /// Satu baris aksi di popup banner/foto (`AksiSheet` Kotlin).
  Widget _aksiSheet(
    EditIkon ikon,
    String judul,
    String ket, {
    bool bahaya = false,
    required VoidCallback onTap,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: KyoraClickable(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        decoration: BoxDecoration(
          color: bahaya ? K.rose.withValues(alpha: 0.09) : K.secondary,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Row(
          children: [
            _lencana(ikon, bahaya: bahaya),
            const SizedBox(width: 11),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    judul,
                    style: TextStyle(
                      color: bahaya ? K.rose : K.text,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Text(
                    ket,
                    maxLines: 2,
                    style: const TextStyle(color: K.muted, fontSize: 10),
                  ),
                ],
              ),
            ),
            Icon(
              KyoraIcons.chevronRight,
              size: 16,
              color: K.muted.withValues(alpha: 0.7),
            ),
          ],
        ),
      ),
    ),
  );

  void _sheetBanner(UserProfile user) {
    showKyoraSheet<void>(
      context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, segarkan) {
          final adaBanner = _bgTertunda != null || _bgDipilih.isNotEmpty;
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const KyoraSheetHeader(
                judul: 'Banner profil',
                subjudul: 'Gambar, GIF, atau MP4 di bawah 10 MB',
                gambar: KyoraEditIcon(EditIkon.foto, size: 21),
              ),
              _aksiSheet(
                EditIkon.foto,
                adaBanner ? 'Ganti banner' : 'Unggah banner',
                'Pilih dari galeri',
                onTap: () {
                  Navigator.pop(ctx);
                  _pilihBanner();
                },
              ),
              if (adaBanner) ...[
                if (_tipeDipilih != 'image')
                  _aksiSheet(
                    EditIkon.atur,
                    'Atur ukuran & posisi',
                    _tipeDipilih == 'video'
                        ? 'Video tanpa suara, berulang'
                        : 'GIF beranimasi',
                    onTap: () {
                      Navigator.pop(ctx);
                      _aturBanner(tertunda: _bgTertunda, jenis: _tipeDipilih);
                    },
                  ),
                _aksiSheet(
                  EditIkon.blur,
                  'Efek blur',
                  _tipeDipilih == 'video'
                      ? 'Tidak tersedia untuk video'
                      : _blurDipilih
                      ? 'Aktif — ketuk untuk mematikan'
                      : 'Mati — ketuk untuk mengaktifkan',
                  onTap: () {
                    if (_tipeDipilih != 'video') {
                      setState(() => _blurDipilih = !_blurDipilih);
                      segarkan(() {});
                    }
                  },
                ),
                _aksiSheet(
                  EditIkon.hapus,
                  'Hapus banner',
                  'Kembali ke latar tema',
                  bahaya: true,
                  onTap: () {
                    Navigator.pop(ctx);
                    setState(() {
                      _bgTertunda = null;
                      _bgDipilih = '';
                      _blurDipilih = false;
                      _tipeDipilih = 'image';
                      _skalaDipilih = 1;
                      _geserXDipilih = 0;
                      _geserYDipilih = 0;
                    });
                  },
                ),
              ],
            ],
          );
        },
      ),
    );
  }

  void _sheetFoto(UserProfile user, List<String> ikonPilihan) {
    showKyoraSheet<void>(
      context,
      builder: (ctx) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const KyoraSheetHeader(
            judul: 'Foto profil',
            subjudul: 'Unggah foto atau pilih ikon',
            gambar: KyoraEditIcon(EditIkon.ikonProfil, size: 21),
          ),
          _aksiSheet(
            EditIkon.foto,
            'Unggah foto',
            'Pilih dari galeri lalu atur posisinya',
            onTap: () {
              Navigator.pop(ctx);
              _pilihFoto();
            },
          ),
          _aksiSheet(
            EditIkon.ikonProfil,
            'Pilih ikon profil',
            'Gunakan ikon bawaan aplikasi',
            onTap: () {
              Navigator.pop(ctx);
              _info(
                'Pilih ikon di bagian "Pilihan ikon" di bawah, lalu tekan '
                'Simpan.',
              );
            },
          ),
          _aksiSheet(
            EditIkon.hapus,
            'Hapus foto',
            'Kembali ke foto bawaan akun',
            bahaya: true,
            onTap: () {
              Navigator.pop(ctx);
              _hapusFoto(user, ikonPilihan);
            },
          ),
        ],
      ),
    );
  }

  /* ------------------------------------------------------------- dialog ---- */

  Future<void> _dialogNama(UserProfile user) async {
    final app = context.read<AppState>();
    final sisa = _pemilik(user)
        ? 0
        : intOf(user.data['name_change_available_at']) -
              DateTime.now().millisecondsSinceEpoch;
    final terkunci = !_pemilik(user) && sisa > 0;
    final tersimpan = await showDialogHalus<bool>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.6),
      builder: (_) => _DialogIsianProfil(
        judul: 'Nama Tampilan',
        awal: _namaBaru,
        placeholder: 'Nama tampilan',
        maks: maksNamaProfil,
        aktif: !terkunci,
        bolehSimpan: (v) =>
            !terkunci && v.trim().isNotEmpty && v.trim() != _namaTersimpan,
        catatan: (v, galat) => terkunci
            ? ('Bisa diubah lagi dalam ${teksSisaHariProfil(sisa)}', true)
            : galat != null
            ? (galat, true)
            : ('${v.length}/$maksNamaProfil', false),
        onSimpan: (v) => app.rename(v.trim()),
      ),
    );
    if (tersimpan == true && mounted) {
      setState(() {
        _namaTersimpan = app.user?.name ?? _namaBaru;
        _namaBaru = _namaTersimpan;
        _galat = false;
        _pesan = 'Nama tersimpan.';
        _segarkanJeda();
      });
    }
  }

  Future<void> _dialogUsername(UserProfile user) async {
    final app = context.read<AppState>();
    final pertama = user.handle.isEmpty;
    final sisa = _pemilik(user) || pertama
        ? 0
        : intOf(user.data['handle_change_available_at']) -
              DateTime.now().millisecondsSinceEpoch;
    final tersimpan = await showDialogHalus<bool>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.6),
      builder: (_) => _DialogIsianProfil(
        judul: pertama ? 'Set Up Username' : 'Ganti Username',
        awal: user.handle,
        placeholder: 'username',
        maks: 20,
        prefix: '@',
        username: true,
        aktif: sisa <= 0,
        bolehSimpan: (v) => sisa <= 0 && v.isNotEmpty,
        catatan: (v, galat) => sisa > 0
            ? ('Bisa diganti lagi dalam ${teksSisaHariProfil(sisa)}', true)
            : galat != null
            ? (galat, true)
            : ('3–20 huruf atau angka', false),
        onSimpan: (v) async {
          final salah = AppState.galatBentukHandle(v);
          if (salah != null) throw AppFailure(salah);
          await app.setHandle(v);
        },
      ),
    );
    if (tersimpan == true && mounted) {
      _info('Username tersimpan.');
    }
  }

  Future<void> _dialogBio(UserProfile user) async {
    final app = context.read<AppState>();
    final bioAwal = user.bio;
    final tersimpan = await showDialogHalus<bool>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.6),
      builder: (_) => _DialogIsianProfil(
        judul: 'Bio',
        awal: bioAwal,
        placeholder: 'Tulis bio singkat…',
        maks: maksBioProfil,
        maksBaris: 4,
        bolehSimpan: (v) => v.trim() != bioAwal,
        catatan: (v, galat) => galat != null
            ? (galat, true)
            : ('${v.length}/$maksBioProfil', false),
        onSimpan: (v) => app.updateBio(v),
      ),
    );
    if (tersimpan == true && mounted) {
      _info('Bio tersimpan.');
    }
  }
}

/// Dialog isian Edit Profil (nama/username/bio): kolom popup radius 16,
/// catatan di bawahnya, Batal + Simpan; galat server tampil di catatan
/// dan dialog tetap terbuka (`KyoraAlertDialog` + `OutlinedTextField`
/// Kotlin).
class _DialogIsianProfil extends StatefulWidget {
  const _DialogIsianProfil({
    required this.judul,
    required this.awal,
    required this.placeholder,
    required this.maks,
    required this.bolehSimpan,
    required this.catatan,
    required this.onSimpan,
    this.maksBaris = 1,
    this.prefix,
    this.username = false,
    this.aktif = true,
  });

  final String judul, awal, placeholder;
  final int maks, maksBaris;
  final String? prefix;

  /// Username: hanya a–z/A–Z/0–9 ASCII, disimpan huruf kecil maks 20.
  final bool username;
  final bool aktif;
  final bool Function(String nilai) bolehSimpan;

  /// (teks catatan, merah?) dari nilai + galat saat ini.
  final (String, bool) Function(String nilai, String? galat) catatan;
  final Future<void> Function(String nilai) onSimpan;

  @override
  State<_DialogIsianProfil> createState() => _DialogIsianProfilState();
}

class _DialogIsianProfilState extends State<_DialogIsianProfil> {
  late final TextEditingController _teks = TextEditingController(
    text: widget.awal,
  );
  bool _menyimpan = false;
  String? _galat;

  @override
  void dispose() {
    _teks.dispose();
    super.dispose();
  }

  void _berubah(String nilai) {
    if (widget.username) {
      // Hanya huruf/angka ASCII; simbol, spasi, huruf bergaya dibuang.
      final bersih = nilai
          .replaceFirst(RegExp(r'^@'), '')
          .replaceAll(RegExp(r'[^a-zA-Z0-9]'), '')
          .toLowerCase();
      final potong = bersih.length > 20 ? bersih.substring(0, 20) : bersih;
      if (potong != nilai) {
        _teks.value = TextEditingValue(
          text: potong,
          selection: TextSelection.collapsed(offset: potong.length),
        );
      }
    }
    setState(() => _galat = null);
  }

  Future<void> _simpan() async {
    if (_menyimpan) return;
    setState(() => _menyimpan = true);
    try {
      await widget.onSimpan(_teks.text);
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _menyimpan = false;
        _galat = friendlyError(e);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final (catatan, merah) = widget.catatan(_teks.text, _galat);
    return PopScope(
      canPop: !_menyimpan,
      child: KyoraAlertDialog(
        judul: widget.judul,
        labelKonfirmasi: _menyimpan ? 'Menyimpan…' : 'Simpan',
        konfirmasiAktif: !_menyimpan && widget.bolehSimpan(_teks.text),
        onKonfirmasi: _simpan,
        anak: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: _teks,
              enabled: !_menyimpan && widget.aktif,
              maxLength: widget.maks,
              maxLines: widget.maksBaris,
              autofocus: true,
              autocorrect: !widget.username,
              enableSuggestions: !widget.username,
              keyboardType: widget.username
                  ? TextInputType.visiblePassword
                  : TextInputType.text,
              onChanged: _berubah,
              decoration: InputDecoration(
                counterText: '',
                hintText: widget.placeholder,
                hintStyle: TextStyle(color: K.muted.withValues(alpha: 0.55)),
                prefixText: widget.prefix,
                prefixStyle: const TextStyle(color: K.muted),
                filled: true,
                fillColor: K.kolomPopup,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                  borderSide: BorderSide.none,
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                  borderSide: BorderSide.none,
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                  borderSide: BorderSide.none,
                ),
                disabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                  borderSide: BorderSide.none,
                ),
                errorBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              catatan,
              style: TextStyle(
                color: merah ? K.destructive : K.muted,
                fontSize: 11.5,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/* ------------------------------------------------------ koleksi border ---- */

const String _idImortal = 'gi001';

/// Border hasil gacha milik sendiri di Edit Profil (`IsiKoleksiBorder`
/// Kotlin dengan `bisaAtur`): ketuk untuk memasang/melepas, editor warna
/// Imortal saat border itu dipakai. Berlaku seketika.
class _KoleksiBorderProfil extends StatefulWidget {
  const _KoleksiBorderProfil({
    required this.kodeAktif,
    required this.avatar,
    required this.onDipasang,
  });

  /// Bingkai yang sedang terpasang menurut layar Edit Profil.
  final String kodeAktif;
  final String avatar;

  /// Dipanggil dengan kode bingkai lengkap setelah terpasang/terlepas.
  final ValueChanged<String> onDipasang;

  @override
  State<_KoleksiBorderProfil> createState() => _KoleksiBorderProfilState();
}

class _KoleksiBorderProfilState extends State<_KoleksiBorderProfil> {
  KyrstalInfo? _info;
  String _terpasang = '';
  String? _pesan = 'Memuat…';
  bool _sibuk = false;
  int _tampil = 30;
  late List<Color> _warnaImortal = _bawaanImortal;

  List<Color> get _bawaanImortal => frameById(_idImortal)?.colors ?? const [];

  @override
  void initState() {
    super.initState();
    _terpasang = widget.kodeAktif;
    _muat();
  }

  @override
  void didUpdateWidget(_KoleksiBorderProfil old) {
    super.didUpdateWidget(old);
    if (old.kodeAktif != widget.kodeAktif) _terpasang = widget.kodeAktif;
  }

  Future<void> _muat() async {
    try {
      final info = await context.read<AppState>().cloud.kyrstalInfo();
      if (!mounted) return;
      setState(() {
        _info = info;
        _terpasang = widget.kodeAktif.isNotEmpty
            ? widget.kodeAktif
            : info.terpasang;
        _pesan = null;
        final kustom = _warnaKustomDari(_terpasang);
        if (kustom != null) _warnaImortal = kustom;
      });
    } catch (e) {
      if (mounted) {
        setState(() => _pesan = friendlyError(e));
      }
    }
  }

  List<Color>? _warnaKustomDari(String kode) {
    for (final token in kode.toLowerCase().split(',')) {
      final t = token.trim();
      if (!t.startsWith('w=')) continue;
      final hex = t.substring(2).split('-');
      if (hex.length != 4 || hex.any((h) => h.length != 6)) return null;
      final warna = <Color>[];
      for (final h in hex) {
        final v = int.tryParse(h, radix: 16);
        if (v == null) return null;
        warna.add(Color(0xFF000000 | v));
      }
      return warna;
    }
    return null;
  }

  String _hexWarna(Color c) =>
      (c.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0');

  Future<void> _pasang(BorderKoleksi b, bool dipakai) async {
    if (_sibuk) return;
    final app = context.read<AppState>();
    setState(() => _sibuk = true);
    final tujuan = dipakai ? '' : b.id;
    // Imortal dipasang bersama warna kustomnya (bila diubah dari bawaan).
    final hex = tujuan == _idImortal && _warnaImortal != _bawaanImortal
        ? _warnaImortal.map(_hexWarna).toList()
        : null;
    try {
      final kode = await app.pasangBorder(tujuan, warnaHex: hex);
      if (!mounted) return;
      setState(() {
        _terpasang = kode;
        _pesan = null;
      });
      widget.onDipasang(kode);
    } catch (e) {
      if (mounted) setState(() => _pesan = friendlyError(e));
    } finally {
      if (mounted) setState(() => _sibuk = false);
    }
  }

  Future<void> _simpanWarnaImortal(List<String>? hex) async {
    if (_sibuk) return;
    final app = context.read<AppState>();
    setState(() => _sibuk = true);
    try {
      final kode = await app.pasangBorder(_idImortal, warnaHex: hex);
      if (!mounted) return;
      setState(() {
        _terpasang = kode;
        _pesan = null;
      });
      widget.onDipasang(kode);
    } catch (e) {
      if (mounted) setState(() => _pesan = friendlyError(e));
    } finally {
      if (mounted) setState(() => _sibuk = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final info = _info;
    // Paling langka di atas; border lama tanpa gambar tidak ditampilkan.
    final punya = info == null
        ? const <BorderKoleksi>[]
        : (info.kolam
              .where((b) => b.dimiliki && frameById(b.id) != null)
              .toList()
            ..sort(
              (a, b) => urutanRaritasKode(
                b.raritas.code,
              ).compareTo(urutanRaritasKode(a.raritas.code)),
            ));
    final imortalDipakai =
        _terpasang.split(',').first == _idImortal &&
        punya.any((b) => b.id == _idImortal);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (info != null && punya.isEmpty)
          const Text(
            'Belum ada border. Summon untuk mengoleksi border.',
            style: TextStyle(color: K.muted, fontSize: 12),
          ),
        if (imortalDipakai) ...[
          _EditorWarnaImortal(
            warna: _warnaImortal,
            bawaan: _bawaanImortal,
            tersimpan: _warnaKustomDari(_terpasang) ?? _bawaanImortal,
            sibuk: _sibuk,
            avatar: widget.avatar,
            onUbah: (w) => setState(() => _warnaImortal = w),
            onSimpan: _simpanWarnaImortal,
          ),
          const SizedBox(height: 10),
        ],
        for (var awal = 0; awal < punya.take(_tampil).length; awal += 3)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (var i = awal; i < awal + 3; i++) ...[
                  if (i > awal) const SizedBox(width: 8),
                  Expanded(
                    child: i < punya.take(_tampil).length
                        ? _ubinBorder(punya[i])
                        : const SizedBox(),
                  ),
                ],
              ],
            ),
          ),
        if (punya.length > _tampil)
          GestureDetector(
            onTap: () => setState(() => _tampil += 30),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Center(
                child: Text(
                  'Tampilkan lebih banyak (${punya.length - _tampil})',
                  style: TextStyle(
                    color: K.accent,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          ),
        if (_pesan != null)
          Text(_pesan!, style: const TextStyle(color: K.muted, fontSize: 12)),
      ],
    );
  }

  Widget _ubinBorder(BorderKoleksi b) {
    final dipakai = _terpasang.split(',').first == b.id;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: _sibuk ? null : () => _pasang(b, dipakai),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 280),
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          color: dipakai
              ? K.accent.withValues(alpha: 0.16)
              : const Color(0x0FFFFFFF),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(
          children: [
            SizedBox(
              height: 76,
              child: Center(
                child: FramedAvatar(
                  url: widget.avatar,
                  // Foto ±48dp (PratinjauBorder Kotlin).
                  size: 58,
                  frameId: dipakai ? _terpasang : b.id,
                ),
              ),
            ),
            const SizedBox(height: 4),
            Text(
              frameById(b.id)?.name ?? b.id,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: K.text, fontSize: 11.5),
            ),
            Text(
              b.raritas.label,
              maxLines: 1,
              style: TextStyle(
                color: warnaRaritasKode(b.raritas.code).withValues(alpha: 0.75),
                fontSize: 10,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Atur warna border Imortal: empat slot (inti, sayap tengah, sayap luar,
/// kilau) + pratinjau (`EditorWarnaImortal` Kotlin).
class _EditorWarnaImortal extends StatelessWidget {
  const _EditorWarnaImortal({
    required this.warna,
    required this.bawaan,
    required this.tersimpan,
    required this.sibuk,
    required this.avatar,
    required this.onUbah,
    required this.onSimpan,
  });

  final List<Color> warna, bawaan, tersimpan;
  final bool sibuk;
  final String avatar;
  final ValueChanged<List<Color>> onUbah;

  /// `null` = warna bawaan (tanpa token kustom).
  final ValueChanged<List<String>?> onSimpan;

  static const _label = ['Inti cahaya', 'Sayap tengah', 'Sayap luar', 'Kilau'];
  static const _palet = <Color>[
    Color(0xFFFFFFFF),
    Color(0xFFFDE68A),
    Color(0xFFFBBF24),
    Color(0xFFFB923C),
    Color(0xFFF87171),
    Color(0xFFF472B6),
    Color(0xFFE879F9),
    Color(0xFFA78BFA),
    Color(0xFF818CF8),
    Color(0xFF60A5FA),
    Color(0xFF7DD3FC),
    Color(0xFF22D3EE),
    Color(0xFF34D399),
    Color(0xFF86EFAC),
    Color(0xFFA3E635),
    Color(0xFF94A3B8),
  ];

  String _hex(Color c) =>
      (c.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0');

  bool _sama(List<Color> a, List<Color> b) =>
      a.length == b.length &&
      List.generate(a.length, (i) => a[i] == b[i]).every((e) => e);

  @override
  Widget build(BuildContext context) {
    final status = sibuk
        ? 'Menyimpan…'
        : _sama(warna, tersimpan)
        ? '✓ Tersimpan'
        : 'Simpan warna';
    final bisaSimpan = !sibuk && !_sama(warna, tersimpan);
    final kodePratinjau = '$_idImortal,w=${warna.map(_hex).join('-')}';
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: 6),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: K.secondary,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Warna Dewa Angin Abadi',
            style: TextStyle(
              color: K.text,
              fontSize: 13,
              fontWeight: FontWeight.w700,
            ),
          ),
          SizedBox(
            height: 170,
            child: Center(
              child: FramedAvatar(
                url: avatar,
                // Foto ±64dp (pratinjau Imortal Kotlin).
                size: 78,
                frameId: kodePratinjau,
              ),
            ),
          ),
          for (var slot = 0; slot < warna.length; slot++) ...[
            Text(
              slot < _label.length ? _label[slot] : 'Warna ${slot + 1}',
              style: const TextStyle(color: K.muted, fontSize: 11),
            ),
            const SizedBox(height: 4),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final c in _palet) ...[
                    GestureDetector(
                      onTap: () => onUbah([
                        for (var i = 0; i < warna.length; i++)
                          i == slot ? c : warna[i],
                      ]),
                      child: AnimatedScale(
                        scale: c == warna[slot] ? 1.18 : 1,
                        duration: const Duration(milliseconds: 200),
                        child: Container(
                          width: 28,
                          height: 28,
                          margin: const EdgeInsets.symmetric(vertical: 3),
                          decoration: BoxDecoration(
                            color: c,
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: c == warna[slot]
                                  ? Colors.white
                                  : Colors.transparent,
                              width: 2,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 8),
          ],
          Row(
            children: [
              Expanded(
                child: GestureDetector(
                  onTap: bisaSimpan
                      ? () => onSimpan(
                          _sama(warna, bawaan)
                              ? null
                              : warna.map(_hex).toList(),
                        )
                      : null,
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 350),
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    decoration: BoxDecoration(
                      color: status == '✓ Tersimpan'
                          ? const Color(0xFF16A34A)
                          : K.accent,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        if (sibuk) ...[
                          const SizedBox(
                            width: 13,
                            height: 13,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          ),
                          const SizedBox(width: 6),
                        ],
                        Text(
                          status,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              GestureDetector(
                onTap: sibuk ? null : () => onUbah(bawaan),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: K.accent.withValues(alpha: 0.22),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Text(
                    'Setel ulang',
                    style: TextStyle(color: K.text, fontSize: 12),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/* ------------------------------------------------------- koleksi warna ---- */

/// Warna nama di Edit Profil (`IsiKoleksiWarnaProfil` + `IsiKoleksiWarna`
/// Kotlin): pratinjau nama dengan warna terpasang, filter raritas, daftar
/// warna yang diketuk untuk memasang/melepas seketika.
class _KoleksiWarnaProfil extends StatefulWidget {
  const _KoleksiWarnaProfil({required this.nama, required this.onDipasang});
  final String nama;

  /// Dipanggil dengan kode bingkai lengkap setelah warna dipasang/dilepas.
  final ValueChanged<String> onDipasang;

  @override
  State<_KoleksiWarnaProfil> createState() => _KoleksiWarnaProfilState();
}

class _KoleksiWarnaProfilState extends State<_KoleksiWarnaProfil> {
  InfoWarna? _info;
  String? _pesan = 'Memuat…';
  bool _sibuk = false;
  String? _filter;
  int _tampil = 30;

  @override
  void initState() {
    super.initState();
    _muat();
  }

  Future<void> _muat() async {
    try {
      final info = await context.read<AppState>().cloud.kyrstalInfo();
      if (!mounted) return;
      setState(() {
        _info = info.warna;
        _pesan = null;
      });
    } catch (e) {
      if (mounted) setState(() => _pesan = friendlyError(e));
    }
  }

  Future<void> _pasang(WarnaKoleksi w, bool dipakai) async {
    if (_sibuk) return;
    final app = context.read<AppState>();
    setState(() => _sibuk = true);
    final tujuan = dipakai ? '' : w.id;
    try {
      final kode = await app.pasangWarnaNama(tujuan);
      if (!mounted) return;
      setState(() {
        final lama = _info!;
        _info = InfoWarna.fromJson({
          'kolam': [
            for (final k in lama.kolam)
              {'id': k.id, 'raritas': k.raritas.code, 'jumlah': k.jumlah},
          ],
          'terpasang': tujuan,
          'pity_sisa': lama.pitySisa,
          'kembali': lama.kembali,
        });
        _pesan = null;
      });
      widget.onDipasang(kode);
    } catch (e) {
      if (mounted) setState(() => _pesan = friendlyError(e));
    } finally {
      if (mounted) setState(() => _sibuk = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final data = _info;
    if (data == null) {
      return Text(
        _pesan ?? '',
        style: const TextStyle(color: K.muted, fontSize: 12),
      );
    }
    final aktif = katalogWarnaNama[data.terpasang];
    final punya = data.kolam.where((w) => w.dimiliki).toList()
      ..sort(
        (a, b) => urutanRaritasKode(
          b.raritas.code,
        ).compareTo(urutanRaritasKode(a.raritas.code)),
      );
    final tingkat = <String>[];
    for (final w in punya) {
      if (!tingkat.contains(w.raritas.code)) tingkat.add(w.raritas.code);
    }
    final tersaring = punya
        .where((w) => _filter == null || w.raritas.code == _filter)
        .toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Pratinjau: nama sendiri dengan warna yang sedang terpasang.
        Container(
          width: double.infinity,
          margin: const EdgeInsets.only(bottom: 4),
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
          decoration: BoxDecoration(
            color: const Color(0x1AFFFFFF),
            gradient: aktif == null
                ? null
                : RadialGradient(
                    colors: [
                      (wakilWarnaNama(data.terpasang) ?? aktif.$2.first)
                          .withValues(alpha: 0.12),
                      Colors.transparent,
                    ],
                    radius: 1.2,
                  ),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Column(
            children: [
              if (aktif != null) ...[
                NamaWarna(
                  widget.nama.isEmpty ? 'Namamu' : widget.nama,
                  id: data.terpasang,
                  ukuran: 18,
                  berat: FontWeight.w800,
                ),
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    '${aktif.$1} · '
                    '${labelRaritasKode(raritasWarnaNama(data.terpasang))}',
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.65),
                      fontSize: 11,
                    ),
                  ),
                ),
              ] else ...[
                Text(
                  widget.nama.isEmpty ? 'Namamu' : widget.nama,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    'Tanpa warna khusus',
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.55),
                      fontSize: 11,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
        if (punya.isEmpty)
          const Text(
            'Belum ada warna. Summon untuk mengoleksi warna nama.',
            style: TextStyle(color: K.muted, fontSize: 12),
          )
        else ...[
          const Padding(
            padding: EdgeInsets.only(bottom: 10),
            child: Text(
              'Ketuk warna untuk memakainya di namamu (komentar, chat, '
              'profil, dan lainnya). Ketuk lagi untuk melepas.',
              style: TextStyle(color: K.muted, fontSize: 11.5),
            ),
          ),
          if (tingkat.length > 1)
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(
                children: [
                  _chipFilter('Semua ${punya.length}', null),
                  for (final kode in tingkat) ...[
                    const SizedBox(width: 8),
                    _chipFilter(
                      '${labelRaritasKode(kode)} '
                      '${punya.where((w) => w.raritas.code == kode).length}',
                      kode,
                    ),
                  ],
                ],
              ),
            ),
          for (final w in tersaring.take(_tampil)) _barisWarna(w, data),
          if (tersaring.length > _tampil)
            GestureDetector(
              onTap: () => setState(() => _tampil += 30),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Center(
                  child: Text(
                    'Tampilkan lebih banyak (${tersaring.length - _tampil})',
                    style: TextStyle(
                      color: K.accent,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ),
        ],
        if (_pesan != null)
          Text(_pesan!, style: TextStyle(color: K.accent, fontSize: 12)),
      ],
    );
  }

  Widget _chipFilter(String label, String? kode) {
    final pilih = _filter == kode;
    return GestureDetector(
      onTap: () => setState(() {
        _filter = kode;
        _tampil = 30;
      }),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 7),
        decoration: BoxDecoration(
          color: pilih
              ? K.accent.withValues(alpha: 0.24)
              : const Color(0x0FFFFFFF),
          borderRadius: BorderRadius.circular(50),
        ),
        child: Text(
          label,
          maxLines: 1,
          softWrap: false,
          style: TextStyle(
            color: pilih ? Colors.white : K.muted,
            fontSize: 11.5,
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
    );
  }

  Widget _barisWarna(WarnaKoleksi w, InfoWarna data) {
    final gaya = katalogWarnaNama[w.id];
    final dipakai = data.terpasang == w.id;
    final tint = warnaRaritasKode(w.raritas.code);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: _sibuk ? null : () => _pasang(w, dipakai),
      child: Container(
        margin: const EdgeInsets.only(bottom: 6),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        decoration: BoxDecoration(
          color: dipakai
              ? K.accent.withValues(alpha: 0.16)
              : Colors.white.withValues(alpha: 0.04),
          borderRadius: BorderRadius.circular(18),
        ),
        child: Row(
          children: [
            Container(
              width: 34,
              height: 34,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.06),
                borderRadius: BorderRadius.circular(11),
              ),
              child: Container(
                width: 12,
                height: 12,
                decoration: BoxDecoration(
                  color: wakilWarnaNama(w.id) ?? tint,
                  borderRadius: BorderRadius.circular(50),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: gaya == null
                  ? Text(
                      w.id,
                      maxLines: 1,
                      style: const TextStyle(color: Colors.white, fontSize: 13),
                    )
                  : Align(
                      alignment: Alignment.centerLeft,
                      child: NamaWarna(
                        gaya.$1,
                        id: w.id,
                        ukuran: 13.5,
                        berat: FontWeight.w800,
                      ),
                    ),
            ),
            Text(
              w.raritas.label,
              maxLines: 1,
              style: const TextStyle(color: K.muted, fontSize: 9.5),
            ),
            if (dipakai) ...[
              const SizedBox(width: 8),
              const Text(
                '✓',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Pratinjau bentuk pita 54x24 (`PilihanBentuk` Kotlin): isian gradien
/// warna dasar & pasangannya digelapkan 18%/26%.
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
