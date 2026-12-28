package com.kyora.app.suara

import android.Manifest
import android.annotation.SuppressLint
import android.app.Activity
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.media.AudioAttributes
import android.media.AudioDeviceInfo
import android.media.AudioFormat
import android.media.AudioManager
import android.media.AudioRecord
import android.media.AudioTrack
import android.media.MediaRecorder
import android.media.audiofx.AcousticEchoCanceler
import android.media.audiofx.AutomaticGainControl
import android.media.audiofx.NoiseSuppressor
import android.os.Build
import android.os.Handler
import android.os.Looper
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.ArrayBlockingQueue
import java.util.concurrent.TimeUnit

/**
 * Audio native suara PCM Kyroom/catur (port `SuaraGame.kt` + rute audio
 * `KyroomSesi.kt`): rekam mikrofon 8 kHz mono 16-bit dengan AEC/NS/AGC,
 * putar potongan tiap pembicara di jalur AudioTrack sendiri, izin
 * RECORD_AUDIO, dan foreground service mikrofon.
 *
 * Transport HTTP/long-poll dan VAD ada di Dart (`SesiSuara`); plugin ini
 * hanya mengantar byte PCM mentah lewat EventChannel.
 */
class SuaraPlugin(private val activity: Activity) {
    private val handler = Handler(Looper.getMainLooper())

    @Volatile
    private var sink: EventChannel.EventSink? = null
    private var hasilIzin: MethodChannel.Result? = null

    @Volatile
    private var rekamJalan = false

    @Volatile
    private var perekam: AudioRecord? = null

    private val jalur = HashMap<String, JalurPutar>()

    fun daftar(engine: FlutterEngine) {
        val messenger = engine.dartExecutor.binaryMessenger
        MethodChannel(messenger, "kyora/suara").setMethodCallHandler { call, result ->
            try {
                when (call.method) {
                    "mintaIzinMic" -> mintaIzinMic(result)
                    "mulaiRekam" -> result.success(
                        mulaiRekam(call.argument<Int>("potongMs") ?: 160),
                    )
                    "berhentiRekam" -> {
                        berhentiRekam()
                        result.success(null)
                    }
                    "putar" -> {
                        val dari = call.argument<String>("dari") ?: ""
                        val data = call.argument<ByteArray>("data")
                        val penguat = (call.argument<Double>("penguat") ?: 1.0).toFloat()
                        if (dari.isNotEmpty() && data != null && data.isNotEmpty()) {
                            putar(dari, data, penguat)
                        }
                        result.success(null)
                    }
                    "berhentiPutar" -> {
                        berhentiPutar(call.argument<String>("dari"))
                        result.success(null)
                    }
                    "aturRuteAudio" -> {
                        aturRuteAudio(
                            call.argument<Boolean>("micHidup") == true,
                            call.argument<Boolean>("keras") == true,
                        )
                        result.success(null)
                    }
                    "mulaiLayanan" -> {
                        mulaiLayanan(
                            call.argument<String>("judul") ?: "Kyroom",
                            call.argument<String>("teks") ?: "Obrolan suara sedang berjalan",
                        )
                        result.success(null)
                    }
                    "berhentiLayanan" -> {
                        activity.stopService(Intent(activity, SuaraService::class.java))
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            } catch (e: Exception) {
                result.error("SUARA", e.message, null)
            }
        }
        EventChannel(messenger, "kyora/suara/kejadian").setStreamHandler(
            object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    sink = events
                }

                override fun onCancel(arguments: Any?) {
                    sink = null
                }
            },
        )
        SuaraService.onKeluar = { kirimKejadian(mapOf("jenis" to "keluarLayanan")) }
    }

    private fun kirimKejadian(isi: Map<String, Any>) {
        handler.post { sink?.success(isi) }
    }

    // ── Izin mikrofon ────────────────────────────────────────────────────

    private fun izinMicDiberikan(): Boolean =
        activity.checkSelfPermission(Manifest.permission.RECORD_AUDIO) ==
            PackageManager.PERMISSION_GRANTED

    private fun mintaIzinMic(result: MethodChannel.Result) {
        if (izinMicDiberikan()) {
            result.success(true)
            return
        }
        // Permintaan lama yang belum dijawab dianggap ditolak.
        hasilIzin?.success(false)
        hasilIzin = result
        activity.requestPermissions(arrayOf(Manifest.permission.RECORD_AUDIO), KODE_IZIN_MIC)
    }

