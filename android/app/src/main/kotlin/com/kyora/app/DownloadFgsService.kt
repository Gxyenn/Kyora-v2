package com.kyora.app

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.graphics.Color
import android.graphics.drawable.Icon
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import io.flutter.plugin.common.MethodChannel

/**
 * Jembatan service -> Dart untuk tombol notifikasi (Jeda/Batal).
 * Channel dipasang MainActivity pada engine yang di-cache, jadi tetap
 * hidup walau Activity ditutup dari recents selama proses ditahan FGS.
 */
object DownloadFgsBridge {
    @Volatile
    var channel: MethodChannel? = null

    /** Ketukan notifikasi sebelum Dart siap (cold start) tidak hilang. */
    @Volatile
    var bukaUnduhanTertunda: Boolean = false

    fun kirim(metode: String) {
        val ch = channel ?: return
        Handler(Looper.getMainLooper()).post {
            runCatching { ch.invokeMethod(metode, null) }
        }
    }
}

/**
 * Layanan latar depan unduhan Kyora — port `DownloadService.kt` Kotlin.
 *
 * Sama seperti Kotlin, layanan ini hanya lapisan tampilan + penahan
 * proses: pekerjaan unduhannya dikerjakan Dart (DownloadManager) di
 * proses yang sama, sehingga angka di notifikasi sama persis dengan
 * halaman Unduhan. Satu notifikasi ringkasan untuk semuanya, dengan
 * tombol Jeda dan Batal; selesai/gagal diganti pemberitahuan singkat
 * yang hilang saat diketuk.
 *
 * Hanya API framework (tanpa androidx) supaya tidak bergantung pada
 * dependensi transitif plugin. minSdk 26: Notification.Builder dengan
 * channel dan Notification.Action.Builder sudah tersedia.
 */
class DownloadFgsService : Service() {

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onCreate() {
        super.onCreate()
        buatChannel()
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        when (intent?.action) {
            AKSI_JEDA -> {
                DownloadFgsBridge.kirim("jedaSemua")
                hentikan()
                return START_NOT_STICKY
            }
            AKSI_BATAL -> {
                DownloadFgsBridge.kirim("batalSemua")
                hentikan()
                return START_NOT_STICKY
            }
            AKSI_SELESAI -> {
                // Wajib foreground dulu (dimulai via startForegroundService),
                // lalu notifikasi akhir dilepas dari status foreground.
                naikkanKeForeground(
                    bangunSelesai(
                        intent.getStringExtra(EXTRA_JUDUL) ?: "Unduhan selesai",
                        intent.getStringExtra(EXTRA_TEKS) ?: "",
                        intent.getBooleanExtra(EXTRA_GAGAL, false),
                    ),
                )
                hentikan(lepasNotifikasi = false)
                return START_NOT_STICKY
            }
            AKSI_BERHENTI -> {
                hentikan()
                return START_NOT_STICKY
            }
            else -> {
                if (intent == null && DownloadFgsBridge.channel == null) {
                    // Proses sempat dibunuh sistem dan layanan dihidupkan
                    // ulang tanpa Dart: tidak ada yang mengunduh, jangan
                    // tinggalkan notifikasi menggantung. Antrean ditandai
                    // dijeda saat aplikasi dibuka lagi.
                    stopSelf()
                    return START_NOT_STICKY
                }
                // Android mewajibkan status foreground dalam hitungan detik.
                naikkanKeForeground(
                    bangunProgres(
                        intent?.getStringExtra(EXTRA_JUDUL) ?: "Menyiapkan unduhan…",
                        intent?.getStringExtra(EXTRA_TEKS) ?: "Menyiapkan unduhan…",
                        intent?.getIntExtra(EXTRA_PROGRES, -1) ?: -1,
                    ),
                )
                return START_STICKY
            }
        }
    }

