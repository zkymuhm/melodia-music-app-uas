import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

/// Lokasi pengguna yang sudah diubah menjadi nama tempat.
class LokasiPengguna {
  /// Nama kota/kabupaten, misalnya "Malang". Bisa kosong.
  final String kota;

  /// Provinsi, misalnya "Jawa Timur". Bisa kosong.
  final String wilayah;

  /// Nama negara dalam bahasa Indonesia, misalnya "Indonesia".
  final String negara;

  /// Kode negara dua huruf (ISO 3166-1), misalnya "ID". Dipakai untuk
  /// memilih tangga lagu negara tersebut.
  final String kodeNegara;

  /// Nama kota, provinsi, dan negara dalam bahasa Inggris. Dipakai untuk
  /// mencocokkan kolom lokasi musisi di Audius, yang umumnya ditulis dalam
  /// bahasa Inggris (misalnya "East Java").
  final List<String> namaInggris;

  final double latitude;
  final double longitude;

  /// true bila berasal dari GPS HP, false bila hanya perkiraan dari
  /// alamat IP jaringan (dipakai saat izin lokasi ditolak).
  final bool dariGps;

  const LokasiPengguna({
    required this.kota,
    required this.wilayah,
    required this.negara,
    required this.kodeNegara,
    required this.namaInggris,
    required this.latitude,
    required this.longitude,
    required this.dariGps,
  });

  /// Nama tempat paling spesifik yang tersedia, untuk judul.
  String get namaSingkat => kota.isNotEmpty ? kota : negara;

  /// Nama lengkap untuk ditampilkan, misalnya "Malang, Jawa Timur, Indonesia".
  String get namaLengkap =>
      [kota, wilayah, negara].where((b) => b.isNotEmpty).toSet().join(', ');

  Map<String, dynamic> toJson() => {
        'kota': kota,
        'wilayah': wilayah,
        'negara': negara,
        'kodeNegara': kodeNegara,
        'namaInggris': namaInggris,
        'latitude': latitude,
        'longitude': longitude,
        'dariGps': dariGps,
      };

  factory LokasiPengguna.fromJson(Map<String, dynamic> json) {
    return LokasiPengguna(
      kota: json['kota'] as String? ?? '',
      wilayah: json['wilayah'] as String? ?? '',
      negara: json['negara'] as String? ?? '',
      kodeNegara: json['kodeNegara'] as String? ?? 'ID',
      namaInggris: (json['namaInggris'] as List<dynamic>? ?? const [])
          .map((e) => e.toString())
          .toList(),
      latitude: (json['latitude'] as num?)?.toDouble() ?? 0,
      longitude: (json['longitude'] as num?)?.toDouble() ?? 0,
      dariGps: json['dariGps'] as bool? ?? false,
    );
  }
}

/// Kesalahan saat mendeteksi lokasi.
class LokasiException implements Exception {
  final String pesan;

  /// GPS di HP mati: pengguna perlu menyalakannya di Pengaturan.
  final bool gpsMati;

  /// Izin ditolak permanen: hanya bisa diubah lewat Pengaturan aplikasi.
  final bool izinPermanen;

  const LokasiException(
    this.pesan, {
    this.gpsMati = false,
    this.izinPermanen = false,
  });

  @override
  String toString() => pesan;
}

/// Mendeteksi lokasi pengguna lalu mengubahnya menjadi nama tempat.
///
/// Langkah kerjanya:
/// 1. Meminta izin lokasi dan membaca koordinat dari GPS (package geolocator).
/// 2. Mengirim koordinat ke BigDataCloud Reverse Geocoding (gratis, tanpa
///    API key) untuk mendapatkan nama kota, provinsi, dan negara.
/// 3. Bila izin ditolak atau GPS mati, BigDataCloud dipanggil tanpa
///    koordinat sehingga lokasi diperkirakan dari alamat IP jaringan.
class LokasiService {
  static const String _kunci = 'lokasi_terakhir';
  static const Duration _batasWaktu = Duration(seconds: 10);

  /// Lokasi terakhir yang berhasil dideteksi. Dibaca oleh kartu di beranda.
  static final ValueNotifier<LokasiPengguna?> terakhir = ValueNotifier(null);

  /// Alasan GPS tidak bisa dipakai pada deteksi terakhir (null bila GPS
  /// berhasil). Dipakai halaman untuk menjelaskan kenapa lokasi hanya
  /// perkiraan dan pengaturan mana yang perlu dibuka.
  LokasiException? masalahGps;