    /** Diteruskan MainActivity; true bila permintaan ini milik plugin. */
    fun onRequestPermissionsResult(
        requestCode: Int,
        grantResults: IntArray,
    ): Boolean {
        if (requestCode != KODE_IZIN_MIC) return false
        val boleh = grantResults.isNotEmpty() &&
            grantResults[0] == PackageManager.PERMISSION_GRANTED
        hasilIzin?.success(boleh)
        hasilIzin = null
        return true
    }

    // ── Rekam mikrofon ───────────────────────────────────────────────────

    @SuppressLint("MissingPermission")
    private fun mulaiRekam(potongMs: Int): Boolean {
        if (rekamJalan) return true
        if (!izinMicDiberikan()) return false
        val potongByte = ((LAJU * 2 * potongMs) / 1000) and 1.inv()
        val minimal = AudioRecord.getMinBufferSize(
            LAJU, AudioFormat.CHANNEL_IN_MONO, AudioFormat.ENCODING_PCM_16BIT,
        )
        if (minimal <= 0) return false
        val rekam = AudioRecord(
            MediaRecorder.AudioSource.VOICE_COMMUNICATION, LAJU,
            AudioFormat.CHANNEL_IN_MONO, AudioFormat.ENCODING_PCM_16BIT,
            maxOf(minimal, potongByte * 2),
        )
        if (rekam.state != AudioRecord.STATE_INITIALIZED) {
            rekam.release()
            return false
        }
        val sesi = rekam.audioSessionId
        val gema = runCatching {
            if (AcousticEchoCanceler.isAvailable()) AcousticEchoCanceler.create(sesi) else null
        }.getOrNull()
        val redam = runCatching {
            if (NoiseSuppressor.isAvailable()) NoiseSuppressor.create(sesi) else null
        }.getOrNull()
        val agc = runCatching {
            if (AutomaticGainControl.isAvailable()) AutomaticGainControl.create(sesi) else null
        }.getOrNull()
        perekam = rekam
        rekamJalan = true
        Thread {
            try {
                gema?.enabled = true
                redam?.enabled = true
                agc?.enabled = true
                rekam.startRecording()
                val isi = ByteArray(potongByte)
                while (rekamJalan) {
                    val n = rekam.read(isi, 0, isi.size)
                    if (n <= 0) break
                    kirimKejadian(mapOf("jenis" to "potongan", "data" to isi.copyOf(n)))
                }
            } catch (e: Exception) {
                kirimKejadian(mapOf("jenis" to "galat", "pesan" to (e.message ?: "Rekaman gagal.")))
            } finally {
                rekamJalan = false
                runCatching { gema?.release() }
                runCatching { redam?.release() }
                runCatching { agc?.release() }
                runCatching { rekam.stop() }
                rekam.release()
                if (perekam === rekam) perekam = null
            }
        }.apply { isDaemon = true }.start()
        return true
    }

    private fun berhentiRekam() {
        rekamJalan = false
        // stop() membangunkan read() yang sedang menunggu.
        runCatching { perekam?.stop() }
    }

    // ── Putar suara pembicara lain ───────────────────────────────────────

    private inner class JalurPutar {
        // Antrean kecil (2 potongan): jaringan tersendat -> buang tertua.
        val antre = ArrayBlockingQueue<ByteArray>(2)

        @Volatile
        var jalan = true

        @Volatile
        var penguat = 1f

        @Volatile
        var trek: AudioTrack? = null
        var utas: Thread? = null
    }

    private fun putar(dari: String, data: ByteArray, penguat: Float) {
        val j = synchronized(jalur) {
            jalur.getOrPut(dari) {
                JalurPutar().also { baru ->
                    baru.utas = Thread { putarJalur(baru) }
                        .apply { isDaemon = true }
                        .also { it.start() }
                }
            }
        }
        j.penguat = penguat
        while (!j.antre.offer(data)) {
            j.antre.poll() // buang tertua agar tidak delay
        }
    }

