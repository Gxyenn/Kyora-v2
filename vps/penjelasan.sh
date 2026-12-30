# Penjelasan singkat tiap menu/fitur panel & pemasangan Kyora.
# Dipakai pilih() di panel.sh dan start.sh: baris penjelasan pilihan yang
# sedang disorot tampil di bawah menu, tombol ? membuka penjelasan penuh.
# Bahasa sederhana: ini buat apa, kapan dipakai, akibatnya.

penjelasan_item() { # penjelasan_item "label pilihan" -> satu-dua kalimat
  case "$1" in
    # ---- menu utama ----
    "Pengguna") echo "Kelola akun pengguna: cari pengguna, beri/cabut VIP, kirim Kyrstal, mute, blokir, dan admin. Dipakai saat ada laporan atau permintaan pengguna." ;;
    "VIP & Gift") echo "Kelola VIP dan hadiah: gift, pelanggan VIP, transaksi pembayaran, QRIS, dan limit. Dipakai untuk urusan pembayaran dan hadiah." ;;
    "Clan") echo "Kelola clan: statistik, anggota, kas, moderasi, ekonomi dan gacha. Dipakai saat ada masalah atau pengaturan clan." ;;
    "Aplikasi") echo "Pengaturan aplikasi untuk semua pengguna: mode perawatan, popup pengumuman, notifikasi, donasi, dan masukan." ;;
    "Server") echo "Kelola mesin server: status, perbarui backend, restart, log, domain/IP, dan diagnosa. Dipakai saat server bermasalah atau mau update." ;;
    "Database & Backup") echo "Backup data penting (lokal/Google Drive), restore, dan alat database (SQL, migrasi, media). Dipakai sebelum pindah server atau saat data bermasalah." ;;
    "Setelan"*) echo "Ubah isi .env (kunci dan pengaturan server). Setelah diubah backend dinyalakan ulang otomatis. Hati-hati: nilai salah bisa membuat fitur mati." ;;
    # ---- pengguna ----
    "Cari pengguna"*) echo "Cari akun dari nama/username/email/ID, lalu kelola akun itu (VIP, Kyrstal, mute, blokir, admin)." ;;
    "Blokir & mute") echo "Bungkam (mute) atau blokir pengguna yang melanggar, dan buka lagi bila sudah selesai. Mute = tidak bisa chat sementara; blokir = tidak bisa masuk." ;;
    "Admin") echo "Tambah atau cabut admin panel/aplikasi. Admin bisa mengelola pengguna dan konten, jadi hanya beri ke orang tepercaya." ;;
    "Beri VIP") echo "Aktifkan VIP untuk pengguna ini selama jumlah hari yang diisi. Langsung berlaku." ;;
    "Cabut VIP") echo "Hapus semua VIP pengguna ini sekarang juga. Akunnya kembali jadi pengguna biasa." ;;
    "Tambah hari VIP") echo "Perpanjang VIP pengguna ini. Hari baru ditambahkan ke sisa VIP yang ada." ;;
    "Kirim Kyrstal") echo "Kirim Kyrstal (mata uang aplikasi) ke pengguna ini. Saldonya langsung bertambah." ;;
    "Mute pengguna"|"Mute") echo "Bungkam pengguna: selama durasi mute ia tidak bisa mengirim chat/komentar. Akunnya tetap bisa masuk dan menonton." ;;
    "Daftar mute"*) echo "Lihat siapa saja yang sedang di-mute, dan buka mute-nya bila perlu." ;;
    "Blokir pengguna"|"Blokir") echo "Blokir akun: pengguna tidak bisa masuk/memakai aplikasi. Pakai untuk pelanggaran berat." ;;
    "Daftar blokir"*) echo "Lihat daftar akun terblokir, dan buka blokirnya bila perlu." ;;
    "Buka mute") echo "Cabut mute pengguna ini, ia bisa chat lagi sekarang." ;;
    "Buka blokir") echo "Cabut blokir pengguna ini, ia bisa masuk lagi." ;;
    "Jadikan admin") echo "Naikkan pengguna ini jadi admin. Ia bisa mengelola pengguna/konten, jadi pastikan tepercaya." ;;
    "Cabut admin") echo "Turunkan admin ini jadi pengguna biasa. Hak kelolanya hilang." ;;
    "Tambah admin") echo "Jadikan akun (sudah pernah login) sebagai admin dari email/ID-nya." ;;
    "Daftar admin"*) echo "Lihat semua admin dan cabut yang tidak diperlukan lagi." ;;
    "Menit"|"Jam"|"Hari") echo "Satuan durasi mute. Sesudah itu isi angkanya, mis. 30 menit atau 7 hari." ;;
    "Cari pengguna (nama / username)") echo "Cari penerima gift dari nama atau username-nya." ;;
    "Ketik ID publik langsung") echo "Kirim gift memakai ID publik pengguna (angka di profilnya), tanpa mencari nama." ;;
    # ---- VIP & gift ----
    "Gift") echo "Kirim hadiah: VIP/Kyrstal ke satu atau semua pengguna, atau giveaway di Chat Global." ;;
    "Satu pengguna") echo "Beri gift VIP ke satu pengguna tertentu." ;;
    "Semua pengguna") echo "Beri gift VIP ke semua pengguna sekaligus. Hati-hati, ini berlaku untuk semua akun." ;;
    "Giveaway Chat Global") echo "Buat kartu giveaway VIP di Chat Global; pengguna yang klaim dapat VIP. Biayanya diambil dari akun pemilik." ;;
    "Kyrstal") echo "Kirim Kyrstal ke pengguna lewat pencarian nama atau ID publik." ;;
    "Pelanggan VIP") echo "Daftar pengguna yang VIP-nya aktif; dari sini bisa tambah hari atau cabut VIP." ;;
    "Transaksi") echo "Pengajuan pembayaran VIP yang menunggu persetujuan, dan riwayat transaksi." ;;
    "Pengajuan"*) echo "Lihat pembayaran VIP yang menunggu: setujui untuk mengaktifkan VIP, atau tolak dengan alasan. Periksa bukti bayarnya dulu." ;;
    "Riwayat") echo "Lihat transaksi VIP lama (menunggu/berhasil/ditolak) dan hapus catatan yang tidak perlu." ;;
    "QRIS") echo "Atur QRIS pembayaran VIP (gambar/payload). Dipakai aplikasi saat pengguna membayar." ;;
    "Limit & reset"*) echo "Batas gift/klaim per hari dan jam resetnya. Angka di kanan adalah nilai sekarang; ubah hanya bila paham akibatnya." ;;
    "Hadiah naik level"*) echo "Hadiah Kyrstal/XP saat pengguna naik level. Angka di kanan adalah nilai sekarang." ;;
    "Setujui"*) echo "Setujui pembayaran ini: VIP pengguna langsung aktif." ;;
    "Tolak"*) echo "Tolak pembayaran ini dan simpan alasannya. VIP tidak aktif." ;;
    "Lihat bukti bayar") echo "Tampilkan foto bukti pembayaran untuk diperiksa sebelum menyetujui." ;;
    "Menunggu"|"Berhasil"|"Ditolak"|"Semua") echo "Saring riwayat transaksi berdasarkan statusnya." ;;
    # ---- clan ----
    "Statistik") echo "Angka ringkas clan: jumlah clan, anggota, dan aktivitas. Hanya membaca, tidak mengubah apa pun." ;;
    "Daftar & cari") echo "Lihat daftar clan dan cari clan tertentu." ;;
    "Detail & anggota") echo "Lihat isi clan: pemilik, anggota, level, dan kasnya." ;;
    "Riwayat kas") echo "Catatan uang/Kyrstal clan yang masuk dan keluar." ;;
    "Riwayat aktivitas") echo "Catatan kejadian di clan (anggota masuk/keluar, perubahan jabatan, dll)." ;;
    "Moderasi"*) echo "Tindakan untuk clan bermasalah: suspend (bekukan sementara), aktifkan lagi, hapus arsip, atau hapus permanen." ;;
    "Suspend") echo "Bekukan clan sementara: clan tidak bisa dipakai sampai diaktifkan lagi. Data tidak hilang." ;;
    "Aktifkan") echo "Aktifkan lagi clan yang di-suspend." ;;
    "Hapus arsip") echo "Hapus clan yang sudah diarsipkan/dibubarkan dari daftar. Tidak bisa dikembalikan." ;;
    "Hapus permanen") echo "Hapus clan selamanya beserta datanya. Tidak bisa dikembalikan, pakai hanya bila yakin." ;;
    "Bersihkan clan terhapus") echo "Bersihkan sisa data clan yang sudah dihapus agar database rapi." ;;
    "Ekonomi & gacha") echo "Pengaturan harga/hadiah clan dan katalog gacha clan." ;;
    "Katalog & statistik") echo "Lihat item gacha clan dan statistik pemakaiannya." ;;
    "Audit log") echo "Catatan siapa mengubah apa di clan, untuk menelusuri masalah." ;;
    # ---- aplikasi ----
    "Perawatan") echo "Mode perawatan: aplikasi ditutup sementara untuk pengguna biasa (mis. saat perbaikan besar). Developer/admin tetap bisa masuk." ;;
    "Nyalakan") echo "Nyalakan mode ini sekarang. Pengguna biasa akan melihat pemberitahuan perawatan." ;;
    "Matikan") echo "Matikan mode/popup ini. Aplikasi kembali normal untuk semua pengguna." ;;
    "Popup pengumuman") echo "Popup yang muncul saat aplikasi dibuka, untuk pengumuman penting ke semua pengguna." ;;
    "Buat popup baru") echo "Buat pengumuman baru yang tampil ke semua pengguna saat membuka aplikasi." ;;
    "Matikan popup") echo "Sembunyikan popup pengumuman yang sedang aktif." ;;
    "Notifikasi") echo "Kirim notifikasi push ke semua pengguna. Pakai seperlunya agar tidak mengganggu." ;;
    "Donasi") echo "Atur tautan/info donasi yang tampil di aplikasi." ;;
    "Masukan") echo "Baca masukan/feedback yang dikirim pengguna dari aplikasi." ;;
    # ---- server ----
    "Status") echo "Lihat keadaan server sekarang: layanan hidup/mati, CPU, memori, dan kesehatan backend. Hanya membaca." ;;
    "Perbarui backend") echo "Ambil kode terbaru dari GitHub lalu terapkan: pull, migrasi database, build ulang, nyalakan, cek sehat. Tanpa backup. Bila gagal, backend lama tetap jalan." ;;
    "Restart service") echo "Nyalakan ulang satu layanan (mis. backend) tanpa mematikan yang lain. Dipakai bila layanan macet. Pengguna terputus sesaat." ;;
    "Berhenti / mulai semua") echo "Matikan atau nyalakan semua layanan Kyora sekaligus. Data tidak dihapus, tapi aplikasi mati selama berhenti." ;;
    "Mulai semua") echo "Nyalakan semua layanan Kyora (database, backend, dll)." ;;
    "Berhenti semua"*) echo "Matikan semua layanan Kyora. Aplikasi tidak bisa dipakai sampai dinyalakan lagi; data tetap aman." ;;
    "Lihat log") echo "Lihat catatan kejadian/error layanan. Dipakai untuk mencari penyebab masalah." ;;
    "Domain / IP") echo "Ganti alamat server (domain HTTPS atau IP) dan cek DNS-nya." ;;
    "Ganti alamat") echo "Pindah alamat server ke domain/IP baru. Aplikasi harus diarahkan ke alamat baru sesudahnya." ;;
    "Cek DNS") echo "Periksa apakah domain sudah mengarah ke IP VPS ini. Syarat HTTPS bisa terbit." ;;
    "Diagnosa") echo "Pemeriksaan menyeluruh server dan petunjuk perbaikan bila ada yang tidak sehat. Hanya membaca." ;;
    # ---- database & backup ----
    "Backup") echo "Simpan data yang penting saja (bukan full) ke lokal atau Google Drive, dan restore bila perlu. Dipakai sebelum pindah server." ;;
    "Backup ke lokal") echo "Buat backup data penting dan simpan berkasnya di VPS ini (folder ~/backup). Unduh berkasnya bila mau disimpan di tempat lain." ;;
    "Login Google Drive") echo "Hubungkan Google Drive developer dari panel ini tanpa aplikasi: buka URL login di HP/browser, izinkan, lalu tempel kode/URL callback ke terminal. Sesudah terhubung, backup/restore Drive langsung bisa dari menu ini. Login dari aplikasi juga tetap bisa." ;;
    "Backup ke Google Drive") echo "Buat backup data penting lalu upload ke Google Drive developer (folder Kyora Backup). Harus sudah login Google Drive, dari menu Login Google Drive di panel ini atau dari aplikasi." ;;
    "Restore dari Google Drive"*|"Pasang + restore Google Drive"*) echo "Pasang server bersih dulu, lalu restore backup penting dari Google Drive. Login Google Drive dari menu Backup panel server (atau aplikasi Kyora) sesudah server jalan." ;;
    "Restore"*) echo "Kembalikan data dari backup. Data sekarang ditimpa isi backup (yang di luar backup tidak dihapus). Wajib ketik RESTORE." ;;
    "Dari lokal"*) echo "Restore dari berkas backup yang ada di VPS ini (~/backup)." ;;
    "Dari Google Drive") echo "Restore dari backup di Google Drive. Harus sudah login Google Drive, dari menu Login Google Drive di panel ini atau dari aplikasi." ;;
    "SQL") echo "Alat menjalankan perintah SQL langsung ke database. Berbahaya bila salah: bisa mengubah/menghapus data. Hanya untuk yang paham." ;;
    "Postgres") echo "Jalankan SQL ke database utama (akun, clan, VIP, dll)." ;;
    "sqld") echo "Jalankan SQL ke database chat/komentar (sqld/libSQL)." ;;
    "Berkas .sql") echo "Jalankan isi berkas .sql ke database, mis. untuk migrasi manual." ;;
    "psql interaktif") echo "Masuk ke konsol Postgres untuk mengetik SQL langsung. Ketik \\q untuk keluar." ;;
    "Migrasi & SQL baru") echo "Terapkan migrasi database terbaru dan SQL baru dari repo. Aman diulang; yang sudah jalan dilewati." ;;
    "Media") echo "Lihat/kelola media tersimpan (foto profil, background, dll) dan ukurannya." ;;
    "Ukuran tabel") echo "Lihat tabel database terbesar, untuk tahu apa yang membuat database membengkak." ;;
    "＋ Tambah variabel baru") echo "Tambah pengaturan baru ke .env. Isi nama dan nilainya; backend dinyalakan ulang." ;;
    "－ Hapus variabel") echo "Hapus satu pengaturan dari .env. Fitur yang memakainya bisa mati." ;;
    # ---- pemasangan (start.sh) ----
    "Pasang server baru"*|"Install bersih"*|"Database baru"*) echo "Mulai dari nol: database kosong, belum ada pengguna/clan. Pilih ini untuk server yang benar-benar baru." ;;
    "Pindah server"*|"Restore dari berkas lokal"*|"Pulihkan dari backup"*) echo "Pasang lalu isi data dari berkas backup di VPS ini (.zip/.dump/.sql.gz/.sql lama, atau .json.gz backup penting). Data lama kembali seperti semula." ;;
    "Sumber data"*) echo "Pilih isi awal server: baru (0 data), restore dari berkas lokal, atau restore dari Google Drive." ;;
    "Alamat"*) echo "Alamat yang dipakai aplikasi menghubungi server: IP VPS (http, cepat) atau domain sendiri (HTTPS, lebih aman dan rapi)." ;;
    "Pakai IP VPS"*) echo "Server diakses lewat IP VPS dengan http. Tanpa domain, langsung jalan." ;;
    "Pakai domain"*) echo "Server diakses lewat domainmu dengan HTTPS otomatis. Domain harus sudah mengarah ke IP VPS ini." ;;
    "Midtrans"*) echo "Kunci pembayaran Midtrans untuk VIP (QRIS). Wajib diisi agar pembayaran VIP jalan." ;;
    "Katalog API key"*) echo "Kunci API katalog anime. Tanpa ini daftar anime tidak muncul di aplikasi." ;;
    "Webhook DANA"*) echo "Rahasia webhook DANA untuk pembayaran. Kosongkan saja, dibuat otomatis." ;;
    "Firebase"*) echo "Firebase untuk notifikasi push ke HP pengguna. Tanpa ini notifikasi push mati, fitur lain tetap jalan." ;;
    "Dari berkas JSON"*) echo "Ambil pengaturan Firebase dari berkas JSON service account yang diunduh dari Firebase Console." ;;
    "Isi manual") echo "Ketik sendiri nilai Firebase satu per satu." ;;
    "Kosongkan") echo "Hapus isian ini. Fitur terkait mati sampai diisi lagi." ;;
    "Email Developer"*) echo "Email akun developer utama (pemilik). Akunnya harus sudah pernah login di aplikasi." ;;
    "Email admin"*) echo "Email admin bawaan. Admin bisa mengelola pengguna dan konten." ;;
    "▶ MULAI PASANG") echo "Mulai memasang server dengan isian di atas: database, backend, migrasi, lalu cek sehat. Aman diulang bila terputus." ;;
    "GoPay"*) echo "QRIS diproses lewat GoPay. Samakan dengan yang aktif di dashboard Midtrans." ;;
    "ShopeePay"*) echo "QRIS diproses lewat ShopeePay (airpay shopee). Samakan dengan yang aktif di dashboard Midtrans." ;;
    "↻ Pindai ulang"*) echo "Cari lagi berkas backup di folder VPS ini, mis. sesudah selesai upload lewat scp/SFTP." ;;
    "Cara upload backup"*) echo "Tampilkan perintah scp siap salin untuk meng-upload berkas backup ke VPS ini." ;;
    "Ketik lokasi berkas"*) echo "Tulis sendiri lokasi berkas backup di VPS ini, mis. /home/user/backup/kyora-backup.zip." ;;
    *) echo "Pilih dengan Enter untuk membuka. Tekan q untuk kembali tanpa mengubah apa pun." ;;
  esac
}

