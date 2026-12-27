import 'dart:typed_data';

/// Validasi media unggahan — cermin subset `ImageUpload.kt` Kotlin yang
/// dipakai jalur foto profil/background.

/// Background & GIF (termasuk MP4) wajib **di bawah 10 MB**
/// (`MAKS_BACKGROUND_BYTE` Kotlin).
const int maksBackgroundByte = 10 * 1024 * 1024;

/// Batas GIF chat (keputusan owner): picker bebas untuk semua pengguna,
/// durasi maksimal 30 detik, unggahan harus di bawah 5 MB.
const Duration maksDurasiGif = Duration(seconds: 30);
const int maksUnggahGifByte = 5 * 1024 * 1024;

/// Durasi satu putaran GIF dari jumlah delay antar-frame (Graphic Control
/// Extension), atau `null` bila struktur tak terbaca. Delay 0-10ms
/// dihitung 100ms mengikuti clamp browser. Loop NETSCAPE tidak
/// mengalikan durasi (satu putaran yang dinilai).
Duration? durasiGif(List<int> b) {
  if (mimeDariMagic(b) != 'image/gif' || b.length < 13) return null;
  var i = 6; // header GIF87a/89a
  // Logical Screen Descriptor: packed field di offset 10.
  final packed = b[10];
  i += 7;
  if (packed & 0x80 != 0) i += 3 * (1 << ((packed & 0x07) + 1));
  var totalCs = 0;
  var adaFrame = false;
  bool lewatiSubBlok() {
    while (true) {
      if (i >= b.length) return false;
      final ukuran = b[i++];
      if (ukuran == 0) return true;
      i += ukuran;
      if (i > b.length) return false;
    }
  }

  while (i < b.length) {
    final penanda = b[i++];
    if (penanda == 0x3B) break; // trailer
    if (penanda == 0x21) {
      // Extension: label + sub-blok. GCE (0xF9) membawa delay frame.
      if (i >= b.length) return null;
      final label = b[i++];
      if (label == 0xF9) {
        if (i + 6 > b.length || b[i] != 4) return null;
        var delayCs = b[i + 2] | (b[i + 3] << 8);
        if (delayCs <= 1) delayCs = 10;
        totalCs += delayCs;
        adaFrame = true;
        i += 6; // ukuran, packed, delay(2), indeks transparan, terminator
      } else if (!lewatiSubBlok()) {
        return null;
      }
    } else if (penanda == 0x2C) {
      // Image descriptor 9 byte + tabel warna lokal opsional + data LZW.
      if (i + 9 > b.length) return null;
      final packedGambar = b[i + 8];
      i += 9;
      if (packedGambar & 0x80 != 0) {
        i += 3 * (1 << ((packedGambar & 0x07) + 1));
      }
      if (i >= b.length) return null;
      i++; // ukuran kode LZW minimum
      if (!lewatiSubBlok()) return null;
    } else {
      return null;
    }
  }
  return adaFrame ? Duration(milliseconds: totalCs * 10) : null;
}

/// Batas ukuran media server per jenis (`batasMedia` Kotlin, selaras
/// `MEDIA_BATAS_BYTE` backend).
int batasMedia(String jenis) => switch (jenis.trim().toLowerCase()) {
  'bukti' || 'qris' || 'ikon' => 4 * 1024 * 1024,
  'stiker' ||
  'chat_global' ||
  'chat_pb' ||
  'chat_clan' ||
  'feedback' => 5 * 1024 * 1024,
  _ => 10 * 1024 * 1024,
};

