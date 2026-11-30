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
import '../widgets/logout_dialog.dart';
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
  bool savingName = false;

  late String fullName = widget.roleLabel;
  Uint8List? photoBytes;

  String get email => client.auth.currentUser?.email ?? 'Email tidak tersedia';

  String get _photoKey => 'profile_photo_${client.auth.currentUser?.id}';

  @override
  void initState() {
    super.initState();
    _loadProfile();
    _loadPhoto();
  }

  // =========================================================
  // DATA PROFIL
  // =========================================================

  Future<void> _loadProfile() async {
    final user = client.auth.currentUser;
    if (user == null) return;

    try {
      final data = await client
          .from('profiles')
          .select('full_name')
          .eq('id', user.id)
          .maybeSingle();

      final name = data?['full_name']?.toString().trim() ?? '';

      if (!mounted) return;

      setState(() {
        fullName = name.isEmpty ? widget.roleLabel : name;
      });
    } catch (error) {
      debugPrint('Gagal membaca profil kasir: $error');

      if (mounted) {
        TopAlert.error(context, 'Gagal memuat profil. Periksa koneksi.');
      }
    }
  }

  Future<void> _loadPhoto() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final encoded = prefs.getString(_photoKey);

      if (encoded == null || encoded.isEmpty) return;

      if (!mounted) return;

      setState(() => photoBytes = base64Decode(encoded));
    } catch (error) {
      debugPrint('Gagal memuat foto profil: $error');
    }
  }

  // =========================================================
  // FOTO PROFIL
  // =========================================================

  Future<void> _pickPhoto() async {
    final choice = await showIosPicker<String>(
      context,
      title: 'Foto Profil',
      options: [
        const MapEntry('gallery', 'Pilih dari Galeri'),
        const MapEntry('camera', 'Ambil Foto'),
        if (photoBytes != null) const MapEntry('remove', 'Hapus Foto'),
      ],
    );

    if (choice == null || !mounted) return;

    try {
      final prefs = await SharedPreferences.getInstance();

      if (choice == 'remove') {
        await prefs.remove(_photoKey);

        if (!mounted) return;

        setState(() => photoBytes = null);
        TopAlert.success(context, 'Foto profil berhasil dihapus.');
        return;
      }

      // Foto dikecilkan lalu disimpan langsung di penyimpanan aplikasi
      // (tanpa membuat file), sehingga tidak bergantung pada izin folder.
      final picked = await ImagePicker().pickImage(
        source: choice == 'camera' ? ImageSource.camera : ImageSource.gallery,
        maxWidth: 600,
        maxHeight: 600,
        imageQuality: 80,
      );

      if (picked == null) return;

      final bytes = await picked.readAsBytes();

      await prefs.setString(_photoKey, base64Encode(bytes));

      if (!mounted) return;

      setState(() => photoBytes = bytes);
      TopAlert.success(context, 'Foto profil berhasil diperbarui.');
    } on PlatformException catch (error) {
      debugPrint('Foto profil PlatformException: ${error.code} ${error.message}');

      if (!mounted) return;

      final code = error.code.toLowerCase();

      TopAlert.error(
        context,
        code.contains('denied')
            ? 'Izin kamera/galeri ditolak. Aktifkan izin di pengaturan HP.'
            : 'Gagal mengubah foto profil (${error.code}).',
      );
    } catch (error) {
      debugPrint('Gagal mengubah foto profil: $error');

      if (mounted) {
        TopAlert.error(
          context,
          'Gagal mengubah foto profil (${error.runtimeType}).',
        );
      }
    }
  }

  // =========================================================
  // UBAH NAMA
  // =========================================================

  Future<void> _editName() async {
    final controller = TextEditingController(
      text: fullName == widget.roleLabel ? '' : fullName,
    );

    final newName = await showDialog<String>(
      context: context,
      builder: (dialogContext) {
        return IosAlertDialog(
          backgroundColor: AppColors.surface,
          title: const Text(
            'Ubah Nama',
            style: TextStyle(
              color: AppColors.text,
              fontSize: 17,
              fontWeight: FontWeight.bold,
            ),
          ),
          content: TextField(
            controller: controller,
            autofocus: true,
            textCapitalization: TextCapitalization.words,
            style: const TextStyle(color: AppColors.text, fontSize: 14),
            decoration: const InputDecoration(
              hintText: 'Masukkan nama lengkap',
            ),
          ),
          actions: [
            Row(
              children: [
                Expanded(
                  child: SizedBox(
                    height: 46,
                    child: OutlinedButton(
                      onPressed: () => Navigator.pop(dialogContext),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.text,
                        side: const BorderSide(color: AppColors.border),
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
                    child: ElevatedButton(
                      onPressed: () {
                        final text = controller.text.trim();

                        if (text.isEmpty) {
                          TopAlert.error(
                            dialogContext,
                            'Nama tidak boleh kosong.',
                          );
                          return;
                        }

                        Navigator.pop(dialogContext, text);
                      },
                      child: const Text(
                        'Simpan',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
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

    controller.dispose();

    if (newName == null || newName == fullName || !mounted) return;

    final user = client.auth.currentUser;

    if (user == null) {
      TopAlert.error(context, 'Sesi tidak ditemukan.');
      return;
    }

    setState(() => savingName = true);

    try {
      await client
          .from('profiles')
          .update({'full_name': newName}).eq('id', user.id);

      if (!mounted) return;

      setState(() => fullName = newName);
      TopAlert.success(context, 'Nama berhasil diperbarui.');
    } catch (error) {
      debugPrint('Gagal mengubah nama: $error');

      if (mounted) {
        TopAlert.error(context, 'Gagal mengubah nama. Coba lagi.');
      }
    } finally {
      if (mounted) setState(() => savingName = false);
    }
  }

  // =========================================================
  // LOGOUT
  // =========================================================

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
  // TAMPILAN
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
                  const SizedBox(height: PageStyle.sectionGap),
                  _emailCard(),
                  const SizedBox(height: PageStyle.sectionGap),
                  const AccountSecuritySections(),
                  const SizedBox(height: PageStyle.sectionGap),
                  SizedBox(
                    width: double.infinity,
                    height: 48,
                    child: OutlinedButton.icon(
                      onPressed: isLoggingOut ? null : _confirmLogout,
                      icon: isLoggingOut
                          ? const IosSpinner(
                              color: AppColors.danger,
                              size: 18,
                            )
                          : const Icon(
                              CupertinoIcons.square_arrow_right,
                              size: 18,
                            ),
                      label: Text(
                        isLoggingOut ? 'Memproses...' : 'Keluar dari Akun',
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.danger,
                        side: BorderSide(
                          color: AppColors.danger.withValues(alpha: 0.55),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  BoxDecoration _cardDecoration() {
    return BoxDecoration(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(18),
      border: Border.all(color: AppColors.border),
    );
  }

  Widget _profileCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 22),
      decoration: _cardDecoration(),
      child: Column(
        children: [
          GestureDetector(
            onTap: _pickPhoto,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Container(
                  width: 96,
                  height: 96,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: AppColors.primary.withValues(alpha: 0.14),
                    border: Border.all(
                      color: AppColors.primary.withValues(alpha: 0.6),
                      width: 2,
                    ),
                    image: photoBytes == null
                        ? null
                        : DecorationImage(
                            image: MemoryImage(photoBytes!),
                            fit: BoxFit.cover,
                          ),
                  ),
                  child: photoBytes == null
                      ? const Icon(
                          CupertinoIcons.person_fill,
                          color: AppColors.cyan,
                          size: 44,
                        )
                      : null,
                ),
                Positioned(
                  right: -2,
                  bottom: -2,
                  child: Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      color: AppColors.primary,
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: AppColors.surface,
                        width: 3,
                      ),
                    ),
                    child: const Icon(
                      CupertinoIcons.camera_fill,
                      color: Colors.white,
                      size: 14,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          GestureDetector(
            onTap: savingName ? null : _editName,
            behavior: HitTestBehavior.opaque,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: Text(
                    fullName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: AppColors.text,
                      fontSize: 19,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                savingName
                    ? const IosSpinner(color: AppColors.muted, size: 16)
                    : const Icon(
                        CupertinoIcons.pencil,
                        color: AppColors.cyan,
                        size: 18,
                      ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
            decoration: BoxDecoration(
              color: AppColors.surfaceLight,
              borderRadius: BorderRadius.circular(18),
            ),
            child: Text(
              widget.roleLabel.toUpperCase(),
              style: const TextStyle(
                color: AppColors.cyan,
                fontSize: 11,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.7,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _emailCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: _cardDecoration(),
      child: Row(
        children: [
          const Icon(
            CupertinoIcons.mail,
            color: AppColors.cyan,
            size: 22,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Email', style: PageStyle.caption),
                const SizedBox(height: 3),
                Text(
                  email,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: PageStyle.body.copyWith(fontWeight: FontWeight.w700),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
