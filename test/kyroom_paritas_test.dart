import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kyora/core/config.dart';
import 'package:kyora/data/extra_models.dart';
import 'package:kyora/data/models.dart';
import 'package:kyora/data/suara_native.dart';
import 'package:kyora/data/suara_pcm.dart';
import 'package:kyora/state/app_state.dart';
import 'package:kyora/state/kyroom_session.dart';
import 'package:kyora/ui/theme.dart';
import 'package:kyora/ui/widgets/chat_ui.dart';
import 'package:kyora/ui/widgets/kyroom_interaksi.dart';
import 'package:kyora/ui/widgets/kyroom_overlay.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:video_player/video_player.dart';

KyroomMember anggota(String id, {bool saya = false, bool dibisukan = false}) =>
    KyroomMember(
      id: id,
      saya: saya,
      nama: id,
      bisu: true,
      dibisukan: dibisukan,
    );

KyroomNobar buatNobar({
  String eps = 'anime-episode-1',
  double posisi = 10,
  bool main = true,
  int rev = 1,
}) => KyroomNobar(
  eps: eps,
  judul: 'Anime - Ep 1',
  animeSlug: 'anime',
  posisi: posisi,
  main: main,
  speed: 1,
  rev: rev,
);

KyroomRoom room({
  String id = 'room-1',
  String host = 'saya',
  String pengendali = 'saya',
  KyroomNobar? nb,
  int nobarRev = 1,
  List<KyroomMember>? members,
  List<KyroomMessage> chat = const [],
  int chatN = 0,
  int emoteN = 0,
}) => KyroomRoom(
  id: id,
  nama: 'Room Nobar',
  host: host,
  maks: 8,
  anggota: members ?? [anggota('saya', saya: true), anggota('teman')],
  nobar: nb,
  nobarRev: nobarRev,
  pengendali: pengendali,
  emoteN: emoteN,
  chatN: chatN,
  chat: chat,
);

class GatewayPalsu implements KyroomGateway {
  KyroomRoom? roomKini;
  Object? galatLihat;
  Object? galatGabung;
  final List<String> panggilan = [];
  final List<KyroomSuara> antreSuara = [];
  int detikXp = 0;
  int selesaiXp = 0;
  final List<WatchEntry> riwayat = [];
  int _chatN = 100;

  @override
  Future<List<KyroomRoom>> rooms() async => [?roomKini];
  @override
  Future<KyroomRoom> buat(String nama) async => roomKini!;
  @override
  Future<KyroomRoom> lihat(String id) async {
    panggilan.add('lihat');
    if (galatLihat != null) throw galatLihat!;
    return roomKini!;
  }

  @override
  Future<KyroomRoom> gabung(String id) async {
    panggilan.add('gabung');
    if (galatGabung != null) throw galatGabung!;
    return roomKini!;
  }

  @override
  Future<void> keluar(String id) async => panggilan.add('keluar:$id');
  @override
  Future<void> mic(String id, bool bisu) async => panggilan.add('mic:$bisu');
  @override
  Future<KyroomRoom> aksi(String id, String target, String aksi) async {
    panggilan.add('aksi:$target:$aksi');
    return roomKini!;
  }

  @override
  Future<KyroomRoom> layar(String id, bool aktif) async {
    panggilan.add('layar:$aktif');
    return roomKini!;
  }

  @override
  Future<void> emote(String id, String ke, String kode) async =>
      panggilan.add('emote:$ke:$kode');
  @override
  Future<KyroomMessage> chat(String id, String teks) async => KyroomMessage(
    n: ++_chatN,
    dari: 'saya',
    saya: true,
    nama: 'saya',
    teks: teks,
    waktu: 0,
  );
  @override
  Future<KyroomRoom> nobar(
    String id, {
    required String eps,
    required String judul,
    required int posisiMs,
    required bool main,
    required double speed,
    required String animeSlug,
  }) async {
    panggilan.add('nobar:$eps:$posisiMs:$main');
    final lama = roomKini!;
    roomKini = lama.copyWith(
      nobar: eps.isEmpty
          ? null
          : buatNobar(eps: eps, posisi: posisiMs / 1000, main: main, rev: 99),
      hapusNobar: eps.isEmpty,
      nobarRev: 99,
    );
    return roomKini!;
  }

