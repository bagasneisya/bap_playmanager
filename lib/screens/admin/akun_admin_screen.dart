import 'package:flutter/material.dart';
import '../../theme/app_colors.dart';

class AkunAdminScreen extends StatefulWidget {
  const AkunAdminScreen({super.key});

  @override
  State<AkunAdminScreen> createState() => _AkunAdminScreenState();
}

class _AkunAdminScreenState extends State<AkunAdminScreen> {
  final TextEditingController emailLamaController = TextEditingController();

  final TextEditingController passwordLamaController = TextEditingController();

  final TextEditingController emailBaruController = TextEditingController();

  final TextEditingController passwordBaruController = TextEditingController();

  final TextEditingController konfirmasiPasswordController =
      TextEditingController();

  bool obscurePasswordLama = true;
  bool obscurePasswordBaru = true;
  bool obscureKonfirmasiPassword = true;

  @override
  void dispose() {
    emailLamaController.dispose();
    passwordLamaController.dispose();
    emailBaruController.dispose();
    passwordBaruController.dispose();
    konfirmasiPasswordController.dispose();
    super.dispose();
  }

  void resetForm() {
    emailLamaController.clear();
    passwordLamaController.clear();
    emailBaruController.clear();
    passwordBaruController.clear();
    konfirmasiPasswordController.clear();
    FocusScope.of(context).unfocus();
  }

