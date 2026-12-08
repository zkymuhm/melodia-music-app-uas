import 'package:flutter/material.dart';

import '../models/song.dart';
import '../services/audius_api_service.dart';
import '../services/lokasi_service.dart';
import '../services/tangga_lagu_service.dart';
import '../theme/app_theme.dart';
import '../widgets/album_card.dart';
import '../widgets/glass.dart';
import '../widgets/mini_player.dart';
import '../widgets/song_tile.dart';
import '../widgets/state_views.dart';
import 'now_playing_page.dart';

/// Data halaman setelah lokasi diketahui. Tangga lagu dan lagu indie
/// dimuat bersamaan, masing-masing dengan FutureBuilder sendiri, agar
/// kegagalan salah satunya tidak menyembunyikan yang lain.
class _DataSekitar {
  final LokasiPengguna lokasi;
  final LokasiException? masalahGps;
  final Future<TanggaLagu> tangga;
  final Future<({List<Song> lagu, String tempat})> indie;

  const _DataSekitar(this.lokasi, this.masalahGps, this.tangga, this.indie);
}

/// Halaman "Di Sekitarmu": data musik berdasarkan lokasi pengguna.
///
/// 1. Lokasi dibaca dari GPS lalu diubah menjadi nama kota dan negara.
/// 2. Tangga lagu Apple Music dari negara tersebut ditampilkan.
/// 3. Lagu dari musisi indie Audius yang berasal dari kota, provinsi, atau
///    negara yang sama ditampilkan sebagai "Musisi Indie dari ...".
class SekitarPage extends StatefulWidget {
  const SekitarPage({super.key});

  @override
  State<SekitarPage> createState() => _SekitarPageState();
}

