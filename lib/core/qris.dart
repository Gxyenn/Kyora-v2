import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:image/image.dart' as img;
import 'package:qr_flutter/qr_flutter.dart';
import 'package:zxing2/qrcode.dart';

/// Baca isi QR dari foto/screenshot (paritas `bacaQr` di PremiumManual.kt):
/// gambar besar diperkecil bertahap (sisi terpanjang ≤ 2000, lalu dicoba
/// lebar asli/1200/800/500) karena screenshot besar sering gagal terbaca,
/// decode ZXing dengan TRY_HARDER. `null` bila QR tidak terbaca.
String? bacaQrDariBytes(Uint8List bytes) {
  final mentah = img.decodeImage(bytes);
  if (mentah == null) return null;
  var asli = img.bakeOrientation(mentah);
  // Setara inSampleSize Kotlin: perkecil kelipatan 2 sampai ≤ 2000.
  var sampel = 1;
  final terpanjang = asli.width > asli.height ? asli.width : asli.height;
  while (terpanjang ~/ sampel > 2000) {
    sampel *= 2;
  }
  if (sampel > 1) {
    asli = img.copyResize(
      asli,
      width: (asli.width / sampel).round().clamp(1, asli.width),
      height: (asli.height / sampel).round().clamp(1, asli.height),
      interpolation: img.Interpolation.average,
    );
  }
  for (final lebar in [asli.width, 1200, 800, 500]) {
    final b = lebar >= asli.width
        ? asli
        : img.copyResize(
            asli,
            width: lebar,
            height: (asli.height * lebar ~/ asli.width).clamp(1, asli.height),
            interpolation: img.Interpolation.average,
          );
    final px = Int32List(b.width * b.height);
    var i = 0;
    for (final p in b) {
      px[i++] =
          0xFF000000 | (p.r.toInt() << 16) | (p.g.toInt() << 8) | p.b.toInt();
    }
    final gambar = BinaryBitmap(
      HybridBinarizer(RGBLuminanceSource(b.width, b.height, px)),
    );
    try {
      return QRCodeReader()
          .decode(gambar, hints: DecodeHints()..put(DecodeHintType.tryHarder))
          .text;
    } catch (_) {
      // Ukuran ini gagal; coba ukuran berikutnya seperti Kotlin.
    }
  }
  return null;
}

/// [bacaQrDariBytes] di isolate latar agar UI tidak macet pada foto besar.
Future<String?> bacaQrDiLatar(Uint8List bytes) =>
    compute(bacaQrDariBytes, bytes);

const _kanalSistem = MethodChannel('kyora/system');

/// Simpan QRIS [payload] sebagai PNG 720×720 hitam-di-atas-putih ke galeri
/// (Pictures/Kyora), paritas `bitmapQr` + `simpanQrisKeGaleri` Kotlin.
/// Mengembalikan `false` bila gagal (mis. izin tulis Android 8–9 ditolak).
Future<bool> simpanQrisKeGaleri(String payload, String nama) async {
  try {
    final painter = QrPainter(
      data: payload,
      version: QrVersions.auto,
      gapless: true,
      eyeStyle: const QrEyeStyle(
        eyeShape: QrEyeShape.square,
        color: ui.Color(0xFF000000),
      ),
      dataModuleStyle: const QrDataModuleStyle(
        dataModuleShape: QrDataModuleShape.square,
        color: ui.Color(0xFF000000),
      ),
    );
    // Quiet zone standar 4 modul: gambar QR di tengah kanvas putih 720
    // dengan margin setara bitmapQr Kotlin (MARGIN 4).
    const ukuran = 720.0;
    final modul = QrValidator.validate(data: payload).qrCode?.moduleCount ?? 33;
    final margin = ukuran * 4 / (modul + 8);
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);
    canvas.drawRect(
      const ui.Rect.fromLTWH(0, 0, ukuran, ukuran),
      ui.Paint()..color = const ui.Color(0xFFFFFFFF),
    );
    canvas.translate(margin, margin);
    painter.paint(canvas, ui.Size(ukuran - margin * 2, ukuran - margin * 2));
    final gambar = await recorder.endRecording().toImage(
      ukuran.toInt(),
      ukuran.toInt(),
    );
    final data = await gambar.toByteData(format: ui.ImageByteFormat.png);
    if (data == null) return false;
    final ok = await _kanalSistem.invokeMethod<bool>('simpanGambarGaleri', {
      'bytes': data.buffer.asUint8List(),
      'nama': nama,
    });
    return ok ?? false;
  } catch (_) {
    return false;
  }
}
