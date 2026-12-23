import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../services/supabase_services.dart';
import '../theme/app_colors.dart';
import '../theme/page_style.dart';
import '../widgets/account_security.dart';
import '../widgets/ios_widgets.dart';
import '../widgets/page_header.dart';
import '../widgets/top_alert.dart';
import '../screens/login_screen.dart';

/// Halaman akun yang sama untuk Admin dan Kasir.
class AccountPage extends StatefulWidget {
  /// 'Admin' atau 'Kasir'.
  final String roleLabel;

  const AccountPage({super.key, required this.roleLabel});

  @override
  State<AccountPage> createState() => _AccountPageState();
}

class _AccountPageState extends State<AccountPage> {
  final SupabaseClient client = Supabase.instance.client;

  bool isLoggingOut = false;

  static const String _profilePhotoBucket = 'profile-photos';

  late String fullName = widget.roleLabel;
  String? _displayEmail;
  Uint8List? photoBytes;
  String? avatarPath;

  String get email =>
      _displayEmail ?? client.auth.currentUser?.email ?? 'Email tidak tersedia';
  String get _legacyPhotoKey => 'profile_photo_${client.auth.currentUser?.id}';

  @override
  void initState() {
    super.initState();
    _displayEmail = client.auth.currentUser?.email;
    _initializeProfile();
  }

  // =========================================================
  // DATA PROFIL SUPABASE
  // =========================================================

  Future<void> _initializeProfile() async {
    await _restoreLostProfilePhoto();
    await _loadProfile();
  }

  String _contentTypeForImage(XFile file) {
    final mime = file.mimeType?.toLowerCase();
    if (mime == 'image/jpeg' || mime == 'image/png' || mime == 'image/webp') {
      return mime!;
    }

    final extension = file.name.split('.').last.toLowerCase();
    switch (extension) {
      case 'png':
        return 'image/png';
      case 'webp':
        return 'image/webp';
      default:
        return 'image/jpeg';
    }
  }

  Future<String> _uploadProfilePhoto({
    required String userId,
    required Uint8List bytes,
    required String contentType,
  }) async {
    if (bytes.isEmpty) throw Exception('File foto kosong.');
    if (bytes.length > 5 * 1024 * 1024) {
      throw Exception('Ukuran foto profil maksimal 5 MB.');
    }

    final path = '$userId/avatar_${DateTime.now().microsecondsSinceEpoch}';
    await client.storage.from(_profilePhotoBucket).uploadBinary(
      path,
      bytes,
      fileOptions: FileOptions(
        cacheControl: '3600',
        upsert: false,
        contentType: contentType,
      ),
    );
    return path;
  }

  Future<void> _deleteStoredPhoto(String? path) async {
    if (path == null || path.trim().isEmpty) return;
    try {
      await client.storage.from(_profilePhotoBucket).remove([path]);
    } catch (error) {
      // Penghapusan file lama tidak boleh membatalkan profil yang sudah tersimpan.
      debugPrint('Gagal menghapus foto profil lama ($path): $error');
    }
  }

  // Jika Android menghentikan proses ketika galeri terbuka, pulihkan hasil
  // ImagePicker lalu simpan langsung ke Supabase Storage.
  Future<void> _restoreLostProfilePhoto() async {
    final currentUser = client.auth.currentUser;
    if (currentUser == null) return;

    final prefs = await SharedPreferences.getInstance();
    final pendingKey = 'profile_photo_pick_pending_${currentUser.id}';
    if (prefs.getBool(pendingKey) != true) return;

    String? uploadedPath;
    try {
      final response = await ImagePicker().retrieveLostData();
      if (response.isEmpty || response.files == null || response.files!.isEmpty) {
        await prefs.remove(pendingKey);
        return;
      }

      final file = response.files!.first;
      final bytes = await file.readAsBytes();
      if (bytes.isEmpty) {
        await prefs.remove(pendingKey);
        return;
      }

      uploadedPath = await _uploadProfilePhoto(
        userId: currentUser.id,
        bytes: bytes,
        contentType: _contentTypeForImage(file),
      );

      final updated = await client
          .from('profiles')
          .update({'avatar_path': uploadedPath})
          .eq('id', currentUser.id)
          .select('id');

      if (updated.isEmpty) {
        await _deleteStoredPhoto(uploadedPath);
        throw Exception('Profil akun tidak ditemukan atau izin update ditolak.');
      }

      await prefs.remove(pendingKey);
      if (mounted) {
        setState(() {
          photoBytes = bytes;
          avatarPath = uploadedPath;
        });
      }
    } catch (error) {
      if (uploadedPath != null) await _deleteStoredPhoto(uploadedPath);
      debugPrint('Gagal memulihkan foto profil ke Supabase: $error');
      await prefs.remove(pendingKey);
      if (mounted) {
        TopAlert.error(context, 'Foto profil gagal dipulihkan ke Supabase. $error');
      }
    }
  }

