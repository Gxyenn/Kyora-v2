package com.kyora.app.suara

import android.Manifest
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Intent
import android.content.pm.PackageManager
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.IBinder
import android.os.PowerManager
import com.kyora.app.MainActivity
import com.kyora.app.R

/**
 * Layanan latar depan supaya obrolan suara Kyroom tetap jalan di luar
 * aplikasi (port `KyroomService.kt`).
 *
 * Jenis `microphone` hanya dipakai bila izin RECORD_AUDIO sudah diberikan
 * (wajib di Android 14+) dan layanan dinyalakan selagi aplikasi terlihat;
 * bila sistem menolak jenis itu, layanan tetap jalan sebagai
 * `mediaPlayback` saja supaya sesi tidak mati.
 */
class SuaraService : Service() {
    private var kunci: PowerManager.WakeLock? = null

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        getSystemService(NotificationManager::class.java)
            .createNotificationChannel(
                NotificationChannel(SALURAN, "Kyroom", NotificationManager.IMPORTANCE_LOW),
            )
        val buka = PendingIntent.getActivity(
            this, 0,
            Intent(this, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP),
            PendingIntent.FLAG_IMMUTABLE,
        )
        val keluar = PendingIntent.getService(
            this, 1,
            Intent(this, SuaraService::class.java).setAction(AKSI_KELUAR),
            PendingIntent.FLAG_IMMUTABLE,
        )
        val notif = Notification.Builder(this, SALURAN)
            .setSmallIcon(R.drawable.ic_stat_kyora)
            .setContentTitle(intent?.getStringExtra(EXTRA_JUDUL) ?: "Kyroom")
            .setContentText(intent?.getStringExtra(EXTRA_TEKS) ?: "Obrolan suara sedang berjalan")
            .setContentIntent(buka)
            .setOngoing(true)
            .addAction(0, "Keluar", keluar)
            .build()

        var jenis = 0
        if (Build.VERSION.SDK_INT >= 29) {
            jenis = ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PLAYBACK
        }
        val bolehMic = Build.VERSION.SDK_INT >= 30 &&
            checkSelfPermission(Manifest.permission.RECORD_AUDIO) ==
            PackageManager.PERMISSION_GRANTED
        if (bolehMic) {
            jenis = jenis or ServiceInfo.FOREGROUND_SERVICE_TYPE_MICROPHONE
        }
        val jalan = runCatching {
            if (Build.VERSION.SDK_INT >= 29) {
                startForeground(ID, notif, jenis)
            } else {
                startForeground(ID, notif)
            }
        }.isSuccess || (bolehMic && runCatching {
            // Android 14+ menolak jenis microphone dari latar belakang:
            // turunkan ke mediaPlayback saja, jangan matikan sesi.
            startForeground(ID, notif, ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PLAYBACK)
        }.isSuccess)
        if (!jalan) {
            stopSelf()
            return START_NOT_STICKY
        }

        if (kunci?.isHeld != true) {
            kunci = (getSystemService(POWER_SERVICE) as PowerManager)
                .newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "kyora:kyroom")
                .apply { acquire(6 * 60 * 60 * 1000L) }
        }
        // startForeground selalu dipanggil dulu, baru berhenti bila diminta keluar.
        if (intent?.action == AKSI_KELUAR) {
            onKeluar?.invoke()
            stopSelf()
        }
        return START_NOT_STICKY
    }

    /** Aplikasi digeser dari daftar aplikasi terbaru: room ikut ditutup. */
    override fun onTaskRemoved(rootIntent: Intent?) {
        onKeluar?.invoke()
        stopSelf()
        super.onTaskRemoved(rootIntent)
    }

    override fun onDestroy() {
        kunci?.takeIf { it.isHeld }?.release()
        kunci = null
        super.onDestroy()
    }

    companion object {
        const val EXTRA_JUDUL = "judul"
        const val EXTRA_TEKS = "teks"
        private const val SALURAN = "kyora_kyroom"
        private const val AKSI_KELUAR = "com.kyora.app.KYROOM_KELUAR"
        private const val ID = 7421

        /** Diisi [SuaraPlugin]: tombol Keluar notifikasi / tugas digeser. */
        @Volatile
        var onKeluar: (() -> Unit)? = null
    }
}