    private fun hentikan(lepasNotifikasi: Boolean = true) {
        runCatching {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
                stopForeground(
                    if (lepasNotifikasi) {
                        STOP_FOREGROUND_REMOVE
                    } else {
                        STOP_FOREGROUND_DETACH
                    },
                )
            } else {
                @Suppress("DEPRECATION")
                stopForeground(lepasNotifikasi)
            }
        }
        stopSelf()
    }

    /* ------------------------------------------------------------------ notifikasi ---- */

    private fun bangunProgres(judul: String, teks: String, progres: Int): Notification {
        val adaProgres = progres in 1..100
        return Notification.Builder(this, CHANNEL)
            .setSmallIcon(android.R.drawable.stat_sys_download)
            .setColor(ACCENT)
            .setContentTitle(judul)
            .setContentText(teks)
            .setContentIntent(bukaAplikasi())
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .setProgress(if (adaProgres) 100 else 0, if (adaProgres) progres else 0, !adaProgres)
            .addAction(aksi(android.R.drawable.ic_media_pause, "Jeda", AKSI_JEDA, REQ_JEDA))
            .addAction(
                aksi(
                    android.R.drawable.ic_menu_close_clear_cancel,
                    "Batal",
                    AKSI_BATAL,
                    REQ_BATAL,
                ),
            )
            .build()
    }

    private fun bangunSelesai(judul: String, teks: String, gagal: Boolean): Notification =
        Notification.Builder(this, CHANNEL)
            .setSmallIcon(
                if (gagal) {
                    android.R.drawable.stat_notify_error
                } else {
                    android.R.drawable.stat_sys_download_done
                },
            )
            .setColor(ACCENT)
            .setContentTitle(judul)
            .setContentText(teks)
            .setContentIntent(bukaAplikasi())
            .setAutoCancel(true)
            .build()

    private fun aksi(ikon: Int, label: String, action: String, req: Int): Notification.Action =
        Notification.Action.Builder(
            Icon.createWithResource(this, ikon),
            label,
            PendingIntent.getService(
                this,
                req,
                Intent(this, DownloadFgsService::class.java).setAction(action),
                PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
            ),
        ).build()

    /** Mengetuk notifikasi membuka Kyora di halaman Unduhan. */
    private fun bukaAplikasi(): PendingIntent = PendingIntent.getActivity(
        this,
        REQ_APP,
        Intent(this, MainActivity::class.java)
            .setFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP)
            .putExtra(EXTRA_BUKA_UNDUHAN, true),
        PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
    )

    private fun naikkanKeForeground(n: Notification) {
        runCatching {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                // Tipe dataSync wajib dinyatakan di Android 14+ (dan izin
                // FOREGROUND_SERVICE_DATA_SYNC di manifest).
                startForeground(ID_UNDUHAN, n, ServiceInfo.FOREGROUND_SERVICE_TYPE_DATA_SYNC)
            } else {
                startForeground(ID_UNDUHAN, n)
            }
        }
    }

    private fun buatChannel() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val nm = getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager ?: return
        if (nm.getNotificationChannel(CHANNEL) != null) return
        val ch = NotificationChannel(CHANNEL, "Unduhan", NotificationManager.IMPORTANCE_LOW).apply {
            description = "Progres unduhan episode untuk ditonton tanpa internet"
            setShowBadge(false)
        }
        nm.createNotificationChannel(ch)
    }

    companion object {
        const val CHANNEL = "kyora_unduhan"
        const val ID_UNDUHAN = 4401
        const val EXTRA_BUKA_UNDUHAN = "kyora_buka_unduhan"

        private const val AKSI_BATAL = "com.kyora.app.BATAL_UNDUHAN"
        private const val AKSI_JEDA = "com.kyora.app.JEDA_UNDUHAN"
        private const val AKSI_SELESAI = "com.kyora.app.SELESAI_UNDUHAN"
        private const val AKSI_BERHENTI = "com.kyora.app.BERHENTI_UNDUHAN"
        private const val EXTRA_JUDUL = "judul"
        private const val EXTRA_TEKS = "teks"
        private const val EXTRA_PROGRES = "progres"
        private const val EXTRA_GAGAL = "gagal"
        private const val REQ_BATAL = 4402
        private const val REQ_APP = 4403
        private const val REQ_JEDA = 4404
        private val ACCENT = Color.parseColor("#3B82F6")

        /** Tampilkan/perbarui notifikasi progres (menyalakan FGS bila belum). */
        fun perbarui(context: Context, judul: String, teks: String, progres: Int) {
            mulai(
                context,
                Intent(context, DownloadFgsService::class.java)
                    .putExtra(EXTRA_JUDUL, judul)
                    .putExtra(EXTRA_TEKS, teks)
                    .putExtra(EXTRA_PROGRES, progres),
            )
        }

        /** Notifikasi akhir selesai/gagal, lalu FGS berhenti. */
        fun selesai(context: Context, judul: String, teks: String, gagal: Boolean) {
            mulai(
                context,
                Intent(context, DownloadFgsService::class.java)
                    .setAction(AKSI_SELESAI)
                    .putExtra(EXTRA_JUDUL, judul)
                    .putExtra(EXTRA_TEKS, teks)
                    .putExtra(EXTRA_GAGAL, gagal),
            )
        }

        fun berhenti(context: Context) {
            // stopService aman dari latar belakang (startService tidak);
            // notifikasi foreground ikut hilang bersama layanannya.
            runCatching {
                context.stopService(Intent(context, DownloadFgsService::class.java))
            }
        }

        private fun mulai(context: Context, intent: Intent) {
            runCatching {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                    context.startForegroundService(intent)
                } else {
                    context.startService(intent)
                }
            }
        }
    }
}