class _SekitarPageState extends State<SekitarPage>
    with WidgetsBindingObserver {
  final LokasiService _lokasi = LokasiService();
  final TanggaLaguService _tangga = TanggaLaguService();
  final AudiusApiService _audius = AudiusApiService();

  late Future<_DataSekitar> _future;

  /// true setelah pengguna diarahkan ke Pengaturan HP, agar lokasi dimuat
  /// ulang otomatis saat ia kembali ke aplikasi.
  bool _menungguPengaturan = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _future = _muat();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _menungguPengaturan) {
      _menungguPengaturan = false;
      _muatUlang();
    }
  }

  Future<_DataSekitar> _muat() async {
    final lokasi = await _lokasi.deteksi();
    return _DataSekitar(
      lokasi,
      _lokasi.masalahGps,
      _tangga.populerDiNegara(lokasi.kodeNegara),
      _indieDari(lokasi),
    );
  }

  /// Mencari musisi dari kota/provinsi lebih dulu; bila tidak ada, cukup
  /// dari negara yang sama.
  Future<({List<Song> lagu, String tempat})> _indieDari(
    LokasiPengguna lokasi,
  ) async {
    final inggris = lokasi.namaInggris;
    final kotaInggris = inggris.isNotEmpty ? inggris[0] : '';
    final wilayahInggris = inggris.length > 1 ? inggris[1] : '';
    final negaraInggris = inggris.length > 2 ? inggris[2] : '';

    final dekat = await _audius.laguDariLokasi(
      [lokasi.kota, lokasi.wilayah, kotaInggris, wilayahInggris],
    );
    if (dekat.isNotEmpty) {
      return (
        lagu: dekat,
        tempat: lokasi.kota.isNotEmpty ? lokasi.kota : lokasi.wilayah,
      );
    }
    final senegara = await _audius.laguDariLokasi(
      [lokasi.negara, negaraInggris],
    );
    return (lagu: senegara, tempat: lokasi.negara);
  }

  void _muatUlang() {
    setState(() {
      _future = _muat();
    });
  }

  /// Dipanggil dari tombol "Pakai GPS". Bila izin ditolak permanen atau
  /// GPS mati, pengguna diarahkan ke Pengaturan; selain itu dialog izin
  /// cukup dimunculkan lagi dengan memuat ulang.
  Future<void> _aktifkanGps(LokasiException? masalah) async {
    if (masalah?.izinPermanen ?? false) {
      _menungguPengaturan = true;
      await LokasiService.bukaPengaturanIzin();
      return;
    }
    if (masalah?.gpsMati ?? false) {
      _menungguPengaturan = true;
      await LokasiService.bukaPengaturanGps();
      return;
    }
    _muatUlang();
  }

  void _putar(Song lagu, List<Song> antrean) {
    NowPlayingPage.putar(context, lagu, antrean: antrean);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        title: const Text('Di Sekitarmu'),
        actions: [
          IconButton(
            tooltip: 'Perbarui lokasi',
            onPressed: _muatUlang,
            icon: const Icon(Icons.my_location_rounded),
          ),
        ],
      ),
      bottomNavigationBar: const MiniPlayer(),
      body: Stack(
        children: [
          const AuroraBackground(),
          SafeArea(
            child: FutureBuilder<_DataSekitar>(
              future: _future,
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const LoadingView(pesan: 'Mencari lokasimu...');
                }
                if (snapshot.hasError) {
                  return ErrorView(
                    pesan: snapshot.error.toString(),
                    onCobaLagi: _muatUlang,
                  );
                }
                return _isi(context, snapshot.data!);
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _isi(BuildContext context, _DataSekitar data) {
    final teks = Theme.of(context).textTheme;

    return RefreshIndicator(
      onRefresh: () async => _muatUlang(),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(0, 8, 0, 24),
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: _KartuLokasi(
              lokasi: data.lokasi,
              masalahGps: data.masalahGps,
              onPakaiGps: () => _aktifkanGps(data.masalahGps),
            ),
          ),
          const SizedBox(height: 26),

          // Bagian 1: tangga lagu negara pengguna.
          FutureBuilder<TanggaLagu>(
            future: data.tangga,
            builder: (context, snap) {
              if (snap.connectionState == ConnectionState.waiting) {
                return const _Memuat();
              }
              if (snap.hasError) {
                return _Keterangan(
                  ikon: Icons.wifi_off_rounded,
                  teks: snap.error.toString(),
                );
              }
              final tangga = snap.data!;
              final cadangan = tangga.kodeNegara != data.lokasi.kodeNegara;
              final daftar = tangga.lagu;

              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 4),
                    child: Text(
                      'APPLE MUSIC · PRATINJAU 30 DETIK',
                      style: teks.bodySmall?.copyWith(
                        color: AppTheme.aksen,
                        fontWeight: FontWeight.w600,
                        letterSpacing: 0.6,
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 0, 12, 4),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            cadangan
                                ? 'Top ${daftar.length} di Indonesia'
                                : 'Top ${daftar.length} di ${data.lokasi.negara}',
                            style: teks.titleLarge,
                          ),
                        ),
                        if (daftar.isNotEmpty)
                          IconButton(
                            tooltip: 'Putar semua',
                            onPressed: () => _putar(daftar.first, daftar),
                            icon: const Icon(Icons.play_circle_fill_rounded,
                                size: 34, color: AppTheme.aksen),
                          ),
                      ],
                    ),
                  ),
                  if (cadangan)
                    const _Keterangan(
                      ikon: Icons.info_outline_rounded,
                      teks: 'Apple Music belum menyediakan tangga lagu untuk '
                          'negaramu, jadi ditampilkan tangga lagu Indonesia.',
                    ),
                  ...List.generate(daftar.length, (i) {
                    return SongTile(
                      lagu: daftar[i],
                      nomor: i + 1,
                      onTap: () => _putar(daftar[i], daftar),
                    );
                  }),
                ],
              );
            },
          ),
          const SizedBox(height: 26),

          // Bagian 2: musisi indie dari daerah pengguna.
          FutureBuilder<({List<Song> lagu, String tempat})>(
            future: data.indie,
            builder: (context, snap) {
              if (snap.connectionState == ConnectionState.waiting) {
                return const _Memuat();
              }
              final hasil = snap.data;
              final tempat = hasil?.tempat ?? data.lokasi.negara;

              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 4),
                    child: Text(
                      'AUDIUS · LAGU PENUH',
                      style: teks.bodySmall?.copyWith(
                        color: AppTheme.aksen,
                        fontWeight: FontWeight.w600,
                        letterSpacing: 0.6,
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                    child: Text('Musisi Indie dari $tempat',
                        style: teks.titleLarge),
                  ),
                  if (snap.hasError)
                    const _Keterangan(
                      ikon: Icons.wifi_off_rounded,
                      teks: 'Lagu indie gagal dimuat. Tarik ke bawah untuk '
                          'mencoba lagi.',
                    )
                  else if (hasil == null || hasil.lagu.isEmpty)
                    _Keterangan(
                      ikon: Icons.travel_explore_rounded,
                      teks: 'Belum ada musisi dari $tempat di tangga lagu '
                          'Audius saat ini.',
                    )
                  else
                    SizedBox(
                      height: 188,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        padding: const EdgeInsets.symmetric(horizontal: 20),
                        itemCount: hasil.lagu.length,
                        separatorBuilder: (_, __) => const SizedBox(width: 12),
                        itemBuilder: (context, i) => AlbumCard(
                          lagu: hasil.lagu[i],
                          onTap: () => _putar(hasil.lagu[i], hasil.lagu),
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

/// Kartu di atas halaman: nama tempat dan asal datanya (GPS atau jaringan).
class _KartuLokasi extends StatelessWidget {
  final LokasiPengguna lokasi;
  final LokasiException? masalahGps;
  final VoidCallback onPakaiGps;

  const _KartuLokasi({
    required this.lokasi,
    required this.masalahGps,
    required this.onPakaiGps,
  });

  @override
  Widget build(BuildContext context) {
    final teks = Theme.of(context).textTheme;
    final koordinat = '${lokasi.latitude.toStringAsFixed(3)}, '
        '${lokasi.longitude.toStringAsFixed(3)}';

    return GlassPanel(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: AppTheme.aksen.withOpacity(0.18),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.location_on_rounded,
                    color: AppTheme.aksen),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Lokasimu', style: teks.bodySmall),
                    const SizedBox(height: 2),
                    Text(
                      lokasi.namaLengkap,
                      style: teks.titleMedium,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      lokasi.dariGps
                          ? 'Dari GPS · $koordinat'
                          : 'Perkiraan dari jaringan internet',
                      style: teks.bodySmall,
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (!lokasi.dariGps) ...[
            const SizedBox(height: 12),
            Text(
              '${masalahGps?.pesan ?? 'GPS tidak dipakai.'} '
              'Izinkan lokasi agar hasilnya sesuai kotamu.',
              style: teks.bodySmall,
            ),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerLeft,
              child: FilledButton.tonalIcon(
                onPressed: onPakaiGps,
                icon: const Icon(Icons.gps_fixed_rounded, size: 18),
                label: Text(
                  (masalahGps?.izinPermanen ?? false) ||
                          (masalahGps?.gpsMati ?? false)
                      ? 'Buka Pengaturan'
                      : 'Pakai GPS',
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _Memuat extends StatelessWidget {
  const _Memuat();

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.symmetric(vertical: 28),
      child: Center(
        child: SizedBox(
          width: 24,
          height: 24,
          child: CircularProgressIndicator(strokeWidth: 2.4),
        ),
      ),
    );
  }
}

class _Keterangan extends StatelessWidget {
  final IconData ikon;
  final String teks;

  const _Keterangan({required this.ikon, required this.teks});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(ikon, size: 18, color: Colors.white54),
          const SizedBox(width: 8),
          Expanded(
            child: Text(teks, style: Theme.of(context).textTheme.bodySmall),
          ),
        ],
      ),
    );
  }
}
