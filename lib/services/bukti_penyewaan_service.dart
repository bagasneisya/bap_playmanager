import 'dart:io';

import 'package:flutter/foundation.dart';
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

  // Role pengguna yang sedang login. Dipakai UI untuk menampilkan aksi sesuai hak akses.
  static Future<String> getCurrentUserRole() => _getUserRole();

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

    return profile['role'].toString().trim().toLowerCase();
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

  // Mengambil metadata bukti terbaru untuk transaksi dan jenis tertentu.
  // Metadata dipakai untuk membuat proses upload ulang idempotent.
  static Future<Map<String, dynamic>?> _getBuktiTercatat({
    required int transaksiId,
    required String jenisBukti,
  }) async {
    final rows = await _client
        .from('bukti_penyewaan')
        .select('id, storage_path, nama_file')
        .eq('transaksi_id', transaksiId)
        .eq('jenis_bukti', jenisBukti)
        .order('created_at', ascending: false)
        .limit(1);

    if (rows.isEmpty) return null;
    return Map<String, dynamic>.from(rows.first);
  }

  static String _pesanUploadError({
    required String bucket,
    required Object error,
    required String tahap,
  }) {
    final detail = error.toString();
    final lower = detail.toLowerCase();

    if (lower.contains('row-level security') ||
        lower.contains('violates row-level security') ||
        lower.contains('permission denied') ||
        lower.contains('not authorized') ||
        lower.contains('unauthorized')) {
      return 'Izin Supabase menolak $tahap. Jalankan SQL izin upload bukti '
          'untuk Kasir. Detail: $detail';
    }

    if (lower.contains('bucket not found') ||
        lower.contains('no such bucket')) {
      return 'Bucket Storage "$bucket" belum tersedia. Periksa nama bucket '
          'ktp-pelanggan dan bukti-pembayaran. Detail: $detail';
    }

    if (lower.contains('payload too large') ||
        lower.contains('file size') ||
        lower.contains('maximum size')) {
      return 'Ukuran foto melebihi batas Storage. Maksimal 5 MB. Detail: $detail';
    }

    if (lower.contains('mime') || lower.contains('content type')) {
      return 'Format foto tidak diterima Storage. Gunakan JPG, JPEG, atau PNG. '
          'Detail: $detail';
    }

    return 'Gagal $tahap pada bucket "$bucket". Detail: $detail';
  }

  // Kasir mengunggah KTP/bukti pembayaran pada alur konfirmasi transaksi.
  //
  // Retry aman:
  // 1. Jika metadata dan file sudah ada, proses dilewati.
  // 2. Jika metadata ada tetapi file Storage hilang, file dipulihkan pada path
  //    yang sama tanpa membuat metadata baru.
  // 3. Jika file ada tetapi metadata belum ada, hanya metadata yang dicoba
  //    disimpan ulang.
  // 4. Path tetap per transaksi/jenis bukti mencegah penumpukan file duplikat.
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

    if (jenisBukti != 'KTP' && jenisBukti != 'Bukti Pembayaran') {
      throw Exception('Jenis bukti tidak dikenali.');
    }

    final bucket = _getBucket(jenisBukti);
    final contentType = await _getContentType(file);
    final originalName = file.path.split(RegExp(r'[/\\]')).last;
    final fileKey = jenisBukti == 'KTP' ? 'ktp' : 'bukti-pembayaran';
    final deterministicPath = '${user.id}/$transaksiId/$fileKey';
    final storage = _client.storage.from(bucket);

    Map<String, dynamic>? existingMetadata;
    try {
      existingMetadata = await _getBuktiTercatat(
        transaksiId: transaksiId,
        jenisBukti: jenisBukti,
      );
    } catch (error) {
      throw Exception(
        'Tidak dapat memeriksa metadata bukti pada tabel '
        'bukti_penyewaan. Pastikan policy SELECT mengizinkan Kasir '
        'melihat bukti. Detail: $error',
      );
    }

    final oldPath = existingMetadata?['storage_path']?.toString().trim();
    final storagePath = (oldPath != null && oldPath.isNotEmpty)
        ? oldPath
        : deterministicPath;

    // storage.exists memakai akses SELECT pada Storage. Policy SELECT harus
    // mengizinkan Kasir membaca objek di dua bucket bukti.
    bool fileAlreadyUploaded;
    try {
      fileAlreadyUploaded = await storage.exists(storagePath);
    } catch (error) {
      throw Exception(
        'Tidak dapat memeriksa file pada bucket "$bucket". Pastikan policy '
        'SELECT Storage untuk Kasir sudah aktif. Detail: $error',
      );
    }

    // Jika metadata dan file sudah ada, tidak perlu mengunggah ulang.
    if (existingMetadata != null && fileAlreadyUploaded) {
      debugPrint(
        'Bukti $jenisBukti transaksi $transaksiId sudah lengkap; '
        'upload dilewati.',
      );
      return;
    }

    // Unggah file hanya jika objek belum ada. Jika metadata sudah ada tetapi
    // file hilang, gunakan storage_path lama agar tidak meninggalkan metadata
    // dengan alamat file berbeda.
    if (!fileAlreadyUploaded) {
      try {
        await storage.upload(
          storagePath,
          file,
          fileOptions: FileOptions(
            contentType: contentType,
            upsert: false,
          ),
        );
      } catch (error) {
        // Upload bisa saja berhasil di server sementara respons jaringan
        // terputus. Periksa ulang objek sebelum menyatakan gagal.
        try {
          fileAlreadyUploaded = await storage.exists(storagePath);
        } catch (_) {
          fileAlreadyUploaded = false;
        }

        if (!fileAlreadyUploaded) {
          throw Exception(
            _pesanUploadError(
              bucket: bucket,
              error: error,
              tahap: 'mengunggah file',
            ),
          );
        }

        debugPrint(
          'File $storagePath ditemukan setelah respons upload gagal; '
          'proses dilanjutkan.',
        );
      }
    }

    // Jika metadata sudah ada, pemulihan file fisik sudah cukup.
    if (existingMetadata != null) {
      debugPrint(
        'File bukti $jenisBukti transaksi $transaksiId berhasil dipulihkan.',
      );
      return;
    }

    // Simpan metadata setelah file fisik tersedia di Storage.
    try {
      await _client.from('bukti_penyewaan').insert({
        'transaksi_id': transaksiId,
        'jenis_bukti': jenisBukti,
        'nama_file': originalName,
        'storage_path': storagePath,
        'uploaded_by': user.id,
      });
    } catch (error) {
      // Respons bisa terputus setelah server sebenarnya menyimpan metadata.
      try {
        final savedMetadata = await _getBuktiTercatat(
          transaksiId: transaksiId,
          jenisBukti: jenisBukti,
        );

        if (savedMetadata != null &&
            savedMetadata['storage_path']?.toString() == storagePath) {
          debugPrint(
            'Metadata bukti $jenisBukti transaksi $transaksiId sudah ada '
            'setelah respons insert terputus.',
          );
          return;
        }
      } catch (checkError) {
        debugPrint(
          'Pemeriksaan ulang metadata bukti gagal: $checkError',
        );
      }

      // Kasir tidak diberi hak DELETE Storage. File dibiarkan pada path tetap
      // agar retry berikutnya dapat menyelesaikan metadata tanpa duplikasi.
      throw Exception(
        'File sudah tersedia di Storage, tetapi metadata pada '
        'bukti_penyewaan belum tersimpan. Periksa policy INSERT tabel '
        'bukti_penyewaan dan coba lagi. File tidak akan diunggah ulang. '
        'Detail: $error',
      );
    }

    debugPrint(
      'Bukti $jenisBukti transaksi $transaksiId berhasil disimpan: $storagePath',
    );
  }

  // Mengambil daftar bukti berdasarkan transaksi.
  static Future<List<Map<String, dynamic>>> getBukti(
    int transaksiId,
  ) async {
    final role = await _getUserRole();

    if (role != 'kasir') {
      throw Exception('Hanya Kasir yang dapat melihat bukti transaksi.');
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

    if (role != 'kasir') {
      throw Exception('Hanya Kasir yang dapat melihat bukti transaksi.');
    }

    final bucket = _getBucket(jenisBukti);

    return await _client.storage.from(bucket).createSignedUrl(storagePath, 600);
  }

  // Hanya Kasir yang dapat menghapus foto bukti.
  // Penghapusan mencakup file fisik di Supabase Storage dan metadata database.
  static Future<void> deleteBukti({
    required int buktiId,
  }) async {
    final user = _client.auth.currentUser;
    if (user == null) {
      throw Exception('Pengguna belum login.');
    }

    final role = await _getUserRole();
    if (role != 'kasir') {
      throw Exception('Hanya Kasir yang dapat menghapus foto bukti.');
    }

    final bukti = await _client
        .from('bukti_penyewaan')
        .select('id, jenis_bukti, storage_path')
        .eq('id', buktiId)
        .maybeSingle();

    if (bukti == null) {
      throw Exception('Data bukti tidak ditemukan atau tidak dapat diakses.');
    }

    final bucket = _getBucket(bukti['jenis_bukti'].toString());
    final storagePath = bukti['storage_path']?.toString().trim() ?? '';
    if (storagePath.isEmpty) {
      throw Exception('Lokasi file bukti tidak ditemukan.');
    }

    // Hapus file fisik lebih dulu. Jika file sudah tidak ada, metadata lama
    // tetap dibersihkan agar daftar bukti tidak menyimpan path yang rusak.
    try {
      await _client.storage.from(bucket).remove([storagePath]);
    } catch (error) {
      final detail = error.toString().toLowerCase();
      final fileSudahTidakAda = detail.contains('not found') ||
          detail.contains('404') ||
          detail.contains('object does not exist') ||
          detail.contains('no such object');

      if (!fileSudahTidakAda) {
        // Detail teknis hanya dicatat di log; pengguna melihat pesan singkat.
        debugPrint('Hapus file bucket $bucket gagal: $error');

        throw Exception(
          'Gagal menghapus file. Periksa izin hapus Kasir.',
        );
      }
    }

    final deletedRows = await _client
        .from('bukti_penyewaan')
        .delete()
        .eq('id', buktiId)
        .select('id');

    if (deletedRows.isEmpty) {
      throw Exception(
        'File Storage sudah dihapus, tetapi metadata belum terhapus. '
        'Periksa izin hapus Kasir untuk tabel bukti_penyewaan.',
      );
    }
  }
}