    private fun putarJalur(j: JalurPutar) {
        val minBuf = AudioTrack.getMinBufferSize(
            LAJU, AudioFormat.CHANNEL_OUT_MONO, AudioFormat.ENCODING_PCM_16BIT,
        ).coerceAtLeast(LAJU * 2 * 160 / 1000)
        // Gagal membuat AudioTrack di thread ini akan mematikan aplikasi.
        val trek = runCatching {
            AudioTrack.Builder()
                .setAudioAttributes(
                    AudioAttributes.Builder()
                        // USAGE_MEDIA membuat suara teman menyatu jernih bersama
                        // video nobar tanpa mode telepon mono yang cempreng.
                        .setUsage(AudioAttributes.USAGE_MEDIA)
                        .setContentType(AudioAttributes.CONTENT_TYPE_SPEECH)
                        .build(),
                )
                .setAudioFormat(
                    AudioFormat.Builder()
                        .setSampleRate(LAJU)
                        .setEncoding(AudioFormat.ENCODING_PCM_16BIT)
                        .setChannelMask(AudioFormat.CHANNEL_OUT_MONO)
                        .build(),
                )
                .setBufferSizeInBytes(minBuf)
                .setTransferMode(AudioTrack.MODE_STREAM)
                .setPerformanceMode(AudioTrack.PERFORMANCE_MODE_LOW_LATENCY)
                .build()
        }.getOrNull() ?: return
        j.trek = trek
        try {
            var sedangMain = false
            while (j.jalan) {
                val potongan = if (sedangMain) {
                    j.antre.poll(450, TimeUnit.MILLISECONDS)
                } else {
                    j.antre.poll(5, TimeUnit.SECONDS)
                }
                if (potongan == null) {
                    if (sedangMain) {
                        // Pembicara berhenti: bersihkan buffer agar paket
                        // berikutnya masuk tanpa delay/glitch.
                        runCatching { trek.pause(); trek.flush() }
                        sedangMain = false
                    }
                    continue
                }
                if (!sedangMain) {
                    trek.play()
                    sedangMain = true
                }
                if (j.penguat != 1f) perkuat(potongan, j.penguat)
                trek.write(potongan, 0, potongan.size)
            }
        } catch (_: InterruptedException) {
            // Jalur ditutup saat keluar room / dibisukan.
        } finally {
            runCatching { trek.pause(); trek.flush() }
            trek.release()
            j.trek = null
        }
    }

    /** Naikkan volume PCM 16-bit di tempat, dipotong di batas. */
    private fun perkuat(isi: ByteArray, kali: Float) {
        var i = 0
        while (i < isi.size - 1) {
            val v = ((isi[i + 1].toInt() shl 8) or (isi[i].toInt() and 0xFF)).toShort()
            val h = (v * kali).toInt().coerceIn(-32768, 32767)
            isi[i] = h.toByte()
            isi[i + 1] = (h shr 8).toByte()
            i += 2
        }
    }

    private fun berhentiPutar(dari: String?) {
        val berhenti = synchronized(jalur) {
            if (dari == null) {
                jalur.values.toList().also { jalur.clear() }
            } else {
                listOfNotNull(jalur.remove(dari))
            }
        }
        berhenti.forEach { j ->
            j.jalan = false
            j.utas?.interrupt()
            runCatching { j.trek?.pause(); j.trek?.flush() }
        }
    }

    // ── Rute audio & layanan latar ───────────────────────────────────────

    private fun aturRuteAudio(micHidup: Boolean, keras: Boolean) {
        val am = activity.getSystemService(Context.AUDIO_SERVICE) as AudioManager
        if (micHidup) {
            // Mode komunikasi mengaktifkan AcousticEchoCanceler perangkat.
            am.mode = AudioManager.MODE_IN_COMMUNICATION
            if (Build.VERSION.SDK_INT >= 31) {
                val jenis = if (keras) {
                    AudioDeviceInfo.TYPE_BUILTIN_SPEAKER
                } else {
                    AudioDeviceInfo.TYPE_BUILTIN_EARPIECE
                }
                val headset = am.availableCommunicationDevices.firstOrNull {
                    it.type == AudioDeviceInfo.TYPE_WIRED_HEADSET ||
                        it.type == AudioDeviceInfo.TYPE_WIRED_HEADPHONES ||
                        it.type == AudioDeviceInfo.TYPE_BLUETOOTH_SCO ||
                        it.type == AudioDeviceInfo.TYPE_USB_HEADSET
                }
                val tujuan = headset.takeIf { !keras }
                    ?: am.availableCommunicationDevices.firstOrNull { it.type == jenis }
                tujuan?.let { am.setCommunicationDevice(it) }
            } else {
                @Suppress("DEPRECATION")
                am.isSpeakerphoneOn = keras
            }
        } else {
            if (Build.VERSION.SDK_INT >= 31) runCatching { am.clearCommunicationDevice() }
            am.mode = AudioManager.MODE_NORMAL
            @Suppress("DEPRECATION")
            am.isSpeakerphoneOn = false
        }
    }

    private fun mulaiLayanan(judul: String, teks: String) {
        // Jenis layanan "microphone" harus dinyalakan selagi aplikasi terlihat.
        val intent = Intent(activity, SuaraService::class.java)
            .putExtra(SuaraService.EXTRA_JUDUL, judul)
            .putExtra(SuaraService.EXTRA_TEKS, teks)
        runCatching { activity.startForegroundService(intent) }
    }

    private companion object {
        const val LAJU = 8_000
        const val KODE_IZIN_MIC = 7422
    }
}