  // Migrasikan foto versi lama dari SharedPreferences ke Storage sekali saja.
  Future<String?> _migrateLegacyPhotoIfNeeded({
    required String userId,
    String? currentPath,
  }) async {
    if (currentPath != null && currentPath.trim().isNotEmpty) {
      return currentPath;
    }

    final prefs = await SharedPreferences.getInstance();
    final encoded = prefs.getString(_legacyPhotoKey);
    if (encoded == null || encoded.isEmpty) return currentPath;

    String? newPath;
    try {
      final bytes = base64Decode(encoded);
      if (bytes.isEmpty) return currentPath;

      newPath = await _uploadProfilePhoto(
        userId: userId,
        bytes: bytes,
        contentType: 'image/jpeg',
      );

      final updated = await client
          .from('profiles')
          .update({'avatar_path': newPath})
          .eq('id', userId)
          .select('id');

      if (updated.isEmpty) {
        await _deleteStoredPhoto(newPath);
        return currentPath;
      }

      await prefs.remove(_legacyPhotoKey);
      return newPath;
    } catch (error) {
      if (newPath != null) await _deleteStoredPhoto(newPath);
      debugPrint('Migrasi foto lokal ke Supabase gagal: $error');
      return currentPath;
    }
  }

  // Nama dan lokasi foto dibaca dari tabel profiles.
  // File foto diunduh dari bucket Storage privat milik akun yang sedang login.
  Future<void> _loadProfile() async {
    final currentUser = client.auth.currentUser;
    if (currentUser == null) return;

    try {
      final data = await client
          .from('profiles')
          .select('full_name, avatar_path')
          .eq('id', currentUser.id)
          .maybeSingle();

      final name = data?['full_name']?.toString().trim() ?? '';
      final savedPath = await _migrateLegacyPhotoIfNeeded(
        userId: currentUser.id,
        currentPath: data?['avatar_path']?.toString(),
      );

      Uint8List? downloadedPhoto;
      if (savedPath != null && savedPath.trim().isNotEmpty) {
        try {
          downloadedPhoto = await client.storage
              .from(_profilePhotoBucket)
              .download(savedPath);
        } catch (error) {
          debugPrint('Gagal mengunduh foto profil dari Supabase: $error');
        }
      }

      if (!mounted) return;
      setState(() {
        fullName = name.isEmpty ? widget.roleLabel : name;
        avatarPath = savedPath;
        photoBytes = downloadedPhoto;
      });
    } catch (error) {
      debugPrint('Gagal membaca profil Supabase: $error');
      if (mounted) {
        TopAlert.error(context, 'Gagal memuat profil. Periksa koneksi dan izin Supabase.');
      }
    }
  }

  Future<void> _confirmLogout() async {
    if (isLoggingOut) return;

    final yes = await showLogoutDialog(context, roleLabel: widget.roleLabel);

    if (!yes || !mounted) return;

    await _logout();
  }

