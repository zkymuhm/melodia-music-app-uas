# Melodia — Pemutar Musik Bergaya Apple Music (Versi UAS)

Aplikasi mobile berbasis **Flutter** yang menyajikan musik secara dinamis dari
beberapa API publik, dengan antarmuka bergaya Apple Music: latar aurora yang
bergerak dan permukaan kaca buram (*glassmorphism*).

Dibuat untuk memenuhi tugas **UAS Praktikum Pemrograman Mobile**, sebagai
kelanjutan aplikasi UTS.

| | |
|---|---|
| Nama | Arzaki Muhamad Fadil |
| NIM | 240605110168 |
| Kampus | Teknik Informatika, UIN Maulana Malik Ibrahim Malang |
| Repo versi UTS | https://github.com/zkymuhm/melodia-music-app |

## Deskripsi Singkat

Musik arus utama kini terkunci di balik layanan berlangganan berbayar,
sementara banyak musisi independen kesulitan memperoleh pendengar. Melodia
menjembatani keduanya dalam satu aplikasi:

- **Katalog populer** dari iTunes/Apple Music untuk menelusuri lagu melalui
  pratinjau 30 detik.
- **Karya musisi independen** dari Audius yang dapat diputar **secara utuh**,
  legal, dan tanpa biaya langganan.

Pada versi UAS, Melodia berkembang dari penjelajah lagu menjadi pemutar musik
lengkap: antrean, notifikasi media, pemutaran di latar belakang, playlist,
lirik tersinkron, rekomendasi, dan **data musik berdasarkan lokasi pengguna**.

## Perubahan dari UTS ke UAS

### Halaman baru

| Halaman | Isi |
|---|---|
| **Sedang Diputar** | Pemutar layar penuh: sampul, slider posisi, acak/ulang, antrean, info lagu, timer tidur. Latar mengikuti warna sampul. |
| **Di Sekitarmu** | Membaca lokasi GPS, menampilkan kota dan negara pengguna, **Top 25 lagu di negara tersebut**, dan **musisi indie dari daerah yang sama**. |
| **Playlist** | Tab baru: Lagu Favorit dan playlist buatan pengguna. |
| **Isi Playlist** | Putar/acak, geser untuk menghapus lagu, ubah nama, hapus playlist. |
| **Lirik** | Lirik tersinkron per kata (format LRC), baris aktif digulir otomatis, ketuk baris untuk melompat, penyetel waktu ±0,25 detik. |
| **Artis** | Profil artis bergaya Apple Music: foto, Lagu Teratas, Album, dan Tentang. |

Halaman Detail lagu dari UTS **dihapus**: mengetuk lagu kini langsung memutar
lagu dan membuka halaman Sedang Diputar.

### Fitur baru

- **Data berbasis lokasi** — GPS → nama kota/negara → tangga lagu negara itu
  dan musisi indie lokal. Bila izin ditolak, lokasi diperkirakan dari jaringan.
- **Antrean lagu** — lagu berikutnya diputar otomatis; mode acak dan ulang.
- **Notifikasi media dan pemutaran di latar belakang** — kontrol musik di
  notifikasi dan layar kunci; musik tetap berjalan saat aplikasi ditutup.
- **Timer tidur** — musik berhenti otomatis setelah 15/30/45/60 menit.
- **Playlist** dan **Terakhir Diputar** (20 lagu terakhir).
- **Pilihan Hari Ini** — rekomendasi dari penyanyi yang paling sering diputar,
  berganti setiap hari; lagu populer untuk pengguna baru.
- **Rekomendasi sesuai jam** — Acoustic di pagi hari, Pop siang, R&B/Soul sore,
  Jazz malam, Lo-Fi larut malam.
- **Filter genre dan periode** pada tab Indie.
- **Latar bergerak** yang bisa dimatikan di halaman Akun.
- **Ikon aplikasi** dan ikon notifikasi sendiri.

## API yang Digunakan

Semua API bersifat publik dan **tidak memakai API key**.

| API | Dipakai untuk |
|---|---|
| iTunes Search & Lookup API | Katalog lagu, pratinjau 30 detik, data artis dan album |
| Apple Marketing Tools RSS | Tangga lagu terpopuler per negara (halaman Di Sekitarmu) |
| Audius API | Lagu indie yang dapat diputar penuh, profil musisi, lokasi musisi |
| BigDataCloud Reverse Geocoding | Mengubah koordinat GPS menjadi nama kota dan negara |
| LRCLIB | Lirik bertimestamp untuk lirik tersinkron |
| lyrics.ovh | Cadangan lirik teks biasa |

Contoh permintaan:

```
https://itunes.apple.com/search?term={kata_kunci}&entity=song&limit=30&country=ID
https://rss.marketingtools.apple.com/api/v2/{kode_negara}/music/most-played/25/songs.json
https://discoveryprovider.audius.co/v1/tracks/trending?app_name=MELODIA&genre=Lo-Fi&time=allTime
https://api.bigdatacloud.net/data/reverse-geocode-client?latitude={lat}&longitude={lon}&localityLanguage=id
https://lrclib.net/api/get?track_name={judul}&artist_name={artis}&duration={detik}
```

## Cara Kerja Fitur Lokasi

1. Aplikasi meminta izin lokasi, lalu membaca koordinat dengan `geolocator`
   (akurasi rendah sudah cukup untuk mengetahui kota).
