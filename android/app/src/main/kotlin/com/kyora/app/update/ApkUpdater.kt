package com.kyora.app.update

import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.core.content.FileProvider
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.io.File

/**
 * Sisi native pembaruan APK in-app — port `update/ApkUpdater.kt` Kotlin.
 *
 * Unduhannya sendiri dikerjakan Dart (`lib/core/apk_updater.dart`, berkas
 * mendarat di `filesDir/update/`); yang harus native hanya tiga hal ini:
 * cek izin "sumber tidak dikenal", membuka layar izinnya di Setelan, dan
 * menyerahkan berkas ke pemasang paket Android lewat [FileProvider].
 *
 * Dialog izin pemasangan milik sistem dan tidak bisa dilewati aplikasi
 * mana pun — pengguna tetap menekan "Pasang" di dialog itu.
 */
object ApkUpdater {

    private const val CHANNEL = "kyora/updater"

    fun register(messenger: BinaryMessenger, context: Context) {
        MethodChannel(messenger, CHANNEL).setMethodCallHandler { call, result ->
            try {
                when (call.method) {
                    "canInstall" -> result.success(canInstall(context))
                    "openInstallPermission" ->
                        result.success(openInstallPermission(context))
                    "install" -> {
                        val path = call.argument<String>("path") ?: ""
                        install(context, File(path))
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            } catch (e: Exception) {
                result.error("INSTALL", e.message, null)
            }
        }
    }

    /** Apakah Android mengizinkan Kyora memasang APK (izin "sumber tidak dikenal"). */
    fun canInstall(context: Context): Boolean =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            context.packageManager.canRequestPackageInstalls()
        } else {
            true
        }

    /** Buka layar Setelan → izin pemasangan untuk Kyora. */
    fun openInstallPermission(context: Context): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return true
        val izin = Intent(
            Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
            Uri.parse("package:${context.packageName}"),
        ).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        return try {
            context.startActivity(izin)
            true
        } catch (e: ActivityNotFoundException) {
            // ROM tertentu tidak menyediakan layar per-aplikasi itu; jatuhkan
            // ke halaman detail aplikasi, izinnya ada di sana juga.
            try {
                context.startActivity(
                    Intent(
                        Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                        Uri.parse("package:${context.packageName}"),
                    ).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
                )
                true
            } catch (e2: Exception) {
                false
            }
        }
    }

    /**
     * Serahkan berkas APK ke pemasang bawaan Android.
     *
     * Dipakai [FileProvider] karena Android 7+ melarang `file://` lintas
     * aplikasi. Hanya berkas di `filesDir/update/` yang boleh diserahkan —
     * persis folder yang dibuka `res/xml/kyora_paths.xml`.
     */
    fun install(context: Context, file: File) {
        val dir = File(context.filesDir, "update").canonicalFile
        val berkas = file.canonicalFile
        require(berkas.parentFile == dir && berkas.name.endsWith(".apk")) {
            "Berkas APK tidak valid"
        }
        require(berkas.isFile && berkas.length() > 0) {
            "Berkas APK tidak ditemukan — coba unduh lagi"
        }
        val uri = FileProvider.getUriForFile(context, "${context.packageName}.files", berkas)
        val intent = Intent(Intent.ACTION_VIEW).apply {
            setDataAndType(uri, "application/vnd.android.package-archive")
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_ACTIVITY_NEW_TASK)
        }
        context.startActivity(intent)
    }
}
