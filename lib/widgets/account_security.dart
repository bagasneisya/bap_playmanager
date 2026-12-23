import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/services.dart';
import 'package:pinput/pinput.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../services/supabase_services.dart';
import '../theme/app_colors.dart';
import '../theme/page_style.dart';
import 'password_strength.dart';
import 'top_alert.dart';

/// Tahapan proses ubah email menggunakan OTP.
enum _EmailStep { idle, waitingOtp }

/// Bagian "Ubah Email" dan "Ubah Password" yang dipakai bersama oleh
/// halaman Akun Admin dan Akun Kasir.
class AccountSecuritySections extends StatefulWidget {
  final ValueChanged<String>? onEmailChanged;

  const AccountSecuritySections({super.key, this.onEmailChanged});

  @override
  State<AccountSecuritySections> createState() =>
      _AccountSecuritySectionsState();
}

class _AccountSecuritySectionsState extends State<AccountSecuritySections> {
  static final RegExp _emailRegex = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$');
  // Supabase mengirim OTP 8 digit untuk perubahan email dan reset password.
  static const int _otpCodeLength = 8;
  static const double _otpBoxWidth = 29;
  static const double _otpBoxHeight = 54;

  // ---------------------------------------------------------
  // STATE UBAH EMAIL
  // ---------------------------------------------------------

  final TextEditingController emailLamaController = TextEditingController();
  final TextEditingController passwordEmailController = TextEditingController();
  final TextEditingController emailBaruController = TextEditingController();
  final TextEditingController otpEmailController = TextEditingController();

  bool emailOpen = false;
  bool obscurePasswordEmail = true;
  bool emailBusy = false;
  _EmailStep emailStep = _EmailStep.idle;
  int emailResendSeconds = 0;
  Timer? _emailOtpTimer;

  // ---------------------------------------------------------
  // STATE UBAH PASSWORD
  // ---------------------------------------------------------

  final TextEditingController otpController = TextEditingController();
  final TextEditingController passwordBaruController = TextEditingController();
  final TextEditingController konfirmasiPasswordController =
      TextEditingController();

  bool passwordOpen = false;
  bool passwordBusy = false;
  bool otpSent = false;
  int resendSeconds = 0;
  Timer? _otpTimer;
  bool obscurePasswordBaru = true;
  bool obscureKonfirmasiPassword = true;

  String get emailAktif =>
      Supabase.instance.client.auth.currentUser?.email ??
      'Email tidak tersedia';

  // =========================================================
  // SIKLUS HIDUP
  // =========================================================

  @override
  void initState() {
    super.initState();
    _restoreEmailStep();
  }

  @override
  void dispose() {
    _emailOtpTimer?.cancel();
    emailLamaController.dispose();
    passwordEmailController.dispose();
    emailBaruController.dispose();
    otpEmailController.dispose();
    otpController.dispose();
    _otpTimer?.cancel();
    passwordBaruController.dispose();
    konfirmasiPasswordController.dispose();
    super.dispose();
  }

  // =========================================================
  // PESAN
  // =========================================================

  void showMessage(String message) {
    if (!mounted) return;
    TopAlert.error(context, message);
  }

  void showSuccess(String message) {
    if (!mounted) return;
    TopAlert.success(context, message);
  }

  // =========================================================
  // UBAH EMAIL DENGAN OTP
  // =========================================================

  /// Pulihkan tampilan jika aplikasi ditutup ketika OTP email baru menunggu.
  void _restoreEmailStep() {
    final pendingEmail = SupabaseService.currentUser?.newEmail;
    if (pendingEmail == null || pendingEmail.isEmpty) return;
    emailOpen = true;
    emailBaruController.text = pendingEmail;
    emailStep = _EmailStep.waitingOtp;
  }