  void showMessage(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: AppColors.surfaceLight,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  void simpanPerubahan() {
    showMessage(
      'Fitur perubahan akun akan dihubungkan ke Supabase.',
    );
  }

  void konfirmasiLogout() {
    showDialog(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          backgroundColor: AppColors.surface,
          title: const Text(
            'Keluar dari akun?',
            style: TextStyle(color: AppColors.text),
          ),
          content: const Text(
            'Apakah kamu yakin ingin keluar dari akun Admin?',
            style: TextStyle(color: AppColors.muted),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text(
                'Batal',
                style: TextStyle(color: AppColors.muted),
              ),
            ),
            TextButton(
              onPressed: () {
                Navigator.pop(dialogContext);
                showMessage(
                  'Fitur logout akan dihubungkan ke Supabase.',
                );
              },
              child: const Text(
                'Logout',
                style: TextStyle(color: AppColors.danger),
              ),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 22, 20, 30),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildHeader(),
              const SizedBox(height: 22),
              _buildProfileCard(),
              const SizedBox(height: 24),
              _buildSectionTitle(
                'Ubah username dan sandi',
                'Perbarui informasi login akun Admin.',
              ),
              const SizedBox(height: 17),
              _buildAccountForm(),
              const SizedBox(height: 20),
              _buildActionButtons(),
              const SizedBox(height: 20),
              _buildFooterInfo(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeader() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: AppColors.primary.withValues(alpha: 0.13),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(
                Icons.manage_accounts_rounded,
                color: AppColors.cyan,
                size: 23,
              ),
            ),
            const Spacer(),
            Container(
              padding: const EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 7,
              ),
              decoration: BoxDecoration(
                color: AppColors.primary.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(30),
                border: Border.all(
                  color: AppColors.primary.withValues(alpha: 0.25),
                ),
              ),
              child: const Row(
                children: [
                  Icon(
                    Icons.shield_rounded,
                    color: AppColors.cyan,
                    size: 14,
                  ),
                  SizedBox(width: 6),
                  Text(
                    'ADMIN',
                    style: TextStyle(
                      color: AppColors.cyan,
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 19),
        const Text(
          'Akun Admin',
          style: TextStyle(
            color: AppColors.text,
            fontSize: 25,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 6),
        const Text(
          'Kelola identitas dan keamanan akun Anda.',
          style: TextStyle(
            color: AppColors.muted,
            fontSize: 12,
            height: 1.5,
          ),
        ),
      ],
    );
  }

  Widget _buildProfileCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(17),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [
            Color(0xFF0B3260),
            Color(0xFF10243B),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: AppColors.primary.withValues(alpha: 0.35),
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(
              color: AppColors.primary.withValues(alpha: 0.25),
              borderRadius: BorderRadius.circular(15),
            ),
            child: const Icon(
              Icons.person_rounded,
              color: Colors.white,
              size: 29,
            ),
          ),
          const SizedBox(width: 13),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'admin.bap@gmail.com',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                SizedBox(height: 5),
                Text(
                  'Akun Admin · BAP PlayManager',
                  style: TextStyle(
                    color: Colors.white70,
                    fontSize: 11,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 5),
          InkWell(
            onTap: konfirmasiLogout,
            borderRadius: BorderRadius.circular(10),
            child: Container(
              padding: const EdgeInsets.symmetric(
                horizontal: 10,
                vertical: 9,
              ),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.10),
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Column(
                children: [
                  Icon(
                    Icons.logout_rounded,
                    color: Colors.white,
                    size: 18,
                  ),
                  SizedBox(height: 4),
                  Text(
                    'Logout',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 10,
                      fontWeight: FontWeight.w600,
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

  Widget _buildSectionTitle(String title, String subtitle) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: const TextStyle(
            color: AppColors.text,
            fontSize: 17,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 5),
        Text(
          subtitle,
          style: const TextStyle(
            color: AppColors.muted,
            fontSize: 11,
          ),
        ),
      ],
    );
  }

  Widget _buildAccountForm() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(17),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildFormHeading(
            Icons.lock_outline_rounded,
            'Konfirmasi akun lama',
          ),
          const SizedBox(height: 16),
          _buildInputLabel('Email lama'),
          const SizedBox(height: 8),
          _buildTextField(
            controller: emailLamaController,
            hint: 'Masukkan email lama',
            icon: Icons.email_outlined,
            keyboardType: TextInputType.emailAddress,
          ),
          const SizedBox(height: 16),
          _buildInputLabel('Password lama'),
          const SizedBox(height: 8),
          _buildTextField(
            controller: passwordLamaController,
            hint: 'Masukkan password lama',
            icon: Icons.lock_outline_rounded,
            obscureText: obscurePasswordLama,
            suffix: IconButton(
              onPressed: () {
                setState(() {
                  obscurePasswordLama = !obscurePasswordLama;
                });
              },
              icon: Icon(
                obscurePasswordLama
                    ? Icons.visibility_off_outlined
                    : Icons.visibility_outlined,
                color: AppColors.muted,
                size: 19,
              ),
            ),
          ),
          const SizedBox(height: 22),
          Divider(color: AppColors.border.withValues(alpha: 0.8)),
          const SizedBox(height: 18),
          _buildFormHeading(
            Icons.edit_note_rounded,
            'Data akun baru',
          ),
          const SizedBox(height: 16),
          _buildInputLabel('Email baru'),
          const SizedBox(height: 8),
          _buildTextField(
            controller: emailBaruController,
            hint: 'Masukkan email baru',
            icon: Icons.email_outlined,
            keyboardType: TextInputType.emailAddress,
          ),
          const SizedBox(height: 16),
          _buildInputLabel('Password baru'),
          const SizedBox(height: 8),
          _buildTextField(
            controller: passwordBaruController,
            hint: 'Masukkan password baru',
            icon: Icons.lock_outline_rounded,
            obscureText: obscurePasswordBaru,
            suffix: IconButton(
              onPressed: () {
                setState(() {
                  obscurePasswordBaru = !obscurePasswordBaru;
                });
              },
              icon: Icon(
                obscurePasswordBaru
                    ? Icons.visibility_off_outlined
                    : Icons.visibility_outlined,
                color: AppColors.muted,
                size: 19,
              ),
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'Gunakan minimal 8 karakter, gabungan huruf dan angka.',
            style: TextStyle(
              color: AppColors.muted,
              fontSize: 10,
              height: 1.5,
            ),
          ),
          const SizedBox(height: 16),
          _buildInputLabel('Konfirmasi password baru'),
          const SizedBox(height: 8),
          _buildTextField(
            controller: konfirmasiPasswordController,
            hint: 'Ulangi password baru',
            icon: Icons.verified_user_outlined,
            obscureText: obscureKonfirmasiPassword,
            suffix: IconButton(
              onPressed: () {
                setState(() {
                  obscureKonfirmasiPassword = !obscureKonfirmasiPassword;
                });
              },
              icon: Icon(
                obscureKonfirmasiPassword
                    ? Icons.visibility_off_outlined
                    : Icons.visibility_outlined,
                color: AppColors.muted,
                size: 19,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFormHeading(IconData icon, String title) {
    return Row(
      children: [
        Icon(
          icon,
          color: AppColors.cyan,
          size: 19,
        ),
        const SizedBox(width: 9),
        Text(
          title,
          style: const TextStyle(
            color: AppColors.text,
            fontSize: 13,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    );
  }

  Widget _buildInputLabel(String label) {
    return Text(
      label,
      style: const TextStyle(
        color: AppColors.text,
        fontSize: 12,
        fontWeight: FontWeight.w600,
      ),
    );
  }

  Widget _buildTextField({
    required TextEditingController controller,
    required String hint,
    required IconData icon,
    bool obscureText = false,
    TextInputType keyboardType = TextInputType.text,
    Widget? suffix,
  }) {
    return TextField(
      controller: controller,
      obscureText: obscureText,
      keyboardType: keyboardType,
      style: const TextStyle(
        color: AppColors.text,
        fontSize: 12,
      ),
      cursorColor: AppColors.cyan,
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: const TextStyle(
          color: AppColors.muted,
          fontSize: 11,
        ),
        prefixIcon: Icon(
          icon,
          color: AppColors.muted,
          size: 18,
        ),
        suffixIcon: suffix,
        filled: true,
        fillColor: const Color(0xFF0B1728),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 13,
          vertical: 15,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(11),
          borderSide: BorderSide(color: AppColors.border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(11),
          borderSide: BorderSide(color: AppColors.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(11),
          borderSide: const BorderSide(
            color: AppColors.cyan,
            width: 1.3,
          ),
        ),
      ),
    );
  }

  Widget _buildActionButtons() {
    return Row(
      children: [
        Expanded(
          child: OutlinedButton(
            onPressed: resetForm,
            style: OutlinedButton.styleFrom(
              foregroundColor: AppColors.text,
              side: BorderSide(color: AppColors.border),
              padding: const EdgeInsets.symmetric(vertical: 15),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: const Text(
              'Batal',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: ElevatedButton(
            onPressed: simpanPerubahan,
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
              elevation: 0,
              padding: const EdgeInsets.symmetric(vertical: 15),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: const Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.save_outlined, size: 17),
                SizedBox(width: 7),
                Text(
                  'Simpan',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildFooterInfo() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFF10243B),
        borderRadius: BorderRadius.circular(13),
        border: Border.all(
          color: AppColors.border,
        ),
      ),
      child: const Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Icons.info_outline_rounded,
            color: AppColors.cyan,
            size: 18,
          ),
          SizedBox(width: 10),
          Expanded(
            child: Text(
              'Perubahan hanya disimpan jika username dan '
              'sandi lama sesuai serta konfirmasi sandi baru cocok.',
              style: TextStyle(
                color: AppColors.muted,
                fontSize: 10,
                height: 1.6,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
