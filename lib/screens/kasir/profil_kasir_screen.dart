import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../services/bukti_foto_picker.dart';
import '../../services/supabase_services.dart';
import '../../theme/app_colors.dart';
import '../../theme/page_style.dart';
import '../../widgets/account_security.dart';
import '../../widgets/ios_widgets.dart';
import '../../widgets/logout_dialog.dart';
import '../../widgets/page_header.dart';
import '../../widgets/top_alert.dart';
import '../login_screen.dart';

class ProfilKasirScreen extends StatefulWidget {
  const ProfilKasirScreen({super.key});

  @override
  State<ProfilKasirScreen> createState() => _ProfilKasirScreenState();
}

class _ProfilKasirScreenState extends State<ProfilKasirScreen> {
  final SupabaseClient client = Supabase.instance.client;

  bool isLoggingOut = false;
  bool savingName = false;

  String fullName = 'Kasir';
  File? photo;

  String get email => client.auth.currentUser?.email ?? 'Email tidak tersedia';

  String get _photoKey => 'kasir_photo_${client.auth.currentUser?.id}';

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
        fullName = name.isEmpty ? 'Kasir' : name;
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
      final path = prefs.getString(_photoKey);

      if (path == null) return;

      final file = File(path);

      if (!await file.exists()) return;

      if (!mounted) return;

      setState(() => photo = file);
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
        if (photo != null) const MapEntry('remove', 'Hapus Foto'),
      ],
    );

    if (choice == null || !mounted) return;

    try {
      final prefs = await SharedPreferences.getInstance();

      if (choice == 'remove') {
        final old = photo;
        await prefs.remove(_photoKey);

        if (old != null) {
          await FileImage(old).evict();
          if (await old.exists()) await old.delete();
        }

        if (!mounted) return;

        setState(() => photo = null);
        TopAlert.success(context, 'Foto profil berhasil dihapus.');
        return;
      }

      final picked = choice == 'camera'
          ? await BuktiFotoPicker.ambilDariKamera()
          : await BuktiFotoPicker.pilihDariGaleri();

      if (picked == null) return;

      final dir = await getApplicationDocumentsDirectory();
      final userId = client.auth.currentUser?.id ?? 'kasir';
      final dest = File('${dir.path}/profil_$userId.jpg');

      if (photo != null) await FileImage(photo!).evict();

      await picked.copy(dest.path);
      await FileImage(dest).evict();
      await prefs.setString(_photoKey, dest.path);

      if (!mounted) return;

      setState(() => photo = File(dest.path));
      TopAlert.success(context, 'Foto profil berhasil diperbarui.');
    } catch (error) {
      debugPrint('Gagal mengubah foto profil: $error');

      if (mounted) {
        TopAlert.error(context, 'Gagal mengubah foto profil.');
      }
    }
  }

  // =========================================================
  // UBAH NAMA
  // =========================================================

  Future<void> _editName() async {
    final controller = TextEditingController(
      text: fullName == 'Kasir' ? '' : fullName,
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
      TopAlert.error(context, 'Sesi Kasir tidak ditemukan.');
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

    final yes = await showLogoutDialog(context, roleLabel: 'Kasir');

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
      debugPrint('Logout Kasir gagal: $error');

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
          const PageHeader(
            title: 'Akun Kasir',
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
                    image: photo == null
                        ? null
                        : DecorationImage(
                            image: FileImage(photo!),
                            fit: BoxFit.cover,
                          ),
                  ),
                  child: photo == null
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
            child: const Text(
              'KASIR',
              style: TextStyle(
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
