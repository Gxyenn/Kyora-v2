package com.kyora.app

import android.app.PictureInPictureParams
import android.content.Context
import android.content.Intent
import android.media.AudioManager
import android.net.Uri
import android.os.Build
import android.provider.Settings
import android.util.Rational
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import kotlin.math.roundToInt

class MainActivity : FlutterActivity() {
    private val channel = "kyora/system"

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channel)
            .setMethodCallHandler { call, result ->
                try {
                    when (call.method) {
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
                            am.setStreamVolume(AudioManager.STREAM_MUSIC, target, 0)
                            result.success(target.toDouble() / max)
                        }
                        "setKeepScreenOn" -> {
                            // Reader komik: layar tetap menyala selama membaca
                            // (setara keepScreenOn di ReaderScreen.kt).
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
                        "enterPip" -> {
                            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                                val params = PictureInPictureParams.Builder()
                                    .setAspectRatio(Rational(16, 9))
                                    .build()
                                result.success(enterPictureInPictureMode(params))
                            } else {
                                result.success(false)
                            }
                        }
                        else -> result.notImplemented()
                    }
                } catch (e: Exception) {
                    result.error("SYSTEM", e.message, null)
                }
            }
    }
}
