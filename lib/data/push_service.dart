import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../ui/widgets/avatar_frame.dart';
import 'cloud_api.dart';
import 'extra_models.dart';
import 'models.dart' show teksPreviewPesan;
import 'notifikasi_lokal.dart';
import 'push_payload.dart';

/// Cermin `ChatAktif` Kotlin: layar chat yang sedang dibuka menekan
/// notifikasi untuk percakapan itu, dan push masuk memicu refresh chat.
abstract final class ChatAktif {
  static String? peer;
  static String? room;
  static String? userIdSaya;
  static final ValueNotifier<int> sinyal = ValueNotifier(0);
  static void kabari() => sinyal.value++;
}

/// Handler FCM saat app di latar/tertutup. Data-only digambar sendiri;
/// notification+data sudah digambar sistem (cukup catat lokal).
@pragma('vm:entry-point')
Future<void> kyoraPushBackgroundHandler(RemoteMessage pesan) async {
  await PushService.instance.tanganiLatar(pesan);
}

/// Aksi panel (Balas DM / Terima / Tolak) saat app tidak di depan.
@pragma('vm:entry-point')
void kyoraNotifActionBackground(NotificationResponse respons) {
  unawaited(PushService.instance.tanganiAksi(respons));
}

class PushService {
  PushService._();
  static final PushService instance = PushService._();

  static const channelUpdates = 'kyora_updates';
  static const channelSosial = 'kyora_sosial';
  static const grup = 'kabar_kyora';
  static const idRingkasan = 5550001;
  static const _kunciDedup = 'kyora_push_dedup.ids';
  static const _kunciRingkas = 'kyora_notif_ringkas';

  final FlutterLocalNotificationsPlugin _lokal =
      FlutterLocalNotificationsPlugin();
  SharedPreferences? _prefs;
  bool _siap = false;
  bool get siap => _siap;
  bool izinDiberikan = false;

  /// Target tap yang menunggu gate app siap (login/maintenance selesai).
  final ValueNotifier<PushPayload?> targetTertunda = ValueNotifier(null);

  /// Naik tiap ada kabar lokal baru — badge Home & layar notifikasi dengar ini.
  final ValueNotifier<int> revisi = ValueNotifier(0);

  void Function(String token)? saatTokenBerubah;

  /// Gift pribadi masuk saat aplikasi terbuka (popup Unlock Premium
  /// + segarkan status Premium penerima).
  void Function(PushPayload)? saatGift;

  /// Pesan pribadi masuk saat app di depan: shell menampilkan banner
  /// balas cepat di dalam app. Mengembalikan true bila banner tampil
  /// (notifikasi sistem tidak perlu digambar lagi).
  bool Function(PushPayload)? saatChatMasuk;

  NotifikasiLokal _kotak(SharedPreferences prefs) => NotifikasiLokal(
    prefs,
    akun: prefs.getString('kyora_notif_akun') ?? '',
  );

  Future<void> init(SharedPreferences prefs) async {
    _prefs = prefs;
    await Firebase.initializeApp();
    FirebaseMessaging.onBackgroundMessage(kyoraPushBackgroundHandler);
    await _siapkanLokal(prefs);
    izinDiberikan = await izinAktif();
    FirebaseMessaging.onMessage.listen(
      (p) => unawaited(tanganiPesan(p, latar: false)),
    );
    FirebaseMessaging.onMessageOpenedApp.listen(_dariTapSistem);
    // Backend mengirim ke token registrasi FCM (bukan FID onRegistered),
    // jadi API token lama tetap dipakai meski deprecated.
    // ignore: deprecated_member_use
    FirebaseMessaging.instance.onTokenRefresh.listen((t) {
      saatTokenBerubah?.call(t);
    });
    final awal = await FirebaseMessaging.instance.getInitialMessage();
    if (awal != null) _dariTapSistem(awal);
    final rincian = await _lokal.getNotificationAppLaunchDetails();
    final payload = rincian?.notificationResponse?.payload;
    if ((rincian?.didNotificationLaunchApp ?? false) &&
        payload != null &&
        payload.isNotEmpty) {
      bukaTarget(PushPayload.fromJsonString(payload));
    }
  }