/// Jenis media menurut magic bytes (JPEG, PNG, WebP, GIF, MP4) —
/// `mimeDariMagic` Kotlin.
String? mimeDariMagic(List<int> b) {
  if (b.length >= 3 && b[0] == 0xFF && b[1] == 0xD8 && b[2] == 0xFF) {
    return 'image/jpeg';
  }
  if (b.length >= 8 &&
      b[0] == 0x89 &&
      b[1] == 0x50 &&
      b[2] == 0x4E &&
      b[3] == 0x47 &&
      b[4] == 0x0D &&
      b[5] == 0x0A &&
      b[6] == 0x1A &&
      b[7] == 0x0A) {
    return 'image/png';
  }
  if (b.length >= 12 &&
      b[0] == 0x52 &&
      b[1] == 0x49 &&
      b[2] == 0x46 &&
      b[3] == 0x46 &&
      b[8] == 0x57 &&
      b[9] == 0x45 &&
      b[10] == 0x42 &&
      b[11] == 0x50) {
    return 'image/webp';
  }
  if (b.length >= 6 &&
      b[0] == 0x47 &&
      b[1] == 0x49 &&
      b[2] == 0x46 &&
      b[3] == 0x38 &&
      (b[4] == 0x37 || b[4] == 0x39) &&
      b[5] == 0x61) {
    return 'image/gif';
  }
  if (b.length >= 12 &&
      b[4] == 0x66 &&
      b[5] == 0x74 &&
      b[6] == 0x79 &&
      b[7] == 0x70) {
    return 'video/mp4';
  }
  return null;
}

/// Benar bila isi berkas adalah GIF (`adalahGif` Kotlin): MIME pemilih
/// `image/gif` langsung benar; selain itu magic bytes yang menentukan
/// (banyak sumber melaporkan MIME umum sehingga GIF salah jalur dipotong
/// jadi gambar diam); nama berkas hanya cadangan bila isi tak terbaca.
bool adalahGif({String? mime, String nama = '', List<int>? bytes}) {
  if ((mime ?? '').toLowerCase() == 'image/gif') return true;
  if (bytes != null && bytes.isNotEmpty) {
    return mimeDariMagic(bytes) == 'image/gif';
  }
  return nama.toLowerCase().endsWith('.gif');
}

/// Benar bila [url] menunjuk berkas GIF, abaikan query/fragmen
/// (`urlGif` Kotlin di KyoraRepo).
bool urlGif(String url) =>
    url.split('#').first.split('?').first.toLowerCase().endsWith('.gif');

/// Pesan galat validasi GIF foto profil, atau `null` bila boleh diunggah
/// apa adanya. Persis Kotlin: GIF khusus Premium/admin/Developer
/// (`punyaAksesPremium`), ukuran harus di bawah 10 MB.
String? galatGifAvatar({required Uint8List bytes, required bool aksesPremium}) {
  if (!aksesPremium) {
    return 'Foto profil GIF hanya untuk pengguna Premium. '
        'Buka Premium untuk memasang GIF sebagai foto profilmu.';
  }
  if (bytes.length >= maksBackgroundByte) {
    return 'Ukuran GIF harus di bawah 10 MB.';
  }
  if (mimeDariMagic(bytes) != 'image/gif') {
    return 'Berkas bukan gambar JPEG/PNG/WebP/GIF atau video MP4 yang sah';
  }
  return null;
}

/// Benar bila [url] adalah foto profil Google, yang bisa berupa GIF
/// beranimasi walau tanpa ekstensi `.gif`.
bool urlGoogle(String url) => url.contains('googleusercontent.com');

/// Ubah alamat foto Google menjadi versi **gambar diam** (JPEG, bingkai
/// pertama) dengan menambahkan opsi `-rj` (`urlAvatarStatis` Kotlin).
/// Alamat lain dibiarkan apa adanya. Dipakai untuk pemilik non-Premium:
/// GIF Google mereka tidak boleh bergerak.
String urlAvatarStatis(String url) {
  if (!urlGoogle(url)) return url;
  final akhir = url.substring(url.lastIndexOf('/') + 1);
  final idx = akhir.indexOf('=');
  if (idx < 0) return '$url=s256-c-rj';
  if (akhir.substring(idx).contains('-rj')) return url;
  return '$url-rj';
}