penjelasan_menu() { # penjelasan_menu "judul menu"
  case "$1" in
    KYORA\ PANEL*) echo "Menu utama panel server. Semua pengelolaan Kyora ada di sini; tekan ? di pilihan mana pun untuk penjelasan." ;;
    Pengguna) echo "Semua urusan akun pengguna ada di menu ini." ;;
    "VIP & Gift") echo "Semua urusan VIP, gift, dan pembayaran ada di menu ini." ;;
    Clan) echo "Semua urusan clan ada di menu ini." ;;
    Aplikasi) echo "Pengaturan yang dirasakan semua pengguna aplikasi." ;;
    Server) echo "Urusan mesin server: update, restart, log, alamat, diagnosa." ;;
    "Database & Backup") echo "Backup/restore data penting dan alat database." ;;
    Backup*) echo "Backup hanya yang penting saja, bukan full. Login Google Drive bisa dari menu ini, lalu backup ke lokal/Google Drive dan restore." ;;
    Restore*) echo "Kembalikan data dari backup lokal atau Google Drive. Wajib ketik RESTORE sebagai konfirmasi." ;;
    SQL) echo "Jalankan SQL langsung. Berbahaya bila salah, hanya untuk yang paham." ;;
    Setelan*) echo "Isi .env server. Mengubah nilai akan menyalakan ulang backend." ;;
    *PASANG\ SERVER*|*PEMASANGAN*) echo "Formulir pemasangan server. Isi yang perlu, sumber data bisa baru atau restore, lalu mulai pasang." ;;
    "Sumber data awal") echo "Tentukan isi awal server sebelum dipasang." ;;
    *) echo "" ;;
  esac
}
