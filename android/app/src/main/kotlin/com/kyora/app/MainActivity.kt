package com.kyora.app

import android.app.PendingIntent
import android.app.PictureInPictureParams
import android.app.RemoteAction
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.ContentValues
import android.content.pm.PackageManager
import android.content.res.Configuration
import android.graphics.BitmapFactory
import android.os.Environment
import android.os.PowerManager
import android.provider.MediaStore
import android.graphics.drawable.Icon
import android.media.AudioManager
import android.net.Uri
import android.os.Build
import android.provider.Settings
import android.util.Rational
import android.view.WindowManager
import com.kyora.app.catur.SuaraCaturPlugin
import com.kyora.app.gacha.SuaraGachaPlugin
import com.kyora.app.suara.SuaraPlugin
import com.kyora.app.update.ApkUpdater
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.FlutterEngineCache
import io.flutter.plugin.common.MethodChannel
import kotlin.math.roundToInt

class MainActivity : FlutterActivity() {
    /**
     * Engine di-cache dan tidak dihancurkan bersama Activity: unduhan
     * Dart harus tetap jalan saat aplikasi ditutup/digeser dari recents
     * selama prosesnya ditahan foreground service unduhan.
     */
    override fun provideFlutterEngine(context: Context): FlutterEngine? {
        val cache = FlutterEngineCache.getInstance()
        return cache.get(ENGINE_ID) ?: FlutterEngine(context).also {
            cache.put(ENGINE_ID, it)
        }
    }