  /// Membaca lokasi terakhir dari penyimpanan HP, agar kartu beranda bisa
  /// langsung menampilkan nama kota tanpa meminta GPS lagi.
  static Future<void> muatTersimpan() async {
    if (terakhir.value != null) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final teks = prefs.getString(_kunci);
      if (teks == null) return;
      terakhir.value =
          LokasiPengguna.fromJson(json.decode(teks) as Map<String, dynamic>);
    } catch (_) {
      // Data lama rusak: abaikan saja, lokasi akan dideteksi ulang.
    }
  }

  /// Mendeteksi lokasi pengguna saat ini.
  ///
  /// Bila [bolehPerkiraanIp] true dan GPS tidak bisa dipakai, lokasi
  /// diperkirakan dari jaringan. Bila false, kesalahan GPS dilempar sebagai
  /// [LokasiException].
  Future<LokasiPengguna> deteksi({bool bolehPerkiraanIp = true}) async {
    Position? posisi;
    masalahGps = null;

    try {
      posisi = await _posisiGps();
    } on LokasiException catch (e) {
      masalahGps = e;
    } catch (_) {
      // Kesalahan lain dari plugin (misalnya layanan lokasi HP bermasalah).
      masalahGps = const LokasiException('GPS tidak dapat dipakai.');
    }

    if (posisi == null && !bolehPerkiraanIp) throw masalahGps!;

    final lokasi = await _namaTempat(posisi);
    terakhir.value = lokasi;
    _simpan(lokasi);
    return lokasi;
  }

  /// Membuka halaman izin aplikasi di Pengaturan HP.
  static Future<void> bukaPengaturanIzin() => Geolocator.openAppSettings();

  /// Membuka pengaturan GPS/Lokasi HP.
  static Future<void> bukaPengaturanGps() => Geolocator.openLocationSettings();

  /// Langkah 1: izin dan koordinat GPS.
  Future<Position> _posisiGps() async {
    if (!await Geolocator.isLocationServiceEnabled()) {
      throw const LokasiException(
        'GPS/Lokasi di HP sedang mati.',
        gpsMati: true,
      );
    }

    var izin = await Geolocator.checkPermission();
    if (izin == LocationPermission.denied) {
      // Memunculkan dialog izin bawaan Android.
      izin = await Geolocator.requestPermission();
    }
    if (izin == LocationPermission.denied) {
      throw const LokasiException('Izin lokasi ditolak.');
    }
    if (izin == LocationPermission.deniedForever) {
      throw const LokasiException(
        'Izin lokasi ditolak permanen. Aktifkan lewat Pengaturan.',
        izinPermanen: true,
      );
    }

    try {
      // Akurasi rendah sudah cukup untuk mengetahui kota, lebih cepat,
      // dan tetap berjalan bila pengguna hanya memberi "lokasi perkiraan".
      return await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.low,
          timeLimit: _batasWaktu,
        ),
      );
    } catch (_) {
      // GPS belum dapat sinyal (misalnya di dalam ruangan): pakai posisi
      // terakhir yang diketahui HP.
      final terakhirDiketahui = await Geolocator.getLastKnownPosition();
      if (terakhirDiketahui != null) return terakhirDiketahui;
      throw const LokasiException('Sinyal GPS belum didapat.');
    }
  }

  /// Langkah 2: koordinat → nama tempat. Tanpa [posisi], BigDataCloud
  /// memperkirakan lokasi dari alamat IP.
  Future<LokasiPengguna> _namaTempat(Position? posisi) async {
    try {
      // Bahasa Indonesia untuk ditampilkan, bahasa Inggris untuk dicocokkan
      // dengan data Audius. Keduanya diminta bersamaan.
      final hasil = await Future.wait([
        _reverseGeocode(posisi, 'id'),
        _reverseGeocode(posisi, 'en'),
      ]);
      final id = hasil[0];
      final en = hasil[1];

      final kodeNegara = (id['countryCode'] as String? ?? '').toUpperCase();
      if (kodeNegara.isEmpty) {
        throw const LokasiException('Nama tempat tidak ditemukan.');
      }

      String kotaDari(Map<String, dynamic> data) {
        final kota = data['city'] as String? ?? '';
        return kota.isNotEmpty ? kota : (data['locality'] as String? ?? '');
      }

      return LokasiPengguna(
        kota: kotaDari(id),
        wilayah: id['principalSubdivision'] as String? ?? '',
        negara: id['countryName'] as String? ?? kodeNegara,
        kodeNegara: kodeNegara,
        namaInggris: [
          kotaDari(en),
          en['principalSubdivision'] as String? ?? '',
          en['countryName'] as String? ?? '',
        ],
        latitude: posisi?.latitude ??
            (id['latitude'] as num?)?.toDouble() ??
            0,
        longitude: posisi?.longitude ??
            (id['longitude'] as num?)?.toDouble() ??
            0,
        dariGps: posisi != null,
      );
    } on SocketException {
      throw const LokasiException(
        'Tidak ada koneksi internet untuk mencari nama lokasi.',
      );
    } on TimeoutException {
      throw const LokasiException('Server lokasi tidak merespons.');
    } on FormatException {
      throw const LokasiException('Data lokasi dari server tidak dikenali.');
    }
  }

  /// URL: https://api.bigdatacloud.net/data/reverse-geocode-client
  ///      ?latitude=-7.98&longitude=112.63&localityLanguage=id
  Future<Map<String, dynamic>> _reverseGeocode(
    Position? posisi,
    String bahasa,
  ) async {
    final uri = Uri.https('api.bigdatacloud.net', '/data/reverse-geocode-client', {
      if (posisi != null) 'latitude': '${posisi.latitude}',
      if (posisi != null) 'longitude': '${posisi.longitude}',
      'localityLanguage': bahasa,
    });
    final respons = await http.get(uri).timeout(_batasWaktu);
    if (respons.statusCode != 200) {
      throw LokasiException(
        'Server lokasi menolak permintaan (kode ${respons.statusCode}).',
      );
    }
    return json.decode(utf8.decode(respons.bodyBytes)) as Map<String, dynamic>;
  }

  Future<void> _simpan(LokasiPengguna lokasi) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_kunci, json.encode(lokasi.toJson()));
    } catch (_) {
      // Gagal menyimpan tidak mengganggu fitur; lokasi tetap tampil.
    }
  }
}