  @override
  Future<KyroomSuara> suara(
    String id, {
    required int sejak,
    int? nobarRev,
    int? emoteN,
    int? chatN,
  }) async {
    await Future<void>.delayed(const Duration(milliseconds: 30));
    if (antreSuara.isNotEmpty) return antreSuara.removeAt(0);
    return KyroomSuara.fromJson({
      'n': sejak < 0 ? 0 : sejak,
      'emote_n': emoteN ?? 0,
      'chat_n': chatN ?? 0,
      'suara': [],
      'emote': [],
      'chat': [],
    });
  }

  @override
  Future<void> kirimSuara(String id, String data) async {}
  @override
  Future<EpisodeVideo> episode(String slug, {int? server}) async =>
      EpisodeVideo.fromJson({
        'title': 'Anime Episode 1',
        'episode': {'number': '1'},
        'anime': {'slug': 'anime', 'title': 'Anime'},
        'streams': [
          {'url': 'https://example.invalid/v.mp4', 'quality': '720p'},
        ],
        'subtitles': [
          {
            'url': 'https://example.invalid/id.vtt',
            'label': 'Indonesia',
            'lang': 'id',
          },
        ],
      });
  @override
  Future<AnimeDetail> detail(String slug) async => AnimeDetail.fromJson({
    'slug': 'anime',
    'title': 'Anime',
    'poster': '',
    'episodes': [
      {'slug': 'anime-episode-1', 'title': 'Episode 1', 'episode_number': '1'},
      {'slug': 'anime-episode-2', 'title': 'Episode 2', 'episode_number': '2'},
    ],
  });
  @override
  String get quality => '720p';
  @override
  int get serverUtama => 1;
  @override
  String get audioPilihan => 'sub';
  @override
  Future<void> saveProgress(WatchEntry entry) async => riwayat.add(entry);
  @override
  void recordWatchSeconds(int seconds) => detikXp += seconds;
  @override
  Future<void> finishWatchSession({
    bool pindahEpisode = false,
    bool pemutarTertutup = false,
  }) async => selesaiXp++;
}

class JembatanPalsu implements JembatanSuara {
  bool rekam = false;
  int mulaiRekamKali = 0;
  @override
  Stream<KejadianSuara> get kejadian => const Stream.empty();
  @override
  Future<bool> mintaIzinMic() async => true;
  @override
  Future<bool> mulaiRekam({required int potongMs}) async {
    rekam = true;
    mulaiRekamKali++;
    return true;
  }

  @override
  Future<void> berhentiRekam() async => rekam = false;
  @override
  Future<void> putar(String dari, Uint8List pcm, {double penguat = 1}) async {}
  @override
  Future<void> berhentiPutar([String? dari]) async {}
  @override
  Future<void> aturRuteAudio({
    required bool micHidup,
    required bool keras,
  }) async {}
  @override
  Future<void> mulaiLayanan({
    required String judul,
    required String teks,
  }) async {}
  @override
  Future<void> berhentiLayanan() async {}
}

class PemutarPalsu extends ChangeNotifier implements NobarPlayer {
  bool _playing = false;
  Duration _position = Duration.zero;
  double _volume = 1;
  bool disposed = false;
  final List<String> aksi = [];

  @override
  VideoPlayerController? get controller => null;
  @override
  Listenable get listenable => this;
  @override
  bool get initialized => true;
  @override
  bool get playing => _playing;
  @override
  bool get buffering => false;
  @override
  bool get completed => false;
  @override
  Duration get position => _position;
  @override
  Duration get duration => const Duration(minutes: 24);
  @override
  Size get size => const Size(1280, 720);
  @override
  double get volume => _volume;
  double volumeMinimum = 1;
  @override
  Future<void> play() async {
    _playing = true;
    aksi.add('play');
    notifyListeners();
  }

  @override
  Future<void> pause() async {
    _playing = false;
    aksi.add('pause');
    notifyListeners();
  }

