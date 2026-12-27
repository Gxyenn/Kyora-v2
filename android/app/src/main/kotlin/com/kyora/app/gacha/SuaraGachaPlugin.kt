package com.kyora.app.gacha

import android.content.Context
import android.media.AudioAttributes
import android.media.SoundPool
import android.util.Base64
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.io.File

/**
 * Efek suara gacha untuk Flutter, cermin persis `SuaraGacha.kt` Kyora Kotlin:
 * SoundPool maks 4 aliran, USAGE_GAME + CONTENT_TYPE_SONIFICATION, bunyi yang
 * sama. Berkas wav disimpan sebagai teks base64 di
 * `assets/gacha_suara/gacha_*.b64` (repo hanya menerima teks) dan didecode ke
 * cacheDir saat pool pertama dibuat, lalu dimuat lewat `SoundPool.load(path)`.
 * Pool dibuat malas saat bunyi pertama dan dilepas lewat metode `lepas` saat
 * layar gacha ditutup.
 */
object SuaraGachaPlugin {
    private var pool: SoundPool? = null
    private var isi = 0
    private var ledak = 0
    private var buka = 0
    private var epik = 0
    private var legendaris = 0
    private var angin = 0
    private var aliranIsi = 0
    private var aliranAngin = 0

    fun register(messenger: BinaryMessenger, context: Context) {
        MethodChannel(messenger, "kyora/gacha-suara").setMethodCallHandler { call, result ->
            try {
                when (call.method) {
                    "mulaiIsi" -> aliranIsi = putar(context, suara(context, "isi"))
                    "hentikanIsi" -> pool?.stop(aliranIsi)
                    "ledakan" -> putar(context, suara(context, "ledak"))
                    "kartu" -> putar(context, suara(context, "buka"))
                    "kartuEpik" -> putar(context, suara(context, "epik"))
                    "kartuLegendaris" -> putar(context, suara(context, "legendaris"))
                    "mulaiAngin" -> {
                        pool?.stop(aliranAngin)
                        aliranAngin = pool(context).play(suara(context, "angin"), 0.3f, 0.3f, 2, -1, 1f)
                    }
                    "hentikanAngin" -> pool?.stop(aliranAngin)
                    "lepas" -> lepas()
                    else -> {
                        result.notImplemented()
                        return@setMethodCallHandler
                    }
                }
                result.success(null)
            } catch (e: Exception) {
                result.error("SUARA_GACHA", e.message, null)
            }
        }
    }

    private fun pool(context: Context): SoundPool = pool ?: SoundPool.Builder()
        .setMaxStreams(4)
        .setAudioAttributes(
            AudioAttributes.Builder()
                .setUsage(AudioAttributes.USAGE_GAME)
                .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                .build(),
        )
        .build()
        .also { baru ->
            pool = baru
            isi = muat(baru, context, "gacha_isi")
            ledak = muat(baru, context, "gacha_ledak")
            buka = muat(baru, context, "gacha_buka")
            epik = muat(baru, context, "gacha_epik")
            legendaris = muat(baru, context, "gacha_legendaris")
            angin = muat(baru, context, "gacha_angin")
        }

    /**
     * Decode `assets/gacha_suara/<nama>.b64` ke cacheDir lalu muat ke pool.
     * Gagal decode/tulis = id 0, bunyi diam saja (tidak melempar).
     */
    private fun muat(pool: SoundPool, context: Context, nama: String): Int = try {
        val teks = context.assets.open("gacha_suara/$nama.b64")
            .bufferedReader().use { it.readText() }
        val dir = File(context.cacheDir, "gacha_suara").apply { mkdirs() }
        val berkas = File(dir, "$nama.wav")
        berkas.writeBytes(Base64.decode(teks, Base64.DEFAULT))
        pool.load(berkas.absolutePath, 1)
    } catch (e: Exception) {
        0
    }

    private fun suara(context: Context, nama: String): Int {
        pool(context)
        return when (nama) {
            "isi" -> isi
            "ledak" -> ledak
            "buka" -> buka
            "epik" -> epik
            "legendaris" -> legendaris
            else -> angin
        }
    }

    private fun putar(context: Context, id: Int): Int =
        pool(context).play(id, 1f, 1f, 1, 0, 1f)

    private fun lepas() {
        pool?.release()
        pool = null
        aliranIsi = 0
        aliranAngin = 0
    }
}
