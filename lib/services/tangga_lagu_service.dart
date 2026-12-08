import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import '../models/song.dart';
import 'api_exception.dart';

/// Hasil tangga lagu suatu negara.
class TanggaLagu {
  final List<Song> lagu;

  /// Kode negara yang benar-benar dipakai. Bisa berbeda dari lokasi
  /// pengguna bila Apple Music belum tersedia di negara tersebut, sehingga
  /// dipakai tangga lagu Indonesia sebagai cadangan.
  final String kodeNegara;

  const TanggaLagu(this.lagu, this.kodeNegara);
}

/// Mengambil lagu yang paling banyak diputar di suatu negara.
///
/// Prosesnya dua langkah:
/// 1. Apple Marketing Tools RSS memberi daftar urutan lagu terpopuler
///    (id, judul, artis) untuk negara tertentu.
/// 2. iTunes Lookup API dipanggil sekali dengan semua id tersebut untuk
///    mendapatkan alamat pratinjau audio, karena RSS tidak menyertakannya.
class TanggaLaguService {
  static const Duration _batasWaktu = Duration(seconds: 12);

  /// Apple memindahkan alamat RSS-nya; alamat lama dicoba bila yang baru
  /// gagal.
  static const List<String> _hostRss = [
    'rss.marketingtools.apple.com',
    'rss.applemarketingtools.com',
  ];

  /// URL: https://rss.marketingtools.apple.com/api/v2/id/music/most-played/25/songs.json
  Future<TanggaLagu> populerDiNegara(String kodeNegara, {int jumlah = 25}) async {
    final kode = kodeNegara.toLowerCase();
    try {
      final id = await _urutanRss(kode, jumlah);
      if (id.isEmpty) throw const ApiException('Tangga lagu kosong.');
      return TanggaLagu(await _lookup(id, kode), kode.toUpperCase());
    } on ApiException {
      if (kode == 'id') rethrow;
      // Negara belum didukung Apple Music: pakai tangga lagu Indonesia.
      return populerDiNegara('id', jumlah: jumlah);
    }
  }

  /// Langkah 1: urutan id lagu dari RSS.
  Future<List<String>> _urutanRss(String kode, int jumlah) async {
    ApiException? galat;
    for (final host in _hostRss) {
      try {
        final uri = Uri.https(
          host,
          '/api/v2/$kode/music/most-played/$jumlah/songs.json',
        );
        final body = await _getJson(uri);
        final hasil = (body['feed'] as Map<String, dynamic>?)?['results']
            as List<dynamic>?;
        if (hasil == null) {
          throw const ApiException('Struktur tangga lagu tidak dikenali.');
        }
        return hasil
            .map((item) => (item as Map<String, dynamic>)['id']?.toString())
            .whereType<String>()
            .toList();
      } on ApiException catch (e) {
        galat = e;
      }
    }
    throw galat ?? const ApiException('Tangga lagu tidak tersedia.');
  }

  /// Langkah 2: detail lagu (termasuk pratinjau) lewat iTunes Lookup.
  /// Urutan hasil disamakan dengan urutan tangga lagu.
  Future<List<Song>> _lookup(List<String> id, String kode) async {
    final uri = Uri.https('itunes.apple.com', '/lookup', {
      'id': id.join(','),
      'country': kode,
      'entity': 'song',
    });
    final body = await _getJson(uri);
    final hasil = body['results'] as List<dynamic>? ?? const [];

    final perId = <String, Song>{};
    for (final item in hasil) {
      final data = item as Map<String, dynamic>;
      if (data['wrapperType'] != 'track') continue;
      final lagu = Song.fromItunes(data);
      if (lagu.urlAudio != null) perId[lagu.id] = lagu;
    }
    return id.map((i) => perId[i]).whereType<Song>().toList();
  }

  Future<Map<String, dynamic>> _getJson(Uri uri) async {
    try {
      final respons = await http.get(uri).timeout(_batasWaktu);
      if (respons.statusCode != 200) {
        throw ApiException(
          'Server menolak permintaan (kode ${respons.statusCode}).',
        );
      }
      return json.decode(utf8.decode(respons.bodyBytes))
          as Map<String, dynamic>;
    } on SocketException {
      throw const ApiException(
        'Tidak ada koneksi internet. Periksa jaringan lalu coba lagi.',
      );
    } on TimeoutException {
      throw const ApiException('Server tangga lagu tidak merespons.');
    } on FormatException {
      throw const ApiException('Data tangga lagu tidak berformat JSON.');
    }
  }
}