  void _startEmailResendTimer() {
    _emailOtpTimer?.cancel();
    setState(() => emailResendSeconds = 60);
    _emailOtpTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (emailResendSeconds <= 1) {
        timer.cancel();
        setState(() => emailResendSeconds = 0);
      } else {
        setState(() => emailResendSeconds--);
      }
    });
  }

  /// Tahap 1: cek password akun, lalu minta Supabase mengirim OTP ke email baru.
  Future<void> kirimOtpEmailBaru() async {
    if (emailBusy) return;

    final user = SupabaseService.currentUser;
    final emailLama = user?.email ?? '';
    final password = passwordEmailController.text;
    final emailBaru = emailBaruController.text.trim();

    if (user == null || emailLama.isEmpty) {
      showMessage('Sesi akun tidak ditemukan. Silakan login kembali.');
      return;
    }
    if (password.isEmpty) {
      showMessage('Masukkan password saat ini.');
      return;
    }
    if (emailBaru.isEmpty || !_emailRegex.hasMatch(emailBaru)) {
      showMessage('Masukkan alamat email baru yang valid.');
      return;
    }
    if (emailBaru.toLowerCase() == emailLama.toLowerCase()) {
      showMessage('Email baru tidak boleh sama dengan email saat ini.');
      return;
    }

    setState(() => emailBusy = true);
    FocusScope.of(context).unfocus();

    try {
      // Verifikasi password dengan login ulang menggunakan akun yang sama.
      await SupabaseService.client.auth.signInWithPassword(
        email: emailLama,
        password: password,
      );

      // Meminta Supabase mengirim kode perubahan email ke alamat baru.
      await SupabaseService.updateEmail(newEmail: emailBaru);

      if (!mounted) return;
      otpEmailController.clear();
      setState(() => emailStep = _EmailStep.waitingOtp);
      _startEmailResendTimer();
      showSuccess(
        'Kode OTP dikirim ke $emailBaru. Masukkan kode untuk menyimpan email baru.',
      );
    } on AuthException catch (error) {
      showMessage(_pesanAuth(error));
    } catch (error) {
      debugPrint('Gagal mengirim OTP perubahan email: $error');
      showMessage(
        'Gagal mengirim OTP. Periksa koneksi dan pengaturan email Supabase.',
      );
    } finally {
      if (mounted) setState(() => emailBusy = false);
    }
  }

  /// Tahap 2: verifikasi OTP bertipe emailChange dan pastikan email tersimpan.
  Future<void> verifikasiOtpEmail() async {
    if (emailBusy) return;

    final emailBaru = emailBaruController.text.trim();
    final otp = otpEmailController.text.trim();

    if (emailBaru.isEmpty || !_emailRegex.hasMatch(emailBaru)) {
      showMessage('Alamat email baru tidak valid.');
      return;
    }
    if (!RegExp(r'^[0-9]{8}$').hasMatch(otp)) {
      showMessage('Masukkan 8 digit kode OTP dari email baru.');
      return;
    }

    setState(() => emailBusy = true);
    FocusScope.of(context).unfocus();

    try {
      final verified = await SupabaseService.verifyEmailChangeOtp(
        email: emailBaru,
        token: otp,
      );

      final updatedEmail =
          verified.user?.email ?? SupabaseService.currentUser?.email ?? '';

      if (updatedEmail.toLowerCase() != emailBaru.toLowerCase()) {
        throw Exception('Email belum berhasil diperbarui.');
      }

      if (!mounted) return;

      _emailOtpTimer?.cancel();

      setState(() {
        emailStep = _EmailStep.idle;
        emailOpen = false;
        emailLamaController.clear();
        passwordEmailController.clear();
        emailBaruController.clear();
        otpEmailController.clear();
        emailResendSeconds = 0;
      });

      // Beri tahu halaman akun induk agar email pada kartu profil langsung refresh.
      widget.onEmailChanged?.call(updatedEmail);
      showSuccess('Email akun berhasil diubah menjadi $updatedEmail.');
    } on AuthException catch (error) {
      final message = error.message.toLowerCase();

      if (message.contains('expired') ||
          message.contains('invalid') ||
          message.contains('token')) {
        showMessage('Kode OTP salah atau sudah kedaluwarsa.');
      } else {
        showMessage(_pesanAuth(error));
      }
    } catch (error) {
      debugPrint('Gagal memverifikasi OTP email: $error');
      showMessage('Verifikasi email gagal. Periksa kode dan koneksi internet.');
    } finally {
      if (mounted) setState(() => emailBusy = false);
    }
  }

  /// Kirim ulang OTP hanya setelah jeda 60 detik.
  Future<void> kirimUlangOtpEmail() async {
    if (emailBusy || emailResendSeconds > 0) return;

    final emailBaru = emailBaruController.text.trim();
    if (emailBaru.isEmpty) return;

    setState(() => emailBusy = true);

    try {
      await SupabaseService.resendEmailChangeOtp(email: emailBaru);

      if (!mounted) return;

      // Hapus OTP lama supaya kode terbaru yang dimasukkan.
      otpEmailController.clear();
      _startEmailResendTimer();
      showSuccess('Kode OTP baru telah dikirim ke $emailBaru.');
    } on AuthException catch (error) {
      showMessage(_pesanAuth(error));
    } catch (error) {
      debugPrint('Gagal mengirim ulang OTP email: $error');
      showMessage('Gagal mengirim ulang OTP. Coba beberapa saat lagi.');
    } finally {
      if (mounted) setState(() => emailBusy = false);
    }
  }

  Future<void> batalkanUbahEmail() async {
    _emailOtpTimer?.cancel();

    if (!mounted) return;

    FocusScope.of(context).unfocus();

    setState(() {
      emailStep = _EmailStep.idle;
      emailOpen = false;
      emailLamaController.clear();
      passwordEmailController.clear();
      emailBaruController.clear();
      otpEmailController.clear();
      emailResendSeconds = 0;
    });
  }

  // =========================================================
  // UBAH PASSWORD
  // =========================================================

  void resetFormPassword() {
    otpController.clear();
    passwordBaruController.clear();
    konfirmasiPasswordController.clear();
    _otpTimer?.cancel();
    otpSent = false;
    resendSeconds = 0;
    FocusScope.of(context).unfocus();
  }

  void _startResendTimer() {
    _otpTimer?.cancel();
    setState(() => resendSeconds = 60);

    _otpTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }

      if (resendSeconds <= 1) {
        timer.cancel();
        setState(() => resendSeconds = 0);
      } else {
        setState(() => resendSeconds--);
      }
    });
  }

  /// Langkah 1: kirim kode OTP ke email akun yang sedang login.
  Future<void> kirimOtpPassword() async {
    if (passwordBusy) return;

    final email = SupabaseService.currentUser?.email;

    if (email == null || email.isEmpty) {
      showMessage('Sesi tidak ditemukan. Silakan login kembali.');
      return;
    }

    setState(() => passwordBusy = true);
    FocusScope.of(context).unfocus();

    try {
      await SupabaseService.sendPasswordResetOtp(email: email);

      if (!mounted) return;

      // Kosongkan kode sebelumnya saat OTP baru dikirim ulang.
      otpController.clear();
      setState(() => otpSent = true);
      _startResendTimer();
      showSuccess('Kode OTP berhasil dikirim ke $email.');
    } on AuthException catch (error) {
      showMessage(_pesanAuth(error));
    } catch (error) {
      debugPrint('Gagal mengirim OTP ubah password: $error');
      showMessage('Gagal mengirim kode OTP. Periksa koneksi.');
    } finally {
      if (mounted) setState(() => passwordBusy = false);
    }
  }

  /// Langkah 2: verifikasi OTP lalu simpan password baru.
  Future<void> simpanPassword() async {
    if (passwordBusy) return;

    final email = SupabaseService.currentUser?.email;
    final otp = otpController.text.trim();
    final passwordBaru = passwordBaruController.text;
    final konfirmasi = konfirmasiPasswordController.text;

    if (email == null || email.isEmpty) {
      showMessage('Sesi tidak ditemukan. Silakan login kembali.');
      return;
    }
    if (!RegExp(r'^[0-9]{8}$').hasMatch(otp)) {
      showMessage('Masukkan 8 digit kode OTP dari email Anda.');
      return;
    }
    if (passwordBaru.length < 8) {
      showMessage('Password baru minimal 8 karakter.');
      return;
    }
    if (!RegExp(r'[A-Za-z]').hasMatch(passwordBaru) ||
        !RegExp(r'[0-9]').hasMatch(passwordBaru)) {
      showMessage('Password baru harus mengandung huruf dan angka.');
      return;
    }
    if (passwordBaru != konfirmasi) {
      showMessage('Konfirmasi password baru tidak cocok.');
      return;
    }

    setState(() => passwordBusy = true);
    FocusScope.of(context).unfocus();

    try {
      // Verifikasi kode OTP yang dikirim ke email.
      await SupabaseService.verifyPasswordResetOtp(email: email, token: otp);

      await SupabaseService.updatePassword(newPassword: passwordBaru);

      if (!mounted) return;

      resetFormPassword();
      setState(() => passwordOpen = false);
      showSuccess('Password berhasil diperbarui.');
    } on AuthException catch (error) {
      final text = error.message.toLowerCase();

      if (text.contains('expired') ||
          text.contains('invalid') ||
          text.contains('token')) {
        showMessage('Kode OTP salah atau sudah kedaluwarsa.');
      } else {
        showMessage(_pesanAuth(error));
      }
    } catch (error) {
      debugPrint('Gagal memperbarui password: $error');
      showMessage('Perubahan password gagal. Periksa koneksi dan konfigurasi.');
    } finally {
      if (mounted) setState(() => passwordBusy = false);
    }
  }

  String _pesanAuth(AuthException error) {
    final message = error.message.toLowerCase();

    if (message.contains('invalid login credentials')) {
      return 'Email atau password salah.';
    }
    if (message.contains('same') && message.contains('password')) {
      return 'Password baru tidak boleh sama dengan password lama.';
    }
    if (message.contains('already') && message.contains('registered')) {
      return 'Email baru sudah digunakan akun lain.';
    }
    if (message.contains('rate limit') ||
        message.contains('security purposes') ||
        message.contains('after')) {
      return 'Tunggu sebentar sebelum meminta kode OTP lagi.';
    }
    if (message.contains('password')) {
      return 'Password tidak memenuhi ketentuan Supabase.';
    }
    if (message.contains('email')) {
      return 'Email tidak dapat diproses. Periksa alamat email.';
    }

    return 'Gagal memperbarui akun: ${error.message}';
  }

  // =========================================================
  // TAMPILAN
  // =========================================================

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildEmailSection(),
        const SizedBox(height: PageStyle.sectionGap),
        _buildPasswordSection(),
      ],
    );
  }

  BoxDecoration _cardDecoration() {
    return BoxDecoration(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(18),
      border: Border.all(color: AppColors.border),
    );
  }

  // ---------------------------------------------------------
  // BAGIAN UBAH EMAIL
  // ---------------------------------------------------------

  Widget _buildEmailSection() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: _cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionHeader(
            icon: CupertinoIcons.at,
            title: 'Ubah Email',
            description:
                'Verifikasi password lalu masukkan kode OTP dari email baru.',
          ),
          const SizedBox(height: 12),
          if (!emailOpen)
            _primaryButton(
              label: 'Ubah Email',
              icon: CupertinoIcons.mail,
              onPressed: () {
                emailLamaController.text = emailAktif == 'Email tidak tersedia'
                    ? ''
                    : emailAktif;
                setState(() => emailOpen = true);
              },
            )
          else if (emailStep == _EmailStep.idle) ...[
            _statusBox(
              'Masukkan password akun dan alamat email baru. '
              'Kode OTP akan dikirim ke email baru.',
            ),
            const SizedBox(height: 12),
            _buildInputLabel('Email saat ini'),
            const SizedBox(height: PageStyle.labelGap),
            _buildTextField(
              controller: emailLamaController,
              hint: 'Email saat ini',
              icon: CupertinoIcons.mail,
              keyboardType: TextInputType.emailAddress,
              enabled: false,
            ),
            const SizedBox(height: 12),
            _buildInputLabel('Password saat ini'),
            const SizedBox(height: PageStyle.labelGap),
            _buildTextField(
              controller: passwordEmailController,
              hint: 'Masukkan password saat ini',
              icon: CupertinoIcons.lock,
              obscureText: obscurePasswordEmail,
              suffix: _visibilityButton(
                obscurePasswordEmail,
                () => setState(
                  () => obscurePasswordEmail = !obscurePasswordEmail,
                ),
              ),
            ),
            const SizedBox(height: 12),
            _buildInputLabel('Email baru'),
            const SizedBox(height: PageStyle.labelGap),
            _buildTextField(
              controller: emailBaruController,
              hint: 'Masukkan email baru',
              icon: CupertinoIcons.mail,
              keyboardType: TextInputType.emailAddress,
            ),
            const SizedBox(height: 14),
            _primaryButton(
              label: 'Kirim Kode OTP',
              icon: CupertinoIcons.paperplane,
              loading: emailBusy,
              onPressed: kirimOtpEmailBaru,
            ),
            const SizedBox(height: 10),
            _outlineButton(
              label: 'Batal',
              onPressed: emailBusy ? null : batalkanUbahEmail,
            ),
          ] else ...[
            _statusBox(
              'Kode OTP 8 digit telah dikirim ke '
              '${emailBaruController.text}. Masukkan kode tersebut '
              'untuk mengonfirmasi perubahan email.',
            ),
            const SizedBox(height: 12),
            _buildInputLabel('Kode OTP'),
            const SizedBox(height: PageStyle.labelGap),
            Pinput(
              controller: otpEmailController,
              length: _otpCodeLength,
              enabled: !emailBusy,
              keyboardType: TextInputType.number,
              autofillHints: const [AutofillHints.oneTimeCode],
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              separatorBuilder: (index) => const SizedBox(width: 4),
              defaultPinTheme: PinTheme(
                width: _otpBoxWidth,
                height: _otpBoxHeight,
                textStyle: const TextStyle(
                  color: AppColors.text,
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                ),
                decoration: BoxDecoration(
                  color: AppColors.background,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppColors.border),
                ),
              ),
              focusedPinTheme: PinTheme(
                width: _otpBoxWidth,
                height: _otpBoxHeight,
                textStyle: const TextStyle(
                  color: AppColors.text,
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                ),
                decoration: BoxDecoration(
                  color: AppColors.background,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppColors.primary, width: 1.5),
                ),
              ),
              submittedPinTheme: PinTheme(
                width: _otpBoxWidth,
                height: _otpBoxHeight,
                textStyle: const TextStyle(
                  color: AppColors.text,
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                ),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppColors.cyan, width: 1.4),
                ),
              ),
            ),
            const SizedBox(height: 14),
            _primaryButton(
              label: 'Verifikasi dan Simpan Email',
              icon: CupertinoIcons.check_mark_circled,
              loading: emailBusy,
              onPressed: verifikasiOtpEmail,
            ),
            const SizedBox(height: 8),
            TextButton(
              onPressed: emailBusy || emailResendSeconds > 0
                  ? null
                  : kirimUlangOtpEmail,
              child: Text(
                emailResendSeconds > 0
                    ? 'Kirim ulang OTP (${emailResendSeconds}s)'
                    : 'Kirim ulang kode OTP',
                style: PageStyle.caption.copyWith(color: AppColors.cyan),
              ),
            ),
            _outlineButton(
              label: 'Batalkan Perubahan',
              onPressed: emailBusy ? null : batalkanUbahEmail,
            ),
          ],
        ],
      ),
    );
  }

  // ---------------------------------------------------------
  // BAGIAN UBAH PASSWORD
  // ---------------------------------------------------------

  Widget _buildPasswordSection() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: _cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionHeader(
            icon: CupertinoIcons.lock,
            title: 'Ubah Password',
            description:
                'Konfirmasi lewat kode OTP yang dikirim ke email akun.',
          ),
          const SizedBox(height: 12),
          if (!passwordOpen)
            _primaryButton(
              label: 'Ubah Password',
              icon: CupertinoIcons.lock_rotation,
              onPressed: () => setState(() => passwordOpen = true),
            )
          else if (!otpSent) ...[
            _statusBox(
              'Kode OTP 8 digit akan dikirim ke $emailAktif. Masukkan kode tersebut '
              'untuk mengonfirmasi perubahan password.',
            ),
            const SizedBox(height: 12),
            _primaryButton(
              label: 'Kirim Kode OTP',
              icon: CupertinoIcons.paperplane,
              loading: passwordBusy,
              onPressed: kirimOtpPassword,
            ),
            const SizedBox(height: 10),
            _outlineButton(
              label: 'Batal',
              onPressed: passwordBusy
                  ? null
                  : () {
                      resetFormPassword();
                      setState(() => passwordOpen = false);
                    },
            ),
          ] else ...[
            _statusBox(
              'Kode OTP 8 digit sudah dikirim ke $emailAktif. Cek Gmail Anda lalu '
              'masukkan kodenya di bawah.',
            ),
            const SizedBox(height: 12),
            _buildInputLabel('Kode OTP'),
            const SizedBox(height: PageStyle.labelGap),
            Pinput(
              controller: otpController,
              length: _otpCodeLength,
              enabled: !passwordBusy,
              keyboardType: TextInputType.number,
              autofillHints: const [AutofillHints.oneTimeCode],
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              separatorBuilder: (index) => const SizedBox(width: 4),
              defaultPinTheme: PinTheme(
                width: _otpBoxWidth,
                height: _otpBoxHeight,
                textStyle: const TextStyle(
                  color: AppColors.text,
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                ),
                decoration: BoxDecoration(
                  color: AppColors.background,
                  border: Border.all(color: AppColors.border, width: 1.4),
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              focusedPinTheme: PinTheme(
                width: _otpBoxWidth,
                height: _otpBoxHeight,
                textStyle: const TextStyle(
                  color: AppColors.text,
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                ),
                decoration: BoxDecoration(
                  color: AppColors.background,
                  border: Border.all(color: AppColors.primary, width: 2),
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              submittedPinTheme: PinTheme(
                width: _otpBoxWidth,
                height: _otpBoxHeight,
                textStyle: const TextStyle(
                  color: AppColors.text,
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                ),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  border: Border.all(color: AppColors.cyan, width: 1.4),
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 6),
            Align(
              alignment: Alignment.centerRight,
              child: GestureDetector(
                onTap: resendSeconds == 0 && !passwordBusy
                    ? kirimOtpPassword
                    : null,
                child: Text(
                  resendSeconds == 0
                      ? 'Kirim ulang kode'
                      : 'Kirim ulang dalam $resendSeconds dtk',
                  style: TextStyle(
                    color: resendSeconds == 0
                        ? AppColors.cyan
                        : AppColors.muted,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 10),
            _buildInputLabel('Password baru'),
            const SizedBox(height: PageStyle.labelGap),
            _buildTextField(
              controller: passwordBaruController,
              hint: 'Masukkan password baru',
              icon: CupertinoIcons.lock,
              obscureText: obscurePasswordBaru,
              enabled: !passwordBusy,
              suffix: _visibilityButton(
                obscurePasswordBaru,
                () =>
                    setState(() => obscurePasswordBaru = !obscurePasswordBaru),
              ),
            ),
            PasswordStrengthMeter(controller: passwordBaruController),
            const SizedBox(height: PageStyle.labelGap),
            const Text(
              'Minimal 8 karakter, wajib mengandung huruf dan angka.',
              style: PageStyle.caption,
            ),
            const SizedBox(height: 12),
            _buildInputLabel('Konfirmasi password baru'),
            const SizedBox(height: PageStyle.labelGap),
            _buildTextField(
              controller: konfirmasiPasswordController,
              hint: 'Ulangi password baru',
              icon: CupertinoIcons.lock,
              obscureText: obscureKonfirmasiPassword,
              enabled: !passwordBusy,
              suffix: _visibilityButton(
                obscureKonfirmasiPassword,
                () => setState(
                  () => obscureKonfirmasiPassword = !obscureKonfirmasiPassword,
                ),
              ),
            ),
            const SizedBox(height: 14),
            _primaryButton(
              label: 'Simpan Password',
              icon: CupertinoIcons.checkmark,
              loading: passwordBusy,
              onPressed: simpanPassword,
            ),
            const SizedBox(height: 10),
            _outlineButton(
              label: 'Batal',
              onPressed: passwordBusy
                  ? null
                  : () {
                      resetFormPassword();
                      setState(() => passwordOpen = false);
                    },
            ),
          ],
        ],
      ),
    );
  }

  // ---------------------------------------------------------
  // KOMPONEN BERSAMA
  // ---------------------------------------------------------

  Widget _sectionHeader({
    required IconData icon,
    required String title,
    required String description,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: AppColors.primary.withValues(alpha: 0.15),
            borderRadius: BorderRadius.circular(18),
          ),
          child: Icon(icon, color: AppColors.cyan, size: 19),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: PageStyle.sectionTitle),
              const SizedBox(height: 3),
              Text(description, style: PageStyle.caption),
            ],
          ),
        ),
      ],
    );
  }

  Widget _statusBox(String text, {bool success = false}) {
    final color = success ? AppColors.success : AppColors.cyan;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            success ? CupertinoIcons.checkmark_circle : CupertinoIcons.info,
            color: color,
            size: 16,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: PageStyle.caption.copyWith(color: AppColors.text),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildInputLabel(String label) {
    return Text(label, style: PageStyle.label);
  }

  Widget _buildTextField({
    required TextEditingController controller,
    required String hint,
    IconData? icon,
    bool obscureText = false,
    bool enabled = true,
    TextInputType keyboardType = TextInputType.text,
    Widget? suffix,
  }) {
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(18),
      borderSide: const BorderSide(color: AppColors.border),
    );

    return SizedBox(
      height: 46,
      child: TextField(
        controller: controller,
        obscureText: obscureText,
        enabled: enabled,
        keyboardType: keyboardType,
        autocorrect: false,
        enableSuggestions: false,
        style: PageStyle.body,
        cursorColor: AppColors.cyan,
        decoration: InputDecoration(
          hintText: hint,
          hintStyle: PageStyle.body.copyWith(color: AppColors.muted),
          prefixIcon: icon == null
              ? null
              : Icon(icon, color: AppColors.muted, size: 18),
          suffixIcon: suffix,
          prefixIconConstraints: const BoxConstraints(
            minWidth: 40,
            minHeight: 40,
          ),
          suffixIconConstraints: const BoxConstraints(
            minWidth: 40,
            minHeight: 40,
          ),
          filled: true,
          fillColor: enabled
              ? AppColors.background
              : AppColors.background.withValues(alpha: 0.5),
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 12, 
            vertical: 12,
          ),
          border: border,
          enabledBorder: border,
          disabledBorder: border,
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(18),
            borderSide: const BorderSide(color: AppColors.primary, width: 1.3),
          ),
        ),
      ),
    );
  }

  Widget _visibilityButton(bool obscure, VoidCallback onPressed) {
    return IconButton(
      onPressed: onPressed,
      padding: EdgeInsets.zero,
      icon: Icon(
        obscure ? CupertinoIcons.eye_slash : CupertinoIcons.eye,
        color: AppColors.muted,
        size: 18,
      ),
    );
  }

  Widget _primaryButton({
    required String label,
    required IconData icon,
    required VoidCallback? onPressed,
    bool loading = false,
  }) {
    return SizedBox(
      width: double.infinity,
      height: 44,
      child: ElevatedButton.icon(
        onPressed: loading ? null : onPressed,
        icon: loading
            ? const SizedBox(
                width: 14,
                height: 14,
                child: CircularProgressIndicator.adaptive(
                  strokeWidth: 2,
                  valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                ),
              )
            : Icon(icon, size: 16),
        label: Text(loading ? 'Memproses...' : label, style: PageStyle.button),
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.primary,
          foregroundColor: Colors.white,
          disabledBackgroundColor: AppColors.primary.withValues(alpha: 0.35),
          disabledForegroundColor: Colors.white.withValues(alpha: 0.6),
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
        ),
      ),
    );
  }

  Widget _outlineButton({
    required String label,
    required VoidCallback? onPressed,
  }) {
    return SizedBox(
      width: double.infinity,
      height: 42,
      child: OutlinedButton(
        onPressed: onPressed,
        style: OutlinedButton.styleFrom(
          backgroundColor: AppColors.surfaceLight,
          foregroundColor: AppColors.text,
          side: const BorderSide(color: AppColors.border),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
        ),
        child: Text(label, style: PageStyle.button),
      ),
    );
  }
}
