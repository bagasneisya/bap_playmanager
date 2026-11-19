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
    if (!mounted) return;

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
      backgroundColor: const Color(0xFF030B18),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 18, 16, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildHeader(),
              const SizedBox(height: 17),
              _buildProfileCard(),
              const SizedBox(height: 13),
              const Text(
                'Ubah username dan sandi',
                style: TextStyle(
                  color: Color(0xFFF1F5F9),
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 12),
              _buildInfoBox(),
              const SizedBox(height: 13),
              _buildAccountForm(),
              const SizedBox(height: 13),
              _buildActionButtons(),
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
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Image.asset(
              'assets/img/logo1.png',
              width: 48,
              height: 39,
              fit: BoxFit.contain,
            ),
            const Spacer(),
            Container(
              padding: const EdgeInsets.symmetric(
                horizontal: 10,
                vertical: 5,
              ),
              decoration: BoxDecoration(
                color: const Color(0xFF10345D),
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Text(
                'ADMIN',
                style: TextStyle(
                  color: Color(0xFF00D9FF),
                  fontSize: 9,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        const Text(
          'Akun Admin',
          style: TextStyle(
            color: Color(0xFFF1F5F9),
            fontSize: 21,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 4),
        const Text(
          'Kelola identitas dan keamanan akun Anda.',
          style: TextStyle(
            color: Color(0xFF8498B3),
            fontSize: 10,
          ),
        ),
      ],
    );
  }

  Widget _buildProfileCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(
        horizontal: 12,
        vertical: 12,
      ),
      decoration: BoxDecoration(
        color: const Color(0xFF0B1728),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: const Color(0xFF20334C),
        ),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.person_outline_rounded,
            color: Color(0xFF00D9FF),
            size: 22,
          ),
          const SizedBox(width: 10),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'admin.bap@gmail.com',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: Color(0xFFE8EEF7),
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                SizedBox(height: 4),
                Text(
                  'Akun Admin · BAP PlayManager',
                  style: TextStyle(
                    color: Color(0xFF8498B3),
                    fontSize: 9,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          InkWell(
            onTap: konfirmasiLogout,
            borderRadius: BorderRadius.circular(7),
            child: Container(
              padding: const EdgeInsets.symmetric(
                horizontal: 13,
                vertical: 7,
              ),
              decoration: BoxDecoration(
                color: const Color(0xFF29111D),
                borderRadius: BorderRadius.circular(7),
                border: Border.all(
                  color: const Color(0xFF70243A),
                ),
              ),
              child: const Text(
                'Logout',
                style: TextStyle(
                  color: Color(0xFFFF647D),
                  fontSize: 9,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildInfoBox() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(
        horizontal: 11,
        vertical: 10,
      ),
      decoration: BoxDecoration(
        color: const Color(0xFF112F53),
        borderRadius: BorderRadius.circular(9),
      ),
      child: const Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Icons.info_outline_rounded,
            color: Color(0xFF00D9FF),
            size: 15,
          ),
          SizedBox(width: 9),
          Expanded(
            child: Text(
              'Konfirmasi username dan sandi lama sebelum '
              'menyimpan perubahan akun.',
              style: TextStyle(
                color: Color(0xFF91A9C7),
                fontSize: 9,
                height: 1.6,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAccountForm() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Konfirmasi akun lama',
          style: TextStyle(
            color: Color(0xFFE8EEF7),
            fontSize: 12,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 12),
        _buildInputLabel('Email lama'),
        const SizedBox(height: 6),
        _buildTextField(
          controller: emailLamaController,
          hint: 'Masukkan email lama',
          icon: Icons.search_rounded,
          keyboardType: TextInputType.emailAddress,
        ),
        const SizedBox(height: 12),
        _buildInputLabel('Password lama'),
        const SizedBox(height: 6),
        _buildTextField(
          controller: passwordLamaController,
          hint: 'Masukkan password lama',
          obscureText: obscurePasswordLama,
          suffix: _visibilityButton(
            obscurePasswordLama,
            () {
              setState(() {
                obscurePasswordLama = !obscurePasswordLama;
              });
            },
          ),
        ),
        const SizedBox(height: 13),
        Divider(
          color: const Color(0xFF20334C).withValues(alpha: 0.9),
          height: 1,
        ),
        const SizedBox(height: 13),
        const Text(
          'Data akun baru',
          style: TextStyle(
            color: Color(0xFFE8EEF7),
            fontSize: 12,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 12),
        _buildInputLabel('Email baru'),
        const SizedBox(height: 6),
        _buildTextField(
          controller: emailBaruController,
          hint: 'Masukkan email baru',
          icon: Icons.person_outline_rounded,
          keyboardType: TextInputType.emailAddress,
        ),
        const SizedBox(height: 12),
        _buildInputLabel('Password baru'),
        const SizedBox(height: 6),
        _buildTextField(
          controller: passwordBaruController,
          hint: 'Masukkan password baru',
          obscureText: obscurePasswordBaru,
          suffix: _visibilityButton(
            obscurePasswordBaru,
            () {
              setState(() {
                obscurePasswordBaru = !obscurePasswordBaru;
              });
            },
          ),
        ),
        const SizedBox(height: 6),
        const Text(
          'Gunakan minimal 8 karakter, gabungan huruf dan angka.',
          style: TextStyle(
            color: Color(0xFF8498B3),
            fontSize: 8,
          ),
        ),
        const SizedBox(height: 12),
        _buildInputLabel('Konfirmasi password baru'),
        const SizedBox(height: 6),
        _buildTextField(
          controller: konfirmasiPasswordController,
          hint: 'Ulangi password baru',
          obscureText: obscureKonfirmasiPassword,
          suffix: _visibilityButton(
            obscureKonfirmasiPassword,
            () {
              setState(() {
                obscureKonfirmasiPassword = !obscureKonfirmasiPassword;
              });
            },
          ),
        ),
        const SizedBox(height: 12),
        const Text(
          'Perubahan hanya disimpan jika username dan sandi lama '
          'sesuai serta konfirmasi sandi baru cocok.',
          style: TextStyle(
            color: Color(0xFF8498B3),
            fontSize: 8,
            height: 1.6,
          ),
        ),
      ],
    );
  }

  Widget _buildInputLabel(String label) {
    return Text(
      label,
      style: const TextStyle(
        color: Color(0xFF9BAEC6),
        fontSize: 9,
        fontWeight: FontWeight.w600,
      ),
    );
  }

  Widget _buildTextField({
    required TextEditingController controller,
    required String hint,
    IconData? icon,
    bool obscureText = false,
    TextInputType keyboardType = TextInputType.text,
    Widget? suffix,
  }) {
    return SizedBox(
      height: 42,
      child: TextField(
        controller: controller,
        obscureText: obscureText,
        keyboardType: keyboardType,
        style: const TextStyle(
          color: Color(0xFFE8EEF7),
          fontSize: 10,
        ),
        cursorColor: const Color(0xFF00D9FF),
        decoration: InputDecoration(
          hintText: hint,
          hintStyle: const TextStyle(
            color: Color(0xFF60748F),
            fontSize: 9,
          ),
          prefixIcon: icon == null
              ? null
              : Icon(
                  icon,
                  color: const Color(0xFF8498B3),
                  size: 15,
                ),
          suffixIcon: suffix,
          suffixIconConstraints: const BoxConstraints(
            minWidth: 38,
            minHeight: 38,
          ),
          prefixIconConstraints: const BoxConstraints(
            minWidth: 36,
            minHeight: 38,
          ),
          filled: true,
          fillColor: const Color(0xFF081321),
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 10,
            vertical: 10,
          ),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: const BorderSide(
              color: Color(0xFF20334C),
            ),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: const BorderSide(
              color: Color(0xFF20334C),
            ),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: const BorderSide(
              color: Color(0xFF00AFFF),
              width: 1.2,
            ),
          ),
        ),
      ),
    );
  }

  Widget _visibilityButton(
    bool obscure,
    VoidCallback onPressed,
  ) {
    return IconButton(
      onPressed: onPressed,
      padding: EdgeInsets.zero,
      icon: Icon(
        obscure ? Icons.visibility_off_outlined : Icons.visibility_outlined,
        color: const Color(0xFF8498B3),
        size: 15,
      ),
    );
  }

  Widget _buildActionButtons() {
    return Row(
      children: [
        Expanded(
          child: SizedBox(
            height: 40,
            child: ElevatedButton.icon(
              onPressed: simpanPerubahan,
              icon: const Icon(
                Icons.check_rounded,
                size: 14,
              ),
              label: const Text(
                'Simpan',
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                ),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF087DFF),
                foregroundColor: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(9),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 9),
        Expanded(
          child: SizedBox(
            height: 40,
            child: OutlinedButton(
              onPressed: resetForm,
              style: OutlinedButton.styleFrom(
                backgroundColor: const Color(0xFF12243B),
                foregroundColor: const Color(0xFFE8EEF7),
                side: const BorderSide(
                  color: Color(0xFF20334C),
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(9),
                ),
              ),
              child: const Text(
                'Batal',
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