  Future<void> _logout() async {
    setState(() => isLoggingOut = true);

    try {
      await SupabaseService.logout();

      if (!mounted) return;

      Navigator.of(context, rootNavigator: true).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const LoginScreen()),
        (route) => false,
      );
    } catch (error) {
      debugPrint('Logout ${widget.roleLabel} gagal: $error');

      if (!mounted) return;

      setState(() => isLoggingOut = false);
      TopAlert.error(context, 'Logout gagal. Silakan coba lagi.');
    }
  }

  // =========================================================
  // EDIT PROFIL
  // =========================================================

  // Paksa kartu profil membaca ulang email terbaru dari sesi Supabase.
  void _refreshAccountEmail(String updatedEmail) {
    if (!mounted) return;
    setState(() => _displayEmail = updatedEmail);
  }

  Future<void> _openEditProfile() async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => EditProfilePage(
          roleLabel: widget.roleLabel,
          initialName: fullName == widget.roleLabel ? '' : fullName,
          initialPhoto: photoBytes,
          initialPhotoPath: avatarPath,
        ),
      ),
    );

    if (saved == true) {
      await _loadProfile();

      if (mounted) {
        TopAlert.success(context, 'Profil berhasil diperbarui.');
      }
    }
  }

  // =========================================================
  // TAMPILAN HALAMAN AKUN
  // =========================================================

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      bottom: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          PageHeader(
            title: 'Akun ${widget.roleLabel}',
            subtitle: 'Kelola profil dan keamanan akun Anda.',
          ),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(
                PageStyle.horizontalPadding,
                0,
                PageStyle.horizontalPadding,
                110,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _profileCard(),
                  const SizedBox(height: 24),
                  const _SectionTitle('Akun & Keamanan'),
                  AccountSecuritySections(
                    onEmailChanged: _refreshAccountEmail,
                  ),
                  const SizedBox(height: 24),
                  _logoutButton(),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  // Kartu profil biru.
  Widget _profileCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [AppColors.primary, Color(0xFF0752B5)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
        children: [
          _Avatar(bytes: photoBytes, size: 78),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  fullName,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    height: 1.2,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  email,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.88),
                    fontSize: 12,
                  ),
                ),
                const SizedBox(height: 12),
                GestureDetector(
                  onTap: _openEditProfile,
                  behavior: HitTestBehavior.opaque,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: const [
                      Text(
                        'Edit Profil',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      SizedBox(width: 6),
                      Icon(
                        CupertinoIcons.pencil,
                        color: Colors.white,
                        size: 15,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _logoutButton() {
    return GestureDetector(
      onTap: isLoggingOut ? null : _confirmLogout,
      child: Container(
        width: double.infinity,
        height: 52,
        decoration: BoxDecoration(
          color: AppColors.danger.withValues(alpha: 0.10),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: AppColors.danger.withValues(alpha: 0.55)),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            isLoggingOut
                ? const IosSpinner(color: AppColors.danger, size: 18)
                : const Icon(
                    CupertinoIcons.square_arrow_right,
                    color: AppColors.danger,
                    size: 19,
                  ),
            const SizedBox(width: 9),
            Text(
              isLoggingOut ? 'Memproses...' : 'Keluar dari Akun',
              style: const TextStyle(
                color: AppColors.danger,
                fontSize: 13,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  final String text;

  const _SectionTitle(this.text);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 2, bottom: 12),
      child: Text(
        text,
        style: const TextStyle(
          color: AppColors.text,
          fontSize: 15,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

/// Foto profil bulat.
class _Avatar extends StatelessWidget {
  final Uint8List? bytes;
  final double size;

  const _Avatar({required this.bytes, required this.size});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: Colors.white.withValues(alpha: 0.16),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.85),
          width: 2,
        ),
        image: bytes == null
            ? null
            : DecorationImage(image: MemoryImage(bytes!), fit: BoxFit.cover),
      ),
      child: bytes == null
          ? Icon(
              CupertinoIcons.person_fill,
              color: Colors.white,
              size: size * 0.5,
            )
          : null,
    );
  }
}

// =============================================================
// HALAMAN EDIT PROFIL
// =============================================================

class EditProfilePage extends StatefulWidget {
  final String roleLabel;
  final String initialName;
  final Uint8List? initialPhoto;
  final String? initialPhotoPath;

  const EditProfilePage({
    super.key,
    required this.roleLabel,
    required this.initialName,
    required this.initialPhoto,
    required this.initialPhotoPath,
  });

  @override
  State<EditProfilePage> createState() => _EditProfilePageState();
}

class _EditProfilePageState extends State<EditProfilePage> {
  final SupabaseClient client = Supabase.instance.client;

  late final TextEditingController nameController = TextEditingController(
    text: widget.initialName,
  );

  late Uint8List? photo = widget.initialPhoto;

  bool photoChanged = false;
  bool saving = false;
  String _photoContentType = 'image/jpeg';

  User? get user => client.auth.currentUser;

  bool get emailVerified => user?.emailConfirmedAt != null;

  @override
  void initState() {
    super.initState();
  }

  @override
  void dispose() {
    nameController.dispose();
    super.dispose();
  }

  // Memilih foto. File hanya ditampilkan sebagai preview di layar ini;
  // penyimpanan permanen dilakukan ke Supabase Storage saat tombol Perbarui.
  Future<void> _pickPhoto() async {
    if (saving) return;

    final choice = await showIosPicker<String>(
      context,
      title: 'Foto Profil',
      options: [
        const MapEntry('gallery', 'Pilih dari Galeri'),
        const MapEntry('camera', 'Ambil Foto'),
        if (photo != null) const MapEntry('remove', 'Hapus Foto'),
      ],
    );

    if (choice == null || !mounted) return;

    if (choice == 'remove') {
      setState(() {
        photo = null;
        photoChanged = true;
      });
      return;
    }

    final currentUser = user;
    if (currentUser == null) {
      TopAlert.error(context, 'Sesi tidak ditemukan. Silakan login kembali.');
      return;
    }

    final prefs = await SharedPreferences.getInstance();
    final pendingKey = 'profile_photo_pick_pending_${currentUser.id}';

    try {
      await prefs.setBool(pendingKey, true);

      final picked = await ImagePicker().pickImage(
        source: choice == 'camera' ? ImageSource.camera : ImageSource.gallery,
        maxWidth: 1200,
        maxHeight: 1200,
        imageQuality: 78,
      );

      if (picked == null || !mounted) {
        await prefs.remove(pendingKey);
        return;
      }

      final bytes = await picked.readAsBytes();
      if (bytes.isEmpty) throw Exception('File foto kosong.');
      if (bytes.length > 5 * 1024 * 1024) {
        throw Exception('Ukuran foto profil maksimal 5 MB.');
      }

      final mime = picked.mimeType?.toLowerCase();
      if (mime == 'image/png' || mime == 'image/webp') {
        _photoContentType = mime!;
      } else if (mime == 'image/jpeg') {
        _photoContentType = mime!;
      } else {
        final extension = picked.name.split('.').last.toLowerCase();
        _photoContentType = extension == 'png'
            ? 'image/png'
            : extension == 'webp'
                ? 'image/webp'
                : 'image/jpeg';
      }

      await prefs.remove(pendingKey);
      setState(() {
        photo = bytes;
        photoChanged = true;
      });
    } on PlatformException catch (error) {
      await prefs.remove(pendingKey);
      debugPrint('Foto profil: ${error.code} ${error.message}');
      if (!mounted) return;
      TopAlert.error(
        context,
        error.code.toLowerCase().contains('denied')
            ? 'Izin kamera/galeri ditolak. Aktifkan izin di pengaturan HP.'
            : 'Gagal memilih foto (${error.code}). Silakan coba lagi.',
      );
    } catch (error) {
      await prefs.remove(pendingKey);
      debugPrint('Gagal memilih foto profil: $error');
      if (mounted) TopAlert.error(context, 'Foto gagal diproses. $error');
    }
  }

  // =========================================================
  // SIMPAN NAMA DAN FOTO KE SUPABASE

  // =========================================================

  Future<void> _save() async {
    if (saving) return;

    final name = nameController.text.trim();
    final current = user;

    if (current == null) {
      TopAlert.error(context, 'Sesi tidak ditemukan. Silakan login kembali.');
      return;
    }
    if (name.isEmpty) {
      TopAlert.error(context, 'Nama tidak boleh kosong.');
      return;
    }

    final nameChanged = name != widget.initialName.trim();
    if (!nameChanged && !photoChanged) {
      Navigator.pop(context, false);
      return;
    }

    FocusScope.of(context).unfocus();
    setState(() => saving = true);

    String? uploadedPath;
    try {
      final updates = <String, dynamic>{};
      if (nameChanged) updates['full_name'] = name;

      if (photoChanged) {
        if (photo == null) {
          updates['avatar_path'] = null;
        } else {
          if (photo!.isEmpty) throw Exception('File foto kosong.');
          if (photo!.length > 5 * 1024 * 1024) {
            throw Exception('Ukuran foto profil maksimal 5 MB.');
          }

          // Path unik mencegah foto lama tertimpa sebelum perubahan profil
          // berhasil disimpan di tabel profiles.
          uploadedPath =
              '${current.id}/avatar_${DateTime.now().microsecondsSinceEpoch}';

          await client.storage.from('profile-photos').uploadBinary(
            uploadedPath,
            photo!,
            fileOptions: FileOptions(
              cacheControl: '3600',
              upsert: false,
              contentType: _photoContentType,
            ),
          );
          updates['avatar_path'] = uploadedPath;
        }
      }

      final updatedRows = await client
          .from('profiles')
          .update(updates)
          .eq('id', current.id)
          .select('id, full_name, avatar_path');

      if (updatedRows.isEmpty) {
        if (uploadedPath != null) {
          try {
            await client.storage.from('profile-photos').remove([uploadedPath]);
          } catch (_) {}
        }
        throw Exception(
          'Baris profil tidak ditemukan atau izin UPDATE belum benar. '
          'Pastikan SQL Supabase untuk full_name dan avatar_path sudah dijalankan.',
        );
      }

      final saved = Map<String, dynamic>.from(updatedRows.first);
      if (nameChanged && saved['full_name']?.toString().trim() != name) {
        throw Exception('Nama yang tersimpan tidak sama dengan input.');
      }
      if (photoChanged && saved['avatar_path']?.toString() != uploadedPath) {
        if (uploadedPath != null) {
          try {
            await client.storage.from('profile-photos').remove([uploadedPath]);
          } catch (_) {}
        }
        throw Exception('Lokasi foto profil gagal disimpan ke database.');
      }

      // Setelah path baru sudah tercatat, file lama boleh dibersihkan.
      final oldPath = widget.initialPhotoPath;
      if (photoChanged && oldPath != null && oldPath.isNotEmpty && oldPath != uploadedPath) {
        try {
          await client.storage.from('profile-photos').remove([oldPath]);
        } catch (error) {
          debugPrint('Foto lama gagal dibersihkan: $error');
        }
      }

      if (!mounted) return;
      Navigator.pop(context, true);
    } on StorageException catch (error) {
      if (uploadedPath != null) {
        try {
          await client.storage.from('profile-photos').remove([uploadedPath]);
        } catch (_) {}
      }
      debugPrint('Storage foto profil gagal: ${error.message}');
      if (mounted) {
        setState(() => saving = false);
        TopAlert.error(context, 'Foto gagal disimpan ke Supabase: ${error.message}');
      }
    } on PostgrestException catch (error) {
      if (uploadedPath != null) {
        try {
          await client.storage.from('profile-photos').remove([uploadedPath]);
        } catch (_) {}
      }
      debugPrint('Database profil gagal: ${error.code} ${error.message}');
      if (mounted) {
        setState(() => saving = false);
        TopAlert.error(context, 'Profil gagal disimpan (${error.code}): ${error.message}');
      }
    } catch (error) {
      if (uploadedPath != null) {
        try {
          await client.storage.from('profile-photos').remove([uploadedPath]);
        } catch (_) {}
      }
      debugPrint('Gagal memperbarui profil: $error');
      if (mounted) {
        setState(() => saving = false);
        TopAlert.error(
          context,
          error.toString().replaceFirst('Exception: ', ''),
        );
      }
    }
  }

  // =========================================================
  // TAMPILAN EDIT PROFIL
  // =========================================================

  @override
  Widget build(BuildContext context) {
    final email = user?.email ?? 'Email tidak tersedia';

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 6, 8, 0),
              child: Row(
                children: [
                  IconButton(
                    onPressed: saving ? null : () => Navigator.pop(context),
                    icon: const Icon(
                      CupertinoIcons.back,
                      color: AppColors.text,
                    ),
                  ),
                  const Expanded(
                    child: Text(
                      'Edit Profil',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: AppColors.text,
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(width: 48),
                ],
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(
                  PageStyle.horizontalPadding,
                  24,
                  PageStyle.horizontalPadding,
                  24,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Center(
                      child: GestureDetector(
                        onTap: saving ? null : _pickPhoto,
                        child: Stack(
                          clipBehavior: Clip.none,
                          children: [
                            _Avatar(bytes: photo, size: 112),
                            Positioned(
                              right: 0,
                              bottom: 0,
                              child: Container(
                                width: 34,
                                height: 34,
                                decoration: BoxDecoration(
                                  color: AppColors.primary,
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: AppColors.background,
                                    width: 2,
                                  ),
                                ),
                                child: const Icon(
                                  CupertinoIcons.pencil,
                                  color: Colors.white,
                                  size: 16,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 32),
                    const _FieldLabel('Nama'),
                    const SizedBox(height: 8),
                    TextField(
                      controller: nameController,
                      enabled: !saving,
                      textCapitalization: TextCapitalization.words,
                      style: const TextStyle(
                        color: AppColors.text,
                        fontSize: 14,
                      ),
                      decoration: const InputDecoration(
                        hintText: 'Masukkan nama',
                      ),
                    ),
                    const SizedBox(height: 22),
                    Row(
                      children: [
                        const Expanded(child: _FieldLabel('Email')),
                        if (emailVerified)
                          const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                CupertinoIcons.checkmark_seal_fill,
                                color: AppColors.success,
                                size: 16,
                              ),
                              SizedBox(width: 5),
                              Text(
                                'Terverifikasi',
                                style: TextStyle(
                                  color: AppColors.success,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 15,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.surface.withValues(alpha: 0.6),
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: AppColors.border),
                      ),
                      child: Text(
                        email,
                        style: const TextStyle(
                          color: AppColors.muted,
                          fontSize: 14,
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'Email diubah lewat menu Akun & Keamanan.',
                      style: TextStyle(color: AppColors.muted, fontSize: 11),
                    ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                PageStyle.horizontalPadding,
                8,
                PageStyle.horizontalPadding,
                16,
              ),
              child: SizedBox(
                width: double.infinity,
                height: 52,
                child: ElevatedButton(
                  onPressed: saving ? null : _save,
                  child: saving
                      ? const IosSpinner(color: Colors.white, size: 20)
                      : const Text(
                          'Perbarui',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FieldLabel extends StatelessWidget {
  final String text;

  const _FieldLabel(this.text);

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: const TextStyle(
        color: AppColors.text,
        fontSize: 13,
        fontWeight: FontWeight.w700,
      ),
    );
  }
}

/// Popup konfirmasi keluar akun.
Future<bool> showLogoutDialog(
  BuildContext context, {
  required String roleLabel,
}) async {
  final result = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (dialogContext) {
      return IosAlertDialog(
        backgroundColor: AppColors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: const BorderSide(color: AppColors.border),
        ),
        titlePadding: const EdgeInsets.fromLTRB(22, 22, 22, 8),
        contentPadding: EdgeInsets.zero,
        actionsPadding: const EdgeInsets.fromLTRB(22, 18, 22, 20),
        title: Row(
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: AppColors.danger.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(18),
              ),
              child: const Icon(
                CupertinoIcons.square_arrow_right,
                color: AppColors.danger,
                size: 21,
              ),
            ),
            const SizedBox(width: 13),
            const Expanded(
              child: Text(
                'Keluar dari akun?',
                style: TextStyle(
                  color: AppColors.text,
                  fontSize: 17,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        ),
        content: const SizedBox.shrink(),
        actions: [
          Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 46,
                  child: OutlinedButton(
                    onPressed: () => Navigator.pop(dialogContext, false),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.text,
                      side: const BorderSide(color: AppColors.border),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(18),
                      ),
                    ),
                    child: const Text(
                      'Batal',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: SizedBox(
                  height: 46,
                  child: ElevatedButton.icon(
                    onPressed: () => Navigator.pop(dialogContext, true),
                    icon: const Icon(
                      CupertinoIcons.square_arrow_right,
                      size: 16,
                    ),
                    label: const Text(
                      'Logout',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.danger,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(18),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      );
    },
  );

  return result == true;
}
