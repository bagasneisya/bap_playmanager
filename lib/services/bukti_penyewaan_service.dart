import 'dart:io';

import 'package:supabase_flutter/supabase_flutter.dart';

class BuktiPenyewaanService {
  static final SupabaseClient _client = Supabase.instance.client;

  static const int _maksimalUkuranFile = 5 * 1024 * 1024;

  // Menentukan bucket berdasarkan jenis bukti.
  static String _getBucket(String jenisBukti) {
    switch (jenisBukti) {
      case 'KTP':
        return 'ktp-pelanggan';
      case 'Bukti Pembayaran':
        return 'bukti-pembayaran';
      default:
        throw Exception('Jenis bukti tidak dikenali.');
    }
  }

  // Memeriksa role pengguna yang sedang login.
  static Future<String> _getUserRole() async {
    final user = _client.auth.currentUser;

    if (user == null) {
      throw Exception('Pengguna belum login.');
    }

    final profile = await _client
        .from('profiles')
        .select('role')
        .eq('id', user.id)
        .maybeSingle();

    if (profile == null) {
      throw Exception('Profil pengguna tidak ditemukan.');
    }

    return profile['role'].toString().toLowerCase();
  }

  // Memeriksa format dan ukuran file sebelum upload.
  static Future<String> _getContentType(File file) async {
    if (!await file.exists()) {
      throw Exception('File tidak ditemukan.');
    }

    final ukuranFile = await file.length();

    if (ukuranFile <= 0) {
      throw Exception('File foto kosong.');
    }

    if (ukuranFile > _maksimalUkuranFile) {
      throw Exception('Ukuran foto maksimal 5 MB.');
    }

    final namaFile = file.path.split(RegExp(r'[/\\]')).last;

    if (!namaFile.contains('.')) {
      throw Exception('Format file tidak dikenali.');
    }

    final extension = namaFile.split('.').last.toLowerCase();

    switch (extension) {
      case 'jpg':
      case 'jpeg':
        return 'image/jpeg';

      case 'png':
        return 'image/png';

      default:
        throw Exception(
          'Format foto harus JPG, JPEG, atau PNG.',
        );
    }
  }

  // Mengunggah foto KTP atau bukti pembayaran.
  // Hanya Kasir yang diperbolehkan.
  static Future<void> uploadBukti({
    required int transaksiId,
    required String jenisBukti,
    required File file,
  }) async {
    final user = _client.auth.currentUser;

    if (user == null) {
      throw Exception('Pengguna belum login.');
    }

    final role = await _getUserRole();

    if (role != 'kasir') {
      throw Exception('Hanya Kasir yang dapat mengunggah bukti.');
    }

    if (transaksiId <= 0) {
      throw Exception('ID transaksi tidak valid.');
    }

    final bucket = _getBucket(jenisBukti);

    // Validasi file sesuai aturan bucket Supabase.
    final contentType = await _getContentType(file);

    final originalName = file.path.split(RegExp(r'[/\\]')).last;

    final extension = originalName.split('.').last.toLowerCase();

    final fileName = '${DateTime.now().microsecondsSinceEpoch}.$extension';

    final storagePath = '${user.id}/$transaksiId/$fileName';

    // Unggah file ke Supabase Storage.
    await _client.storage.from(bucket).upload(
          storagePath,
          file,
          fileOptions: FileOptions(
            contentType: contentType,
            upsert: false,
          ),
        );

    try {
      // Simpan informasi file ke tabel bukti_penyewaan.
      await _client.from('bukti_penyewaan').insert({
        'transaksi_id': transaksiId,
        'jenis_bukti': jenisBukti,
        'nama_file': originalName,
        'storage_path': storagePath,
        'uploaded_by': user.id,
      });
    } catch (error) {
      // Jika penyimpanan informasi gagal,
      // hapus file yang sudah terunggah.
      await _client.storage.from(bucket).remove([storagePath]);
      rethrow;
    }
  }

  // Mengambil daftar bukti berdasarkan transaksi.
  static Future<List<Map<String, dynamic>>> getBukti(
    int transaksiId,
  ) async {
    final role = await _getUserRole();

    if (role != 'admin' && role != 'kasir') {
      throw Exception('Kamu tidak memiliki izin melihat bukti.');
    }

    final response = await _client
        .from('bukti_penyewaan')
        .select()
        .eq('transaksi_id', transaksiId)
        .order('created_at', ascending: false);

    return List<Map<String, dynamic>>.from(response);
  }

  // Membuat URL sementara untuk melihat file private.
  static Future<String> getBuktiUrl({
    required String jenisBukti,
    required String storagePath,
  }) async {
    final role = await _getUserRole();

    if (role != 'admin' && role != 'kasir') {
      throw Exception('Kamu tidak memiliki izin melihat bukti.');
    }

    final bucket = _getBucket(jenisBukti);

    return await _client.storage.from(bucket).createSignedUrl(storagePath, 600);
  }

  // Menghapus bukti.
  // Hanya Admin yang diperbolehkan.
  static Future<void> deleteBukti({
    required int buktiId,
  }) async {
    final role = await _getUserRole();

    if (role != 'admin') {
      throw Exception('Hanya Admin yang dapat menghapus bukti.');
    }

    // Cari data bukti terlebih dahulu.
    final bukti = await _client
        .from('bukti_penyewaan')
        .select('jenis_bukti, storage_path')
        .eq('id', buktiId)
        .maybeSingle();

    if (bukti == null) {
      throw Exception('Data bukti tidak ditemukan.');
    }

    final bucket = _getBucket(bukti['jenis_bukti'].toString());
    final storagePath = bukti['storage_path'].toString();

    // Hapus file dari Storage.
    await _client.storage.from(bucket).remove([storagePath]);

    // Hapus informasi file dari tabel.
    await _client.from('bukti_penyewaan').delete().eq('id', buktiId);
  }
}