2. Koordinat dikirim ke BigDataCloud untuk mendapatkan nama kota, provinsi,
   dan kode negara.
3. Kode negara dipakai untuk mengambil tangga lagu Apple Music negara itu,
   lalu detail dan pratinjau tiap lagu diambil sekaligus lewat iTunes Lookup.
4. 100 lagu terpopuler di Audius disaring berdasarkan kolom lokasi profil
   musisinya, sehingga muncul musisi indie dari kota/provinsi pengguna
   (atau dari negara yang sama bila tidak ada).
5. Lokasi terakhir disimpan, sehingga kartu "Populer di {kota}" di beranda
   langsung menampilkan nama kota.

## Teknologi dan Package

| Package | Versi | Fungsi |
|---|---|---|
| `http` | ^1.6.0 | Permintaan HTTP ke semua API |
| `just_audio` | ^0.9.46 | Pemutar audio dan antrean |
| `just_audio_background` | 0.0.1-beta.15 | Notifikasi media dan pemutaran latar |
| `shared_preferences` | ^2.5.3 | Favorit, playlist, riwayat, pengaturan, lokasi terakhir |
| `geolocator` | ^13.0.1 | Izin dan koordinat GPS |
| `flutter_launcher_icons` (dev) | ^0.14.4 | Membuat ikon aplikasi |

Dikembangkan dengan **Flutter 3.24.5** dan **Dart 3.5.4**. Beberapa versi
package dikunci (`just_audio_background`, `geolocator_android`) karena versi
yang lebih baru membutuhkan Flutter yang lebih baru.

## Struktur Project

```
lib/
├── main.dart                       # Titik masuk + inisialisasi notifikasi media
├── theme/app_theme.dart            # Palet warna dan gaya teks
├── models/
│   ├── song.dart                   # Model lagu (fromItunes, fromAudius, fromSimpan)
│   ├── playlist.dart               # Model playlist
│   └── artis.dart                  # Model profil artis dan album
├── services/
│   ├── player_controller.dart      # Pemutar global: antrean, notifikasi, timer
│   ├── music_api_service.dart      # iTunes Search
│   ├── audius_api_service.dart     # Audius (trending, cari, lagu dari lokasi)
│   ├── lokasi_service.dart         # GPS + nama tempat (BigDataCloud)
│   ├── tangga_lagu_service.dart    # Tangga lagu per negara (Apple RSS + Lookup)
│   ├── artis_service.dart          # Data artis dan album
│   ├── lirik_service.dart          # Lirik LRCLIB/lyrics.ovh + pembaca LRC
│   ├── rekomendasi_service.dart    # Pilihan Hari Ini
│   ├── riwayat_service.dart        # Terakhir Diputar
│   ├── playlist_service.dart       # Playlist pengguna
│   ├── favorite_service.dart       # Lagu favorit
│   ├── pengaturan_service.dart     # Pengaturan latar bergerak
│   └── api_exception.dart          # Pesan kesalahan berbahasa Indonesia
├── pages/
│   ├── root_page.dart              # Kerangka 5 tab + mini player
│   ├── dashboard_page.dart         # Beranda dan rekomendasi
│   ├── indie_page.dart             # Musik indie + filter genre/periode
│   ├── search_page.dart            # Pencarian
│   ├── playlist_page.dart          # Daftar playlist
│   ├── playlist_detail_page.dart   # Isi playlist
│   ├── account_page.dart           # Akun dan pengaturan
│   ├── now_playing_page.dart       # Sedang Diputar
│   ├── lirik_page.dart             # Lirik tersinkron
│   ├── artis_page.dart             # Profil artis
│   └── sekitar_page.dart           # Di Sekitarmu (berbasis lokasi)
└── widgets/
    ├── glass.dart                  # GlassPanel + AuroraBackground
    ├── latar_sampul.dart           # Latar dari warna sampul
    ├── mini_player.dart            # Bar pemutar di bawah layar
    ├── playlist_sheet.dart         # Lembar "Tambah ke Playlist"
    ├── album_card.dart             # Kartu sampul
    ├── song_tile.dart              # Baris daftar lagu
    └── state_views.dart            # Tampilan memuat, gagal, kosong
```

## Izin Android

| Izin | Alasan |
|---|---|
| `INTERNET` | Mengambil data dari API |
| `WAKE_LOCK`, `FOREGROUND_SERVICE`, `FOREGROUND_SERVICE_MEDIA_PLAYBACK` | Musik tetap berjalan di latar belakang |
| `ACCESS_COARSE_LOCATION`, `ACCESS_FINE_LOCATION` | Halaman Di Sekitarmu |

## Langkah Menjalankan Aplikasi

1. Pastikan Flutter SDK 3.24.5 sudah terpasang:
   ```bash
   flutter doctor
   ```
2. Unduh kode sumber:
   ```bash
   git clone https://github.com/zkymuhm/melodia-music-app-uas.git
   cd melodia-music-app-uas
   ```
3. Pasang dependency:
   ```bash
   flutter pub get
   ```
4. Jalankan di HP Android (USB debugging aktif):
   ```bash
   flutter run
   ```
5. Membuat APK:
   ```bash
   flutter build apk --release
   ```
   Hasilnya ada di `build/app/outputs/flutter-apk/app-release.apk`.

Aplikasi membutuhkan koneksi internet. Untuk halaman Di Sekitarmu, izinkan
akses lokasi saat diminta.