  Future<void> _siapkanLokal(SharedPreferences prefs) async {
    _prefs = prefs;
    if (_siap) return;
    await _lokal.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('ic_stat_kyora'),
      ),
      onDidReceiveNotificationResponse: (r) => unawaited(tanganiAksi(r)),
      onDidReceiveBackgroundNotificationResponse: kyoraNotifActionBackground,
    );
    final android = _lokal
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    await android?.createNotificationChannel(
      const AndroidNotificationChannel(
        channelUpdates,
        'Kabar Kyora',
        description:
            'Kabar episode baru, pembaruan aplikasi, balasan komentar, '
            'dan pesan Kyora.',
        importance: Importance.high,
        enableLights: true,
        ledColor: Color(0xFF7052E8),
        enableVibration: true,
      ),
    );
    await android?.createNotificationChannel(
      const AndroidNotificationChannel(
        channelSosial,
        'Teman & Afinitas',
        description:
            'Permintaan teman dan ajakan Afinitas (pasangan, sahabat, '
            'saudara, kepercayaan).',
        importance: Importance.high,
        enableLights: true,
        ledColor: Color(0xFFFF6B9D),
        enableVibration: true,
      ),
    );
    _siap = true;
  }

  Future<bool> izinAktif() async {
    try {
      final android = _lokal
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();
      final aktif = await android?.areNotificationsEnabled();
      if (aktif != null) return izinDiberikan = aktif;
    } catch (_) {}
    try {
      final s = await FirebaseMessaging.instance.getNotificationSettings();
      return izinDiberikan =
          s.authorizationStatus == AuthorizationStatus.authorized ||
          s.authorizationStatus == AuthorizationStatus.provisional;
    } catch (_) {
      return izinDiberikan;
    }
  }

  Future<bool> mintaIzin() async {
    try {
      final android = _lokal
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();
      final hasil = await android?.requestNotificationsPermission();
      if (hasil != null) return izinDiberikan = hasil;
    } catch (_) {}
    try {
      final s = await FirebaseMessaging.instance.requestPermission(
        alert: true,
        badge: true,
        sound: true,
      );
      return izinDiberikan =
          s.authorizationStatus == AuthorizationStatus.authorized ||
          s.authorizationStatus == AuthorizationStatus.provisional;
    } catch (_) {
      return false;
    }
  }

  Future<String?> tokenFcm() async {
    try {
      // ignore: deprecated_member_use
      return await FirebaseMessaging.instance.getToken();
    } catch (_) {
      return null;
    }
  }

  Future<String> androidId() async {
    try {
      return await const MethodChannel(
            'kyora/system',
          ).invokeMethod<String>('getAndroidId') ??
          '';
    } catch (_) {
      return '';
    }
  }

  void _dariTapSistem(RemoteMessage pesan) {
    final p = PushPayload.fromData(pesan.data);
    if (p.data.isEmpty) return;
    bukaTarget(p);
  }

  void bukaTarget(PushPayload p) {
    unawaited(bersihkanRingkasan());
    targetTertunda.value = p;
  }

  Future<void> bersihkanRingkasan() async {
    try {
      await _lokal.cancel(id: idRingkasan);
    } catch (_) {}
    final prefs = _prefs;
    if (prefs != null) await prefs.remove(_kunciRingkas);
  }

  // ---------- penerimaan pesan ----------

  Future<void> tanganiLatar(RemoteMessage pesan) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.reload();
      await Firebase.initializeApp();
      await _siapkanLokal(prefs);
      await tanganiPesan(pesan, latar: true);
    } catch (_) {
      // Push tidak boleh menjatuhkan proses latar.
    }
  }

  Future<void> tanganiPesan(RemoteMessage pesan, {required bool latar}) async {
    final prefs = _prefs ?? await SharedPreferences.getInstance();
    final data = Map<String, String>.from(pesan.data);
    data.putIfAbsent('title', () => pesan.notification?.title ?? '');
    data.putIfAbsent('body', () => pesan.notification?.body ?? '');
    final p = PushPayload(data);
    // Cadangan di perangkat bila server belum menyaring mode. Notifikasi
    // yang sudah digambar sistem (app di latar) hanya bisa dicegah server.
    if (p.isUpdate) {
      await prefs.reload();
      final pilihan = prefs.getStringList('notif_mode');
      if (pilihan != null &&
          !pilihan.contains(p.mode.isEmpty ? 'anime' : p.mode)) {
        return;
      }
    }
    // Dedup per messageId DAN per peristiwa kanonik: kabar update lama
    // (broadcast anime) dan baru (per-bookmark) untuk episode yang sama
    // tidak tampil dobel di masa transisi backend.
    if (!await _lolosDedup(prefs, [
      if (pesan.messageId != null && pesan.messageId!.isNotEmpty)
        pesan.messageId!,
      if (p.kunciDedup.isNotEmpty) p.kunciDedup,
    ])) {
      return;
    }
    await catatLokal(prefs, p);
    revisi.value++;
    if (p.jenis == 'gift') saatGift?.call(p);
    // Notification+data di latar sudah digambar sistem; jangan dobel.
    if (latar && pesan.notification != null) return;
    // Di depan app: banner balas cepat di dalam app menggantikan
    // notifikasi sistem untuk pesan pribadi.
    if (!latar &&
        p.jenis == 'chat' &&
        !_ditekan(p) &&
        (saatChatMasuk?.call(p) ?? false)) {
      return;
    }
    await tampilkan(p);
  }

  Future<bool> _lolosDedup(SharedPreferences prefs, List<String> kunci) async {
    if (kunci.isEmpty) return true;
    final ids = <String>[];
    try {
      final mentah = prefs.getString(_kunciDedup);
      if (mentah != null) {
        ids.addAll((jsonDecode(mentah) as List).map((e) => '$e'));
      }
    } catch (_) {}
    if (kunci.any(ids.contains)) return false;
    ids.addAll(kunci);
    while (ids.length > 200) {
      ids.removeAt(0);
    }
    await prefs.setString(_kunciDedup, jsonEncode(ids));
    return true;
  }

  /// Catat kabar yang memang disimpan di perangkat: balasan komentar,
  /// giveaway, permintaan &
  /// peristiwa afinitas/teman, dan update episode/chapter bookmark.
  Future<void> catatLokal(SharedPreferences prefs, PushPayload p) async {
    final kotak = _kotak(prefs);
    final judul = p.title.isEmpty ? 'Kyora' : p.title;
    final isi = p.body.isEmpty ? 'Ada kabar baru di Kyora.' : teksPreviewPesan(p.body);
    if (p.isUpdate) {
      await kotak.tambahUpdate(
        judul: judul,
        isi: isi,
        kunci: p.kunciDedup,
        slugDetail: p.slugDetail,
        poster: p.image,
      );
      return;
    }
    switch (p.jenis) {
      case 'komentar':
        await kotak.tambah(
          judul: judul,
          isi: isi,
          slugEpisode: p.episode,
          komentarId: p.komentar,
          dariId: p.dari,
          dariNama: p.nama,
          dariAvatar: p.avatar,
          dariPeran: p.peran,
          dariFrame: p.bingkai,
        );
      case 'giveaway_global':
        // Sedang di room itu (atau giveaway sendiri): tidak perlu dicatat.
        if (_ditekan(p)) return;
        await kotak.tambah(
          jenis: 'giveaway',
          judul: judul,
          isi: isi,
          slugEpisode: p.room,
          pesanId: p.pesan,
          komentarId: p.eventId,
          dariId: p.dari,
          dariNama: p.nama,
          dariAvatar: p.avatar,
          dariPeran: p.peran,
          dariFrame: p.bingkai,
        );
      case 'afinitas':
        if (p.aksi == 'request') {
          await kotak.tambahPermintaan(
            kind: 'affinity',
            refId: p.relasi,
            eventId: p.relasi,
            judul: judul,
            isi: isi,
            dariId: p.dari,
            dariNama: p.nama,
            dariAvatar: p.avatar,
            dariPeran: p.peran,
            dariFrame: p.bingkai,
          );
        } else {
          await kotak.tambahAfinitas(
            eventId: p.eventId.isEmpty ? '${p.relasi}:${p.aksi}' : p.eventId,
            relationId: p.relasi,
            aksi: p.aksi,
            judul: judul,
            isi: isi,
            dariId: p.dari,
            dariNama: p.nama,
            dariAvatar: p.avatar,
            dariPeran: p.peran,
            dariFrame: p.bingkai,
          );
        }
      case 'friend':
        await kotak.tambahPermintaan(
          kind: 'friend',
          refId: p.relasi,
          eventId: p.relasi.isEmpty ? p.eventId : p.relasi,
          judul: judul,
          isi: isi,
          dariId: p.dari,
          dariNama: p.nama,
          dariAvatar: p.avatar,
          dariPeran: p.peran,
          dariFrame: p.bingkai,
        );
    }
  }

  // ---------- tampilan sistem (cermin PushNotifier) ----------

  bool _ditekan(PushPayload p) {
    final saya = ChatAktif.userIdSaya ?? '';
    return switch (p.jenis) {
      'chat' => p.dari.isNotEmpty && p.dari == ChatAktif.peer,
      'balasan_global' => p.room.isNotEmpty && p.room == ChatAktif.room,
      'tag_chat' =>
        p.lokasi != 'clan' && p.room.isNotEmpty && p.room == ChatAktif.room,
      'giveaway_global' =>
        (p.room.isNotEmpty && p.room == ChatAktif.room) ||
            (saya.isNotEmpty && p.dari == saya),
      'pengumuman' => saya.isNotEmpty && p.dari == saya,
      _ => false,
    };
  }

  Future<void> tampilkan(PushPayload p) async {
    if (p.jenisChat && p.jenis != 'premium_trx') ChatAktif.kabari();
    if (_ditekan(p)) return;
    final judul = p.title.isEmpty ? 'Kyora' : p.title;
    final isi = p.body.isEmpty ? 'Ada kabar baru di Kyora.' : teksPreviewPesan(p.body);

    AndroidBitmap<Object>? ikonBesar;
    String? subText;
    StyleInformation gaya = BigTextStyleInformation(
      isi,
      contentTitle: judul,
      summaryText: p.subText,
    );
    if (p.jenisChat && p.adaFotoPengirim) {
      ikonBesar = await _fotoPengirim(p);
      subText = p.subText;
    } else if (p.image.startsWith('http')) {
      final poster = await _unduhBitmap(p.image);
      if (poster != null) {
        ikonBesar = poster;
        gaya = BigPictureStyleInformation(
          poster,
          hideExpandedLargeIcon: true,
          contentTitle: judul,
          summaryText: isi,
        );
      }
    }

    final aksi = <AndroidNotificationAction>[
      if (p.jenis == 'chat')
        const AndroidNotificationAction(
          'balas_dm',
          'Balas',
          inputs: [AndroidNotificationActionInput(label: 'Balas pesan…')],
          showsUserInterface: false,
          cancelNotification: false,
        ),
      if (p.sosial && p.aksi == 'request' && p.relasi.isNotEmpty) ...[
        const AndroidNotificationAction(
          'terima',
          'Terima',
          showsUserInterface: false,
          cancelNotification: false,
        ),
        const AndroidNotificationAction(
          'tolak',
          'Tolak',
          showsUserInterface: false,
          cancelNotification: false,
        ),
      ],
    ];

    final rincian = AndroidNotificationDetails(
      p.channelId,
      p.sosial ? 'Teman & Afinitas' : 'Kabar Kyora',
      channelDescription: p.sosial
          ? 'Permintaan teman dan ajakan Afinitas (pasangan, sahabat, '
                'saudara, kepercayaan).'
          : 'Kabar episode baru, pembaruan aplikasi, balasan komentar, '
                'dan pesan Kyora.',
      icon: p.ikon,
      color: p.sosial ? Color(p.warnaSosial) : const Color(0xFF7052E8),
      importance: Importance.high,
      priority: Priority.high,
      category: p.sosial
          ? AndroidNotificationCategory.social
          : p.jenis == 'chat' && p.dari.isNotEmpty
          ? AndroidNotificationCategory.message
          : null,
      groupKey: grup,
      onlyAlertOnce: p.sosial,
      autoCancel: true,
      largeIcon: ikonBesar,
      subText: subText,
      styleInformation: gaya,
      actions: aksi,
    );
    Future<void> kirim(AndroidNotificationDetails android) => _lokal.show(
      id: p.notifId(),
      title: judul,
      body: isi,
      notificationDetails: NotificationDetails(android: android),
      payload: p.toJsonString(),
    );
    try {
      await kirim(rincian);
    } on PlatformException {
      // Ikon/foto bermasalah tidak boleh membuat notifikasi hilang.
      await kirim(
        AndroidNotificationDetails(
          p.channelId,
          p.sosial ? 'Teman & Afinitas' : 'Kabar Kyora',
          icon: 'ic_stat_kyora',
          importance: Importance.high,
          priority: Priority.high,
          groupKey: grup,
          actions: aksi,
        ),
      );
    }
    await _perbaruiRingkasan(judul, isi);
  }

  Future<void> _perbaruiRingkasan(String judul, String isi) async {
    final prefs = _prefs;
    if (prefs == null) return;
    await prefs.reload();
    final baris = prefs.getStringList(_kunciRingkas) ?? <String>[];
    baris.removeWhere((b) => b.startsWith('$judul\t'));
    baris.add('$judul\t$isi');
    while (baris.length > 5) {
      baris.removeAt(0);
    }
    await prefs.setStringList(_kunciRingkas, baris);
    final teks = baris.map((b) {
      final pisah = b.split('\t');
      final deskripsi = pisah.length > 1 ? pisah[1].split('\n').first : '';
      return deskripsi.isEmpty ? pisah[0] : '${pisah[0]} — $deskripsi';
    }).toList();
    final isiRingkas = baris
        .map((b) {
          final pisah = b.split('\t');
          final deskripsi = pisah.length > 1 ? pisah[1].split('\n').first : '';
          return deskripsi.isEmpty || pisah[0].startsWith(deskripsi)
              ? pisah[0]
              : '${pisah[0]} · $deskripsi';
        })
        .join('\n');
    await _lokal.show(
      id: idRingkasan,
      title: 'Kyora',
      body: isiRingkas,
      notificationDetails: NotificationDetails(
        android: AndroidNotificationDetails(
          channelUpdates,
          'Kabar Kyora',
          icon: 'ic_stat_kyora',
          color: const Color(0xFF7052E8),
          importance: Importance.high,
          priority: Priority.high,
          groupKey: grup,
          setAsGroupSummary: true,
          groupAlertBehavior: GroupAlertBehavior.children,
          onlyAlertOnce: true,
          playSound: false,
          enableVibration: false,
          autoCancel: true,
          styleInformation: InboxStyleInformation(teks, contentTitle: 'Kyora'),
        ),
      ),
    );
  }

  Future<ByteArrayAndroidBitmap?> _unduhBitmap(String url) async {
    try {
      final r = await http
          .get(Uri.parse(url))
          .timeout(const Duration(seconds: 6));
      if (r.statusCode != 200 || r.bodyBytes.isEmpty) return null;
      return ByteArrayAndroidBitmap(r.bodyBytes);
    } catch (_) {
      return null;
    }
  }

  /// Cermin `FotoNotif` Kotlin: avatar lingkaran + cincin bingkai +
  /// lencana mahkota developer / bintang admin, digambar di Dart agar
  /// jalan juga di isolate latar.
  Future<ByteArrayAndroidBitmap?> _fotoPengirim(PushPayload p) async {
    try {
      const sisi = 192.0;
      const pusat = sisi / 2;
      const rAvatar = sisi * 0.38;
      ui.Image? foto;
      if (p.avatar.startsWith('http')) {
        final r = await http
            .get(Uri.parse(p.avatar))
            .timeout(const Duration(seconds: 6));
        if (r.statusCode == 200 && r.bodyBytes.isNotEmpty) {
          final codec = await ui.instantiateImageCodec(r.bodyBytes);
          foto = (await codec.getNextFrame()).image;
        }
      }
      final perekam = ui.PictureRecorder();
      final kanvas = ui.Canvas(perekam);
      if (foto != null) {
        kanvas.save();
        kanvas.clipPath(
          ui.Path()..addOval(
            ui.Rect.fromCircle(
              center: const ui.Offset(pusat, pusat),
              radius: rAvatar,
            ),
          ),
        );
        final skala = math.max(
          (rAvatar * 2) / foto.width,
          (rAvatar * 2) / foto.height,
        );
        final lebar = foto.width * skala, tinggi = foto.height * skala;
        kanvas.drawImageRect(
          foto,
          ui.Rect.fromLTWH(0, 0, foto.width.toDouble(), foto.height.toDouble()),
          ui.Rect.fromLTWH(
            pusat - lebar / 2,
            pusat - tinggi / 2,
            lebar,
            tinggi,
          ),
          ui.Paint()..filterQuality = ui.FilterQuality.medium,
        );
        kanvas.restore();
      } else {
        kanvas.drawCircle(
          const ui.Offset(pusat, pusat),
          rAvatar,
          ui.Paint()..color = const Color(0xFF2563EB),
        );
        final huruf = p.nama.trim().isEmpty
            ? '?'
            : p.nama.trim()[0].toUpperCase();
        final paragraf =
            (ui.ParagraphBuilder(
                    ui.ParagraphStyle(
                      textAlign: ui.TextAlign.center,
                      fontSize: sisi * 0.34,
                      fontWeight: ui.FontWeight.bold,
                    ),
                  )
                  ..pushStyle(ui.TextStyle(color: const Color(0xFFFFFFFF)))
                  ..addText(huruf))
                .build()
              ..layout(const ui.ParagraphConstraints(width: sisi));
        kanvas.drawParagraph(
          paragraf,
          ui.Offset(0, pusat - paragraf.height / 2),
        );
      }
      // Cincin bingkai: 6 busur warna katalog, atau biru polos.
      final warna = warnaBingkaiNotif(p.bingkai) ?? [const Color(0xFF3B82F6)];
      final catCincin = ui.Paint()
        ..style = ui.PaintingStyle.stroke
        ..strokeWidth = sisi * 0.055
        ..strokeCap = ui.StrokeCap.round;
      final kotakCincin = ui.Rect.fromCircle(
        center: const ui.Offset(pusat, pusat),
        radius: rAvatar + sisi * 0.055,
      );
      for (var i = 0; i < 6; i++) {
        catCincin.color = warna[i % warna.length];
        kanvas.drawArc(
          kotakCincin,
          i * math.pi / 3,
          46 * math.pi / 180,
          false,
          catCincin,
        );
      }
      // Lencana peran.
      final dev = p.peran == 'developer';
      if (dev || p.peran == 'admin') {
        const c = sisi * 0.79;
        const r = sisi * 0.17;
        kanvas.drawCircle(
          const ui.Offset(c, c),
          r * 1.18,
          ui.Paint()..color = const Color(0xFF0E1523),
        );
        kanvas.drawCircle(
          const ui.Offset(c, c),
          r,
          ui.Paint()
            ..color = dev ? const Color(0xFFF59E0B) : const Color(0xFF1D9BF0),
        );
        final jalur = ui.Path();
        if (dev) {
          // Mahkota sederhana.
          jalur
            ..moveTo(c - r * 0.55, c + r * 0.38)
            ..lineTo(c - r * 0.62, c - r * 0.30)
            ..lineTo(c - r * 0.22, c + r * 0.02)
            ..lineTo(c, c - r * 0.48)
            ..lineTo(c + r * 0.22, c + r * 0.02)
            ..lineTo(c + r * 0.62, c - r * 0.30)
            ..lineTo(c + r * 0.55, c + r * 0.38)
            ..close();
        } else {
          for (var i = 0; i < 10; i++) {
            final sudut = -math.pi / 2 + i * math.pi / 5;
            final jari = i.isEven ? r * 0.68 : r * 0.3;
            final x = c + jari * math.cos(sudut);
            final y = c + jari * math.sin(sudut);
            if (i == 0) {
              jalur.moveTo(x, y);
            } else {
              jalur.lineTo(x, y);
            }
          }
          jalur.close();
        }
        kanvas.drawPath(jalur, ui.Paint()..color = const Color(0xFFFFFFFF));
      }
      final gambar = await perekam.endRecording().toImage(192, 192);
      final byte = await gambar.toByteData(format: ui.ImageByteFormat.png);
      if (byte == null) return null;
      return ByteArrayAndroidBitmap(byte.buffer.asUint8List());
    } catch (_) {
      return null;
    }
  }

  // ---------- aksi panel ----------

  Future<void> tanganiAksi(NotificationResponse respons) async {
    final mentah = respons.payload ?? '';
    if (mentah.isEmpty) return;
    final p = PushPayload.fromJsonString(mentah);
    final aksi = respons.actionId;
    if (aksi == null || aksi.isEmpty) {
      bukaTarget(p);
      return;
    }
    try {
      final prefs = _prefs ?? await SharedPreferences.getInstance();
      await prefs.reload();
      await _siapkanLokal(prefs);
      final sesi = await const FlutterSecureStorage(
        aOptions: AndroidOptions(encryptedSharedPreferences: true),
      ).read(key: 'kyora-session');
      if (sesi == null || sesi.isEmpty) return;
      final cloud = CloudApi()..session = sesi;
      var berhasil = false;
      if (aksi == 'balas_dm') {
        final teks = (respons.input ?? '').trim();
        if (teks.isEmpty || p.dari.isEmpty) return;
        try {
          await cloud.sendDirectMessage(p.dari, teks);
        } finally {
          await _lokal.cancel(id: p.notifId());
        }
        ChatAktif.kabari();
      } else if (aksi == 'terima' || aksi == 'tolak') {
        final terima = aksi == 'terima';
        if (p.jenis == 'friend') {
          await cloud.decideFriend(p.relasi, terima);
        } else if (p.jenis == 'afinitas') {
          await cloud.decideAffinity(
            p.relasi,
            AffinityKind.fromWire(p.kind),
            terima,
          );
        } else {
          return;
        }
        berhasil = true;
        // Permintaan selesai: tandai baris lokalnya terbaca.
        final kotak = _kotak(prefs);
        final jenisKotak = p.jenis == 'friend' ? 'friend' : 'affinity';
        await kotak.tandaiDibaca('lokal-$jenisKotak-${p.relasi}');
        revisi.value++;
      }
      if (berhasil) await _lokal.cancel(id: p.notifId());
    } catch (_) {
      // Gagal (mis. sesi kedaluwarsa): notifikasi dibiarkan, user bisa
      // membuka app dan memutuskan dari layar notifikasi.
    }
  }
}