    override fun shouldDestroyEngineWithHost(): Boolean = false

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        teruskanBukaUnduhan(intent)
    }

    private fun teruskanBukaUnduhan(intent: Intent?) {
        if (intent?.getBooleanExtra(DownloadFgsService.EXTRA_BUKA_UNDUHAN, false) == true) {
            DownloadFgsBridge.bukaUnduhanTertunda = true
            DownloadFgsBridge.kirim("bukaUnduhan")
        }
    }

    private val channelName = "kyora/system"
    private var channel: MethodChannel? = null

    // Keadaan PiP terakhir dari Dart (layar Watch). [pipAutoEnter] bersenjata
    // hanya selagi pengguna nonton: Android 12+ lewat setAutoEnterEnabled,
    // di bawahnya lewat onUserLeaveHint.
    private var pipAutoEnter = false
    private var pipIsPlaying = false
    private var pipHasNext = false
    private var pipHasPrev = false
    private var pipAspectWidth = 16
    private var pipAspectHeight = 9
    private var pipReceiverRegistered = false
    private var suaraPlugin: SuaraPlugin? = null

    // True selagi Kyora sendiri membuka halaman lain (pemilih foto,
    // bagikan, tautan): bukan "keluar aplikasi" untuk sesi Kyroom.
    private var bukaHalamanLain = false

    private val pipReceiver = object : BroadcastReceiver() {
        override fun onReceive(context: Context?, intent: Intent?) {
            val aksi = when (intent?.action) {
                PIP_ACTION_PLAY_PAUSE -> "playPause"
                PIP_ACTION_NEXT -> "next"
                PIP_ACTION_PREV -> "prev"
                else -> return
            }
            channel?.invokeMethod("pipAction", aksi)
        }
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        if (suaraPlugin?.onRequestPermissionsResult(requestCode, grantResults) == true) return
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // Pembaruan APK in-app: izin + FileProvider + intent pemasang.
        ApkUpdater.register(flutterEngine.dartExecutor.binaryMessenger, this)
        // Efek suara gacha (SoundPool, cermin SuaraGacha Kotlin).
        SuaraGachaPlugin.register(flutterEngine.dartExecutor.binaryMessenger, this)
        // Suara papan catur (SoundPool, cermin SuaraCatur Kotlin).
        SuaraCaturPlugin.register(flutterEngine.dartExecutor.binaryMessenger, this)
        // Suara PCM Kyroom/catur: capture/playback/efek/FGS mikrofon native.
        suaraPlugin = SuaraPlugin(this).also { it.daftar(flutterEngine) }
        // Kanal unduhan: Dart -> FGS notifikasi progres; tombol
        // Jeda/Batal notifikasi -> Dart lewat DownloadFgsBridge.
        val unduhan = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "kyora/downloads",
        )
        DownloadFgsBridge.channel = unduhan
        unduhan.setMethodCallHandler { call, result ->
            try {
                when (call.method) {
                    "perbarui" -> {
                        DownloadFgsService.perbarui(
                            this,
                            call.argument<String>("judul") ?: "Mengunduh…",
                            call.argument<String>("teks") ?: "",
                            call.argument<Int>("progres") ?: -1,
                        )
                        result.success(null)
                    }
                    "selesai" -> {
                        DownloadFgsService.selesai(
                            this,
                            call.argument<String>("judul") ?: "Unduhan selesai",
                            call.argument<String>("teks") ?: "",
                            call.argument<Boolean>("gagal") ?: false,
                        )
                        result.success(null)
                    }
                    "ambilBukaUnduhan" -> {
                        val tertunda = DownloadFgsBridge.bukaUnduhanTertunda
                        DownloadFgsBridge.bukaUnduhanTertunda = false
                        result.success(tertunda)
                    }
                    "berhenti" -> {
                        DownloadFgsService.berhenti(this)
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            } catch (e: Exception) {
                result.error("UNDUHAN", e.message, null)
            }
        }
        teruskanBukaUnduhan(intent)
        val methodChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            channelName,
        )
        channel = methodChannel
        registerPipReceiver()
        methodChannel.setMethodCallHandler { call, result ->
            try {
                when (call.method) {
                    "putarFilm" -> {
                        val url = call.argument<String>("url").orEmpty()
                        if (!url.startsWith("https://")) {
                            result.error("url", "Tautan tidak valid", null)
                        } else {
                            startActivity(
                                Intent(this, FilmPlayerActivity::class.java)
                                    .putExtra("url", url)
                                    .putExtra("referer", call.argument<String>("referer"))
                                    .putExtra("judul", call.argument<String>("judul")),
                            )
                            result.success(null)
                        }
                    }
                    "getAndroidId" -> {
                        // Id fisik perangkat untuk registrasi token push
                        // (server mengganti token lama perangkat yang sama).
                        result.success(
                            Settings.Secure.getString(
                                contentResolver,
                                Settings.Secure.ANDROID_ID,
                            ) ?: "",
                        )
                    }
                    "getBrightness" -> {
                        val value = window.attributes.screenBrightness
                        result.success(if (value < 0f) 0.5 else value.toDouble())
                    }
                    "setBrightness" -> {
                        val value = (call.argument<Double>("value") ?: 0.5)
                            .coerceIn(0.02, 1.0).toFloat()
                        val lp = window.attributes
                        lp.screenBrightness = value
                        window.attributes = lp
                        result.success(null)
                    }
                    "resetBrightness" -> {
                        val lp = window.attributes
                        if (lp.screenBrightness != WindowManager.LayoutParams.BRIGHTNESS_OVERRIDE_NONE) {
                            lp.screenBrightness = WindowManager.LayoutParams.BRIGHTNESS_OVERRIDE_NONE
                            window.attributes = lp
                        }
                        result.success(null)
                    }
                    "getVolume" -> {
                        val am = getSystemService(Context.AUDIO_SERVICE) as AudioManager
                        val max = am.getStreamMaxVolume(AudioManager.STREAM_MUSIC).coerceAtLeast(1)
                        result.success(am.getStreamVolume(AudioManager.STREAM_MUSIC).toDouble() / max)
                    }
                    "setVolume" -> {
                        val value = (call.argument<Double>("value") ?: 1.0)
                            .coerceIn(0.0, 1.0)
                        val am = getSystemService(Context.AUDIO_SERVICE) as AudioManager
                        val max = am.getStreamMaxVolume(AudioManager.STREAM_MUSIC).coerceAtLeast(1)
                        val target = (value * max).roundToInt().coerceIn(0, max)
                        // FLAG_SHOW_UI: HUD volume sistem tampil, sama seperti
                        // tombol fisik dan gestur volume Kotlin.
                        am.setStreamVolume(
                            AudioManager.STREAM_MUSIC,
                            target,
                            AudioManager.FLAG_SHOW_UI,
                        )
                        result.success(target.toDouble() / max)
                    }
                    "setKeepScreenOn" -> {
                        // Reader komik & pemutar Watch: layar tetap menyala
                        // selama membaca/menonton (setara keepScreenOn Kotlin).
                        if (call.argument<Boolean>("value") == true) {
                            window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                        } else {
                            window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                        }
                        result.success(null)
                    }
                    "openUrl" -> {
                        val url = call.argument<String>("url") ?: ""
                        if (url.startsWith("http://") || url.startsWith("https://")) {
                            startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(url)))
                            result.success(true)
                        } else {
                            result.success(false)
                        }
                    }
                    "openVideoExternal" -> {
                        // Fallback PiP Kotlin: serahkan video ke aplikasi
                        // pemutar lain lewat "Putar di aplikasi lain".
                        val url = call.argument<String>("url") ?: ""
                        if (url.isBlank()) {
                            result.success(false)
                        } else {
                            try {
                                val intent = Intent(Intent.ACTION_VIEW).apply {
                                    setDataAndType(Uri.parse(url), "video/*")
                                }
                                startActivity(
                                    Intent.createChooser(intent, "Putar di aplikasi lain"),
                                )
                                result.success(true)
                            } catch (_: Exception) {
                                result.success(false)
                            }
                        }
                    }
                    "simpanGambarGaleri" -> {
                        // Simpan QRIS Premium ke galeri (Pictures/Kyora),
                        // paritas simpanQrisKeGaleri Kotlin: Android 10+
                        // MediaStore tanpa izin; 8-9 insertImage.
                        val bytes = call.argument<ByteArray>("bytes")
                        val nama = call.argument<String>("nama") ?: "Kyora-QRIS"
                        result.success(
                            bytes != null && simpanGambarGaleri(bytes, nama),
                        )
                    }
                    "isPipSupported" -> result.success(pipSupported())
                    "isInPip" -> result.success(
                        Build.VERSION.SDK_INT >= Build.VERSION_CODES.O &&
                            isInPictureInPictureMode,
                    )
                    "setPipState" -> {
                        pipAutoEnter = call.argument<Boolean>("autoEnter") == true
                        updatePipPlaybackState(call)
                        refreshPipParams()
                        result.success(null)
                    }
                    "enterPip" -> {
                        updatePipPlaybackState(call)
                        result.success(enterPipNow())
                    }
                    else -> result.notImplemented()
                }
            } catch (e: Exception) {
                result.error("SYSTEM", e.message, null)
            }
        }
    }

    @Deprecated("Deprecated in Java")
    override fun startActivityForResult(intent: Intent, requestCode: Int, options: android.os.Bundle?) {
        bukaHalamanLain = true
        @Suppress("DEPRECATION")
        super.startActivityForResult(intent, requestCode, options)
    }

    private fun kirimVisibilitas(terlihat: Boolean) {
        val layarHidup = getSystemService(PowerManager::class.java)?.isInteractive == true
        channel?.invokeMethod(
            "appVisibility",
            mapOf(
                "visible" to terlihat,
                "screenInteractive" to layarHidup,
                "inPip" to (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O && isInPictureInPictureMode),
                "ownPage" to bukaHalamanLain,
                "changingConfigurations" to isChangingConfigurations,
            ),
        )
    }

    override fun onStart() {
        super.onStart()
        kirimVisibilitas(true)
        bukaHalamanLain = false
    }

    override fun onStop() {
        super.onStop()
        // Di PiP jendela video masih terlihat; Dart memutuskan dari
        // screenInteractive/ownPage apakah ini keluar aplikasi,
        // layar mati, atau halaman lain dari Kyora sendiri.
        kirimVisibilitas(false)
    }

    override fun onDestroy() {
        if (pipReceiverRegistered) {
            runCatching { unregisterReceiver(pipReceiver) }
            pipReceiverRegistered = false
        }
        channel = null
        super.onDestroy()
    }

    private fun simpanGambarGaleri(bytes: ByteArray, nama: String): Boolean =
        runCatching {
            val bitmap = BitmapFactory.decodeByteArray(bytes, 0, bytes.size)
                ?: return@runCatching false
            if (Build.VERSION.SDK_INT >= 29) {
                val nilai = ContentValues().apply {
                    put(MediaStore.Images.Media.DISPLAY_NAME, "$nama.png")
                    put(MediaStore.Images.Media.MIME_TYPE, "image/png")
                    put(
                        MediaStore.Images.Media.RELATIVE_PATH,
                        "${Environment.DIRECTORY_PICTURES}/Kyora",
                    )
                    put(MediaStore.Images.Media.IS_PENDING, 1)
                }
                val resolver = contentResolver
                val uri = resolver.insert(
                    MediaStore.Images.Media.EXTERNAL_CONTENT_URI,
                    nilai,
                ) ?: return@runCatching false
                val tertulis = resolver.openOutputStream(uri)?.use {
                    bitmap.compress(android.graphics.Bitmap.CompressFormat.PNG, 100, it)
                } ?: false
                nilai.clear()
                nilai.put(MediaStore.Images.Media.IS_PENDING, 0)
                resolver.update(uri, nilai, null, null)
                tertulis
            } else {
                @Suppress("DEPRECATION")
                MediaStore.Images.Media.insertImage(
                    contentResolver,
                    bitmap,
                    nama,
                    "QRIS Kyora Premium",
                ) != null
            }
        }.getOrDefault(false)

    private fun registerPipReceiver() {
        if (pipReceiverRegistered) return
        val filter = IntentFilter().apply {
            addAction(PIP_ACTION_PLAY_PAUSE)
            addAction(PIP_ACTION_NEXT)
            addAction(PIP_ACTION_PREV)
        }
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                registerReceiver(pipReceiver, filter, Context.RECEIVER_NOT_EXPORTED)
            } else {
                @Suppress("UnspecifiedRegisterReceiverFlag")
                registerReceiver(pipReceiver, filter)
            }
            pipReceiverRegistered = true
        } catch (_: Exception) {
            pipReceiverRegistered = false
        }
    }

    /** Picture-in-picture dimatikan. */
    private fun pipSupported(): Boolean = false

    private fun updatePipPlaybackState(call: io.flutter.plugin.common.MethodCall) {
        pipIsPlaying = call.argument<Boolean>("isPlaying") == true
        pipHasNext = call.argument<Boolean>("hasNext") == true
        pipHasPrev = call.argument<Boolean>("hasPrev") == true
        pipAspectWidth = (call.argument<Int>("aspectWidth") ?: 16).coerceAtLeast(1)
        pipAspectHeight = (call.argument<Int>("aspectHeight") ?: 9).coerceAtLeast(1)
    }

    /** Rasio aspek dijepit ke rentang yang diterima Android (1:2,39..2,39:1). */
    private fun pipAspectRatio(): Rational {
        val rasio = pipAspectWidth.toDouble() / pipAspectHeight.toDouble()
        return when {
            rasio > 2.39 -> Rational(239, 100)
            rasio < 1.0 / 2.39 -> Rational(100, 239)
            else -> Rational(pipAspectWidth, pipAspectHeight)
        }
    }

    private fun pipAction(action: String, iconRes: Int, title: String): RemoteAction {
        val intent = Intent(action).setPackage(packageName)
        val flags = PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        val pending = PendingIntent.getBroadcast(this, action.hashCode(), intent, flags)
        val icon = Icon.createWithResource(this, iconRes)
        return RemoteAction(icon, title, title, pending)
    }

    private fun buildPipParams(withActions: Boolean): PictureInPictureParams {
        val builder = PictureInPictureParams.Builder()
            .setAspectRatio(pipAspectRatio())
        if (withActions) {
            // Panel PiP: sebelumnya (bila ada) - putar/jeda - berikutnya
            // (bila ada). Ikon putar/jeda mengikuti keadaan terakhir.
            val actions = mutableListOf<RemoteAction>()
            if (pipHasPrev) {
                actions.add(
                    pipAction(
                        PIP_ACTION_PREV,
                        android.R.drawable.ic_media_previous,
                        "Sebelumnya",
                    ),
                )
            }
            actions.add(
                if (pipIsPlaying) {
                    pipAction(PIP_ACTION_PLAY_PAUSE, android.R.drawable.ic_media_pause, "Jeda")
                } else {
                    pipAction(PIP_ACTION_PLAY_PAUSE, android.R.drawable.ic_media_play, "Putar")
                },
            )
            if (pipHasNext) {
                actions.add(
                    pipAction(PIP_ACTION_NEXT, android.R.drawable.ic_media_next, "Berikutnya"),
                )
            }
            builder.setActions(actions)
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            // Android 12+: ubah ukuran mulus + masuk popup otomatis saat
            // aplikasi ditinggalkan (mis. Home) selagi auto-enter bersenjata.
            builder.setSeamlessResizeEnabled(true)
            builder.setAutoEnterEnabled(pipAutoEnter)
        }
        return builder.build()
    }

    /**
     * Daftarkan parameter PiP terbaru ke sistem: memperbarui panel saat
     * sudah di dalam PiP (ikon putar/jeda, episode berikut) dan
     * persenjataan auto-enter Android 12+ saat belum masuk.
     */
    private fun refreshPipParams() {
        if (!pipSupported()) return
        runCatching { setPictureInPictureParams(buildPipParams(withActions = true)) }
    }

    private fun enterPipNow(): Boolean {
        if (!pipSupported()) return false
        // Coba dengan aksi kustom dulu; kalau sistem menolaknya, jatuh ke
        // popup polos supaya fiturnya tetap jalan (persis Kotlin).
        var entered = try {
            enterPictureInPictureMode(buildPipParams(withActions = true))
        } catch (_: Exception) {
            false
        }
        if (!entered) {
            entered = try {
                enterPictureInPictureMode(buildPipParams(withActions = false))
            } catch (_: Exception) {
                false
            }
        }
        return entered
    }

    /**
     * Pengguna meninggalkan aplikasi (Home/Recents). Di Android 12+ sistem
     * sendiri yang masuk PiP lewat setAutoEnterEnabled; di bawahnya kita
     * masuk manual di sini. Dart diberi tahu lebih dulu supaya lifecycle
     * tidak menjeda video yang sedang masuk popup.
     */
    override fun onUserLeaveHint() {
        super.onUserLeaveHint()
        if (!pipAutoEnter || !pipSupported() || isInPictureInPictureMode) return
        channel?.invokeMethod("pipWillEnter", null)
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S) {
            enterPipNow()
        }
    }

    override fun onPictureInPictureModeChanged(
        isInPictureInPictureMode: Boolean,
        newConfig: Configuration,
    ) {
        super.onPictureInPictureModeChanged(isInPictureInPictureMode, newConfig)
        if (isInPictureInPictureMode) {
            // Pastikan panel membawa aksi + rasio terbaru.
            refreshPipParams()
        }
        channel?.invokeMethod("pipModeChanged", isInPictureInPictureMode)
    }

    private companion object {
        const val PIP_ACTION_PLAY_PAUSE = "com.kyora.app.pip.PLAY_PAUSE"
        const val PIP_ACTION_NEXT = "com.kyora.app.pip.NEXT"
        const val PIP_ACTION_PREV = "com.kyora.app.pip.PREV"
    }
}

private const val ENGINE_ID = "kyora_main"