  @override
  Future<void> seekTo(Duration target) async {
    _position = target;
    aksi.add('seek:${target.inMilliseconds}');
    notifyListeners();
  }

  @override
  Future<void> setSpeed(double speed) async => aksi.add('speed:$speed');
  @override
  Future<void> setVolume(double volume) async {
    _volume = volume;
    if (volume < volumeMinimum) volumeMinimum = volume;
    aksi.add('volume:$volume');
  }

  @override
  Future<void> dispose() async {
    disposed = true;
    super.dispose();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late GatewayPalsu gateway;
  late JembatanPalsu jembatan;
  late PemutarPalsu pemutar;
  late KyroomSession sesi;
  late DateTime kini;

  setUp(() {
    gateway = GatewayPalsu();
    jembatan = JembatanPalsu();
    pemutar = PemutarPalsu();
    kini = DateTime(2026, 12, 27, 12);
    sesi = KyroomSession(
      gateway: gateway,
      jembatanSuara: jembatan,
      pembuatPemutar: (_, _) async => pemutar,
      sekarang: () => kini,
      jedaPoll: const Duration(hours: 1),
    );
  });

  tearDown(() async {
    await sesi.keluarDanTunggu();
    sesi.dispose();
  });

  Future<void> jeda([int ms = 80]) =>
      Future<void>.delayed(Duration(milliseconds: ms));

  group('keputusan murni', () {
    test('clamp geser tidak keluar layar', () {
      final hasil = clampGeserDalamLayar(
        const Offset(-999, 999),
        dasar: const Offset(12, 700),
        ukuran: const Size(196, 146),
        layar: const Size(390, 844),
        atas: 24,
        bawah: 34,
      );
      expect(hasil.dx, -12);
      expect(hasil.dy, 844 - 34 - 146 - 700);
    });

    test('visibilitas: keluar aplikasi tidak menutup room', () {
      expect(
        putuskanVisibilitas(visible: false, inPip: true),
        KeputusanVisibilitas.terlihat,
      );
      expect(
        putuskanVisibilitas(visible: false, inPip: false),
        KeputusanVisibilitas.sembunyi,
      );
    });

    test('ukuran popup chat dan mini persis Kotlin', () {
      expect(lebarPopupChatKyroom, 340);
      expect(tinggiPopupChatKyroom, 292);
      expect(lebarMiniKyroom, 196);
    });
  });

  group('sesi global', () {
    test(
      'back=perkecil: sesi tetap, mini nobar, buka lagi, keluar lepas',
      () async {
        gateway.roomKini = room(nb: buatNobar());
        await sesi.mulai(gateway.roomKini!);
        await jeda();
        expect(sesi.penuh, isTrue);
        expect(pemutar.playing, isTrue);

        sesi.perkecil();
        expect(sesi.room, isNotNull);
        expect(sesi.penuh, isFalse);
        expect(sesi.miniNobarAktif, isTrue);
        expect(pemutar.playing, isTrue);
        expect(gateway.panggilan, isNot(contains('keluar:room-1')));

        sesi.bukaPenuh();
        expect(sesi.penuh, isTrue);
        await sesi.keluarDanTunggu();
        expect(sesi.room, isNull);
        expect(gateway.panggilan, contains('keluar:room-1'));
        expect(pemutar.disposed, isTrue);
      },
    );

    test(
      'di-kick host: poll 403 + gabung 403 menutup sesi (anti ghost)',
      () async {
        gateway.roomKini = room();
        await sesi.mulai(gateway.roomKini!);
        gateway.galatLihat = const AppFailure(
          'You are not in this room.',
          status: 403,
        );
        gateway.galatGabung = const AppFailure(
          'You were removed from this room.',
          status: 403,
        );
        await sesi.pollSekali();
        await jeda();
        expect(sesi.room, isNull);
        expect(sesi.penuh, isFalse);
        expect(sesi.pesanSesaat, 'You were removed from this room.');
      },
    );

    test('membership dilepas server: gabung lagi memulihkan sesi', () async {
      gateway.roomKini = room();
      await sesi.mulai(gateway.roomKini!);
      gateway.galatLihat = const AppFailure(
        'You are not in this room.',
        status: 403,
      );
      await sesi.pollSekali();
      expect(sesi.room, isNotNull);
      expect(sesi.menyambung, isFalse);
      expect(gateway.panggilan, contains('gabung'));
    });

    test('putus >5 menit menutup sesi', () async {
      gateway.roomKini = room();
      await sesi.mulai(gateway.roomKini!);
      gateway.galatLihat = const AppFailure('offline');
      await sesi.pollSekali();
      expect(sesi.menyambung, isTrue);
      kini = kini.add(const Duration(minutes: 6));
      await sesi.pollSekali();
      await jeda();
      expect(sesi.room, isNull);
      expect(sesi.pesanSesaat, 'Connection lost.');
    });

    test('chat belum dibaca naik saat popup tutup, nol saat dibuka', () async {
      gateway.roomKini = room();
      await sesi.mulai(gateway.roomKini!);
      gateway.antreSuara.add(
        KyroomSuara.fromJson({
          'n': 1,
          'emote_n': 0,
          'chat_n': 2,
          'suara': [],
          'emote': [],
          'chat': [
            {
              'n': 1,
              'dari': 'teman',
              'saya': false,
              'nama': 'teman',
              'teks': 'halo',
              'waktu': 0,
            },
            {
              'n': 2,
              'dari': 'saya',
              'saya': true,
              'nama': 'saya',
              'teks': 'hai',
              'waktu': 0,
            },
          ],
        }),
      );
      await jeda(160);
      expect(sesi.pesanChat.length, 2);
      expect(sesi.belumDibaca, 1);
      sesi.aturChatTerbuka(true);
      expect(sesi.belumDibaca, 0);
    });

    test('emote lempar optimistik + dedup long-poll', () async {
      gateway.roomKini = room();
      await sesi.mulai(gateway.roomKini!);
      await sesi.lemparEmote('teman', 'tomat');
      expect(sesi.emoteAktif.length, 1);
      expect(sesi.emoteAktif.single.emote.dari, 'saya');
      expect(gateway.panggilan, contains('emote:teman:tomat'));
    });

    test('mic lanjut otomatis setelah host unmute', () async {
      gateway.roomKini = room();
      await sesi.mulai(gateway.roomKini!);
      await sesi.aturMic(true);
      await jeda();
      expect(sesi.suara!.mic, isTrue);
      expect(jembatan.rekam, isTrue);

      gateway.roomKini = room(
        members: [
          anggota('saya', saya: true, dibisukan: true),
          anggota('teman'),
        ],
      );
      await sesi.pollSekali();
      await jeda();
      expect(sesi.micDiminta, isTrue);
      expect(sesi.micHidup, isFalse);
      expect(sesi.suara!.mic, isFalse);
      expect(jembatan.rekam, isFalse);

      gateway.roomKini = room();
      await sesi.pollSekali();
      await jeda();
      expect(sesi.suara!.mic, isTrue);
      expect(jembatan.rekam, isTrue);
      expect(jembatan.mulaiRekamKali, greaterThanOrEqualTo(2));
    });

    test('resume: video seek ke posisi room lalu play lagi', () async {
      gateway.roomKini = room(
        host: 'teman',
        pengendali: 'teman',
        members: [anggota('teman'), anggota('saya', saya: true)],
        nb: buatNobar(posisi: 30),
      );
      await sesi.mulai(gateway.roomKini!);
      await jeda();
      expect(pemutar.playing, isTrue);

      sesi.aturAplikasiTerlihat(false);
      await jeda(20);
      expect(pemutar.playing, isFalse);
      expect(gateway.panggilan, contains('layar:false'));

      // Room jalan terus 20 detik selagi layar mati.
      kini = kini.add(const Duration(seconds: 20));
      sesi.aturAplikasiTerlihat(true);
      await jeda(20);
      expect(pemutar.playing, isTrue);
      expect(pemutar.position.inSeconds, greaterThanOrEqualTo(49));
    });

    test('guard solo: host nobar ditolak, non-host jadi suara saja', () async {
      gateway.roomKini = room(nb: buatNobar());
      await sesi.mulai(gateway.roomKini!);
      await jeda();
      expect(sesi.hostSedangNobar, isTrue);
      expect(sesi.saatMasukPemutarSolo(), isFalse);

      await sesi.keluarDanTunggu();
      pemutar = PemutarPalsu();
      gateway.roomKini = room(
        host: 'teman',
        pengendali: 'teman',
        members: [anggota('teman'), anggota('saya', saya: true)],
        nb: buatNobar(),
      );
      await sesi.mulai(gateway.roomKini!);
      await jeda();
      sesi.perkecil();
      expect(sesi.miniNobarAktif, isTrue);
      expect(sesi.saatMasukPemutarSolo(), isTrue);
      expect(sesi.modeSuaraSaja, isTrue);
      expect(sesi.miniNobarAktif, isFalse);
      expect(pemutar.playing, isFalse);
    });

    test('banner pengendali sementara + ambil alih seek ke sinyal', () async {
      gateway.roomKini = room(
        host: 'teman',
        pengendali: 'teman',
        members: [anggota('teman'), anggota('saya', saya: true)],
        nb: buatNobar(posisi: 10),
      );
      await sesi.mulai(gateway.roomKini!);
      await jeda();
      expect(sesi.pengendaliSementara, isFalse);

      gateway.roomKini = room(
        host: 'teman',
        pengendali: 'saya',
        members: [anggota('teman'), anggota('saya', saya: true)],
        nb: buatNobar(posisi: 80, rev: 2),
        nobarRev: 2,
      );
      await sesi.pollSekali();
      await jeda(20);
      expect(sesi.pengendaliSementara, isTrue);
      expect(pemutar.position.inSeconds, greaterThanOrEqualTo(79));
    });

    test('ducking saat teman bicara + XP detik putar + riwayat', () async {
      gateway.roomKini = room(nb: buatNobar());
      await sesi.mulai(gateway.roomKini!);
      await jeda();
      expect(pemutar.playing, isTrue);

      final pcm = Uint8List.fromList(
        List<int>.generate(5120, (i) => i.isEven ? 0xff : 0x7f),
      );
      sesi.suara!.terimaPotongan(
        PotonganSuaraMasuk('teman', base64Encode(pcm)),
      );
      expect(sesi.suara!.adaYangBicara, isTrue);
      await jeda(1100);
      expect(pemutar.volumeMinimum, lessThanOrEqualTo(.31));
      expect(gateway.detikXp, greaterThanOrEqualTo(1));

      await sesi.keluarDanTunggu();
      expect(gateway.riwayat, isNotEmpty);
      expect(gateway.riwayat.first.episodeSlug, 'anime-episode-1');
      expect(gateway.selesaiXp, greaterThanOrEqualTo(1));
    });
  });

  group('widget', () {
    late AppState app;
    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      app = AppState(await SharedPreferences.getInstance());
    });
    tearDown(() => app.dispose());

    Future<void> pasang(WidgetTester tester, Widget anak) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ChangeNotifierProvider<AppState>.value(
          value: app,
          child: MaterialApp(
            theme: K.theme,
            home: KyoraDimensScope(
              dimens: KyoraDimens.hitung(390),
              child: anak,
            ),
          ),
        ),
      );
    }

    testWidgets('bilah draggable, ketuk membuka room penuh', (tester) async {
      gateway.roomKini = room();
      await sesi.mulai(gateway.roomKini!);
      sesi.perkecil();
      await pasang(
        tester,
        KyroomOverlay(
          sesi: sesi,
          child: const Scaffold(body: Center(child: Text('Beranda'))),
        ),
      );
      await tester.pump();
      expect(find.text('Room Nobar'), findsOneWidget);
      await tester.drag(find.text('Room Nobar'), const Offset(40, -80));
      await tester.pump();
      expect(sesi.geserBilah, isNot(Offset.zero));
      await tester.tap(find.text('Room Nobar'));
      await tester.pump();
      expect(sesi.penuh, isTrue);
      expect(find.text('Chat'), findsOneWidget);
      expect(find.text('Leave'), findsOneWidget);
      await sesi.keluarDanTunggu();
      await tester.pump(const Duration(milliseconds: 80));
    });

    testWidgets('popup chat 340x292 draggable, bubble sendiri beda warna', (
      tester,
    ) async {
      gateway.roomKini = room(
        chat: const [
          KyroomMessage(
            n: 1,
            dari: 'teman',
            saya: false,
            nama: 'teman',
            teks: 'dari teman',
          ),
          KyroomMessage(
            n: 2,
            dari: 'saya',
            saya: true,
            nama: 'saya',
            teks: 'dari saya',
          ),
        ],
        chatN: 2,
      );
      await sesi.mulai(gateway.roomKini!);
      sesi.aturChatTerbuka(true);
      await pasang(
        tester,
        KyroomOverlay(
          sesi: sesi,
          child: const Scaffold(body: SizedBox.expand()),
        ),
      );
      await tester.pump();
      final popup = find.byType(PopupChatKyroom);
      expect(popup, findsOneWidget);
      final ukuran = tester.getSize(popup);
      expect(ukuran.width, 340);
      expect(ukuran.height, 292);
      expect(find.text('dari teman'), findsOneWidget);
      expect(find.text('dari saya'), findsOneWidget);
      // Pengecualian owner: dekorasi bubble sendiri != orang lain.
      expect(
        dekorasiGelembung(dariAku: true, kyroom: true).gradient!.colors,
        isNot(
          dekorasiGelembung(dariAku: false, kyroom: true).gradient!.colors,
        ),
      );
      await tester.tap(find.byTooltip('Close'));
      await tester.pump(const Duration(milliseconds: 400));
      expect(sesi.chatTerbuka, isFalse);
      sesi.aturChatTerbuka(true);
      await tester.pump();
      await tester.drag(find.text('Room chat'), const Offset(-30, -90));
      await tester.pump();
      expect(sesi.geserChat.dy, lessThan(0));
      await sesi.keluarDanTunggu();
      await tester.pump(const Duration(milliseconds: 80));
    });

    testWidgets('popup anggota: emote + kontrol host', (tester) async {
      gateway.roomKini = room();
      await sesi.mulai(gateway.roomKini!);
      await pasang(
        tester,
        KyroomOverlay(
          sesi: sesi,
          child: const Scaffold(body: SizedBox.expand()),
        ),
      );
      await tester.pump();
      await tester.tap(find.text('teman'));
      await tester.pumpAndSettle();
      expect(find.text('Throw emote'), findsOneWidget);
      expect(find.text('Host controls'), findsOneWidget);
      expect(find.text('Mute for everyone'), findsOneWidget);
      expect(find.text('Remove from room'), findsOneWidget);
      await tester.tap(find.text('Tomat'));
      await tester.pumpAndSettle();
      expect(gateway.panggilan, contains('emote:teman:tomat'));
      expect(sesi.emoteAktif, isNotEmpty);
      await sesi.keluarDanTunggu();
      await tester.pump(const Duration(milliseconds: 80));
    });

    testWidgets('room penuh di atas Navigator punya Overlay', (tester) async {
      gateway.roomKini = room();
      await sesi.mulai(gateway.roomKini!);
      sesi.aturChatTerbuka(true);
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      // Pasang persis seperti main.dart: lewat MaterialApp.builder.
      await tester.pumpWidget(
        ChangeNotifierProvider<AppState>.value(
          value: app,
          child: MaterialApp(
            theme: K.theme,
            builder: (_, child) => KyoraDimensScope(
              dimens: KyoraDimens.hitung(390),
              child: KyroomOverlay(sesi: sesi, child: child!),
            ),
            home: const Scaffold(body: SizedBox.expand()),
          ),
        ),
      );
      await tester.pump();
      await tester.tap(find.byType(TextField));
      await tester.pump();
      expect(tester.takeException(), isNull);
      // Popup harus di atas room sehingga tombolnya bisa diketuk.
      sesi.aturChatTerbuka(false);
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(find.text('Leave'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(find.text('Leave room?'), findsNothing);
      await sesi.keluarDanTunggu();
      await tester.pump(const Duration(milliseconds: 80));
    });
  });
}