/// Benar bila [url] mungkin gambar beranimasi sehingga tidak boleh
/// di-resize saat dekode (resize membekukan GIF di bingkai pertama):
/// berkas `.gif`, foto Google (bisa GIF), atau media server Kyora
/// `/media/<uuid>` tanpa ekstensi statis yang jelas.
bool mungkinBeranimasi(String url) {
  if (urlGif(url) || urlGoogle(url)) return true;
  final bersih = url.split('#').first.split('?').first.toLowerCase();
  if (!bersih.contains('/media/')) return false;
  return !const ['.jpg', '.jpeg', '.png', '.webp', '.mp4'].any(bersih.endsWith);
}

/// MIME unggahan dari isi berkas (magic bytes) lebih dulu, nama berkas
/// hanya cadangan. Nama/MIME pemilih sering salah untuk GIF (mis. dari
/// WhatsApp/papan ketik) dan MIME yang salah membuat server memperlakukan
/// GIF sebagai gambar diam.
String mimeUnggah(List<int> bytes, String nama) {
  final dariIsi = mimeDariMagic(bytes);
  if (dariIsi != null) return dariIsi;
  final n = nama.toLowerCase();
  if (n.endsWith('.gif')) return 'image/gif';
  if (n.endsWith('.png')) return 'image/png';
  if (n.endsWith('.webp')) return 'image/webp';
  if (n.endsWith('.mp4')) return 'video/mp4';
  return 'image/jpeg';
}

/// Pesan galat validasi banner bergerak (GIF/MP4), atau `null` bila boleh
/// diunggah. Banner khusus Premium/admin/Developer/owner
/// (`punyaAksesPremium`), di bawah 10 MB, isi harus benar GIF/MP4.
String? galatBannerBergerak({
  required Uint8List bytes,
  required bool aksesPremium,
  required bool video,
}) {
  if (!aksesPremium) {
    return 'Banner gambar/GIF khusus Premium, admin, dan Developer. '
        'Buka Premium untuk memasang banner di profilmu.';
  }
  if (bytes.length >= maksBackgroundByte) {
    return 'Ukuran background harus di bawah 10 MB.';
  }
  final mime = mimeDariMagic(bytes);
  if (video ? mime != 'video/mp4' : mime != 'image/gif') {
    return 'Berkas bukan gambar JPEG/PNG/WebP/GIF atau video MP4 yang sah';
  }
  return null;
}

/// Pesan galat validasi lampiran chat/stiker, atau `null` bila boleh
/// diunggah (mungkin setelah kompresi gambar statis). Persis
/// `siapkanMedia` Kotlin + batas owner: isi tak dikenal ditolak;
/// GIF/MP4 mencapai [batasMedia] (stiker & chat: harus di bawah 5 MB)
/// ditolak karena tidak bisa dikompres tanpa membekukan animasi; GIF
/// berdurasi di atas [maksDurasiGif] ditolak; gambar statis kegedean
/// dikompres pemanggil.
String? galatLampiranChat({
  required Uint8List bytes,
  required String jenis,
  required String nama,
}) {
  final mime = mimeDariMagic(bytes);
  if (mime == null) {
    return 'Berkas bukan gambar JPEG/PNG/WebP/GIF atau video MP4 yang sah';
  }
  final batas = batasMedia(jenis);
  // GIF/MP4 tidak bisa dikompres tanpa membekukan animasi: unggahan
  // harus di bawah batas (5 MB untuk chat/stiker), sama persis batas
  // pun ditolak. Gambar statis kegedean dikompres pemanggil.
  if (bytes.length >= batas && (mime == 'image/gif' || mime == 'video/mp4')) {
    final mb = batas ~/ (1024 * 1024);
    final saran = mime == 'image/gif'
        ? ' Perkecil GIF (kurangi durasi/resolusi) lalu coba lagi.'
        : '';
    return 'Ukuran berkas harus di bawah $mb MB.$saran';
  }
  if (mime == 'image/gif') {
    final durasi = durasiGif(bytes);
    if (durasi != null && durasi > maksDurasiGif) {
      return 'Durasi GIF ${durasi.inSeconds} detik melebihi batas '
          '${maksDurasiGif.inSeconds} detik. Potong GIF lalu coba lagi.';
    }
  }
  return null;
}
