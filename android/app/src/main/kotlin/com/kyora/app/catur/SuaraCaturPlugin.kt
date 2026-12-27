package com.kyora.app.catur

import android.content.Context
import android.media.AudioAttributes
import android.media.SoundPool
import android.util.Base64
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.io.File

/**
 * Suara papan catur untuk Flutter, cermin persis `SuaraCatur`
 * (PapanCaturScreen.kt) Kyora Kotlin: SoundPool maks 2 aliran,
 * USAGE_GAME + CONTENT_TYPE_SONIFICATION, bunyi yang sama
 * (jalan/makan/skak/selesai). Berkas wav disimpan sebagai teks base64 di
 * `assets/catur_suara/catur_*.b64` (repo hanya menerima teks) dan
 * didecode ke cacheDir saat pool pertama dibuat, lalu dimuat lewat
 * `SoundPool.load(path)`. Pool dibuat malas saat bunyi pertama dan
 * dilepas lewat metode `lepas` saat layar duel ditutup.
 */
object SuaraCaturPlugin {
    private var pool: SoundPool? = null
    private var jalan = 0
    private var makan = 0
    private var skak = 0
    private var selesai = 0

    fun register(messenger: BinaryMessenger, context: Context) {
        MethodChannel(messenger, "kyora/catur-suara").setMethodCallHandler { call, result ->
            try {
                when (call.method) {
                    "jalan" -> putar(context, suara(context, "jalan"))
                    "makan" -> putar(context, suara(context, "makan"))
                    "skak" -> putar(context, suara(context, "skak"))
                    "selesai" -> putar(context, suara(context, "selesai"))
                    "lepas" -> lepas()
                    else -> {
                        result.notImplemented()
                        return@setMethodCallHandler
                    }
                }
                result.success(null)
            } catch (e: Exception) {
                result.error("SUARA_CATUR", e.message, null)
            }
        }
    }

    private fun pool(context: Context): SoundPool = pool ?: SoundPool.Builder()
        .setMaxStreams(2)
        .setAudioAttributes(
            AudioAttributes.Builder()
                .setUsage(AudioAttributes.USAGE_GAME)
                .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                .build(),
        )
        .build()
        .also { baru ->
            pool = baru
            jalan = muat(baru, context, "catur_jalan")
            makan = muat(baru, context, "catur_makan")
            skak = muat(baru, context, "catur_skak")
            selesai = muat(baru, context, "catur_selesai")
        }

    /**
     * Decode `assets/catur_suara/<nama>.b64` ke cacheDir lalu muat ke pool.
     * Gagal decode/tulis = id 0, bunyi diam saja (tidak melempar).
     */
    private fun muat(pool: SoundPool, context: Context, nama: String): Int = try {
        val teks = context.assets.open("catur_suara/$nama.b64")
            .bufferedReader().use { it.readText() }
        val dir = File(context.cacheDir, "catur_suara").apply { mkdirs() }
        val berkas = File(dir, "$nama.wav")
        berkas.writeBytes(Base64.decode(teks, Base64.DEFAULT))
        pool.load(berkas.absolutePath, 1)
    } catch (e: Exception) {
        0
    }

    private fun suara(context: Context, nama: String): Int {
        pool(context)
        return when (nama) {
            "jalan" -> jalan
            "makan" -> makan
            "skak" -> skak
            else -> selesai
        }
    }

    private fun putar(context: Context, id: Int): Int =
        pool(context).play(id, 1f, 1f, 1, 0, 1f)

    private fun lepas() {
        pool?.release()
        pool = null
    }
}
