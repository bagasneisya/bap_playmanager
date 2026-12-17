import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:pinput/pinput.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../services/supabase_services.dart';
import '../theme/app_colors.dart';
import '../theme/page_style.dart';
import 'password_strength.dart';
import 'top_alert.dart';

/// Tahapan proses ubah email.
enum _EmailStep {
  /// Belum dimulai.
  idle,

  /// Menunggu admin menekan tautan di email lama.
  waitingOld,

  /// Email lama sudah dikonfirmasi; admin boleh mengisi email baru.
  oldConfirmed,

  /// Menunggu admin menekan tautan di email baru.
  waitingNew,
}

/// Bagian "Ubah Email" dan "Ubah Password" yang dipakai bersama oleh
/// halaman Akun Admin dan Akun Kasir.
class AccountSecuritySections extends StatefulWidget {
  const AccountSecuritySections({super.key});

  @override
  State<AccountSecuritySections> createState() =>
      _AccountSecuritySectionsState();
}

class _AccountSecuritySectionsState extends State<AccountSecuritySections>
    with WidgetsBindingObserver {
  static final RegExp _emailRegex = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$');

  // Konfirmasi email lama berlaku selama 20 menit.
  static const Duration _oldConfirmValidity = Duration(minutes: 20);
  static const Duration _pollInterval = Duration(seconds: 4);

  // ---------------------------------------------------------
  // STATE UBAH EMAIL
  // ---------------------------------------------------------

  final TextEditingController emailLamaController = TextEditingController();
  final TextEditingController passwordEmailController = TextEditingController();
  final TextEditingController emailBaruController = TextEditingController();

  bool emailOpen = false;
  bool obscurePasswordEmail = true;
  bool emailBusy = false;
  _EmailStep emailStep = _EmailStep.idle;

  Timer? _pollTimer;
  bool _polling = false;
  DateTime? _baselineSignIn;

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

  String get _prefKey =>
      'admin_email_change_old_verified_at_${SupabaseService.currentUser?.id}';

  String get _baselinePrefKey =>
      'email_change_old_signin_baseline_${SupabaseService.currentUser?.id}';

  // =========================================================
  // SIKLUS HIDUP
  // =========================================================

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _restoreEmailStep();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _pollTimer?.cancel();
    emailLamaController.dispose();
    passwordEmailController.dispose();
    emailBaruController.dispose();
    otpController.dispose();
    _otpTimer?.cancel();
    passwordBaruController.dispose();
    konfirmasiPasswordController.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Setelah admin kembali dari Gmail, langsung periksa status konfirmasi.
    if (state == AppLifecycleState.resumed) {
      _checkEmailProgress();
    }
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
  // UBAH EMAIL
  // =========================================================

  /// Memulihkan tahap terakhir jika admin menutup aplikasi
  /// saat proses ubah email berjalan.
  Future<void> _restoreEmailStep() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final user = SupabaseService.currentUser;
      if (user == null) return;

      // Jika Supabase masih menyimpan email baru yang menunggu konfirmasi,
      // pulihkan tahap kedua walaupun aplikasi sempat ditutup.
      final pendingEmail = user.newEmail;
      if (pendingEmail != null && pendingEmail.isNotEmpty) {
        if (!mounted) return;
        setState(() {
          emailOpen = true;
          emailBaruController.text = pendingEmail;
          emailStep = _EmailStep.waitingNew;
        });
        _startPolling();
        return;
      }

      final verifiedMillis = prefs.getInt(_prefKey);
      if (verifiedMillis != null) {
        final verifiedAt =
            DateTime.fromMillisecondsSinceEpoch(verifiedMillis);
        if (DateTime.now().difference(verifiedAt) <= _oldConfirmValidity) {
          if (!mounted) return;
          setState(() {
            emailOpen = true;
            emailStep = _EmailStep.oldConfirmed;
          });
          return;
        }
        await prefs.remove(_prefKey);
      }

      // Pulihkan tahap pertama berdasarkan waktu login terakhir.
      // Ini membuat proses tetap bisa dilanjutkan setelah aplikasi dibuka ulang.
      final baselineMillis = prefs.getInt(_baselinePrefKey);
      if (baselineMillis == null) return;

      final baseline =
          DateTime.fromMillisecondsSinceEpoch(baselineMillis);
      final lastSignIn = _parseDate(user.lastSignInAt);
      final confirmed =
          lastSignIn != null && lastSignIn.isAfter(baseline);

      if (!mounted) return;

      setState(() {
        emailOpen = true;
        emailLamaController.text = user.email ?? '';
        emailStep = confirmed
            ? _EmailStep.oldConfirmed
            : _EmailStep.waitingOld;
      });

      if (confirmed) {
        await _saveOldVerified();
      } else {
        _baselineSignIn = baseline;
        _startPolling();
      }
    } catch (error) {
      debugPrint('Gagal memulihkan tahap ubah email: $error');
    }
  }

  Future<void> _saveBaselineSignIn(DateTime value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(
      _baselinePrefKey,
      value.millisecondsSinceEpoch,
    );
  }

  Future<void> _saveOldVerified() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_prefKey, DateTime.now().millisecondsSinceEpoch);
    await prefs.remove(_baselinePrefKey);
  }

  Future<void> _clearOldVerified({
    bool clearBaseline = false,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_prefKey);
    if (clearBaseline) {
      await prefs.remove(_baselinePrefKey);
    }
  }

  void _startPolling() {
    _pollTimer?.cancel();
    _pollTimer = Timer.periodic(_pollInterval, (_) => _checkEmailProgress());
  }

  void _stopPolling() {
    _pollTimer?.cancel();
    _pollTimer = null;
  }

  DateTime? _parseDate(String? value) {
    if (value == null || value.isEmpty) return null;
    return DateTime.tryParse(value);
  }

  /// Memeriksa ke server apakah tautan sudah dikonfirmasi.
  Future<void> _checkEmailProgress({bool manual = false}) async {
    if (_polling || !mounted) return;
    if (emailStep != _EmailStep.waitingOld &&
        emailStep != _EmailStep.waitingNew) {
      return;
    }

    _polling = true;
    try {
      final response = await SupabaseService.client.auth.getUser();
      final user = response.user;
      if (user == null || !mounted) return;

      if (emailStep == _EmailStep.waitingOld) {
        // Tautan email lama dianggap dikonfirmasi bila waktu login terakhir
        // akun bertambah setelah tautan dikirim.
        final lastSignIn = _parseDate(user.lastSignInAt);
        final baseline = _baselineSignIn;
        final confirmed = lastSignIn != null &&
            baseline != null &&
            lastSignIn.isAfter(baseline);

        if (confirmed) {
          _stopPolling();
          await _saveOldVerified();
          if (!mounted) return;
          setState(() => emailStep = _EmailStep.oldConfirmed);
          showSuccess(
            'Email lama berhasil dikonfirmasi. Silakan isi email baru.',
          );
        } else if (manual) {
          showMessage(
            'Tautan di email lama belum dikonfirmasi. '
            'Buka Gmail lalu tekan tautannya.',
          );
        }
      } else if (emailStep == _EmailStep.waitingNew) {
        final target = emailBaruController.text.trim().toLowerCase();
        final current = (user.email ?? '').toLowerCase();

        if (target.isNotEmpty && current == target) {
          _stopPolling();
          await _clearOldVerified(clearBaseline: true);
          try {
            await SupabaseService.client.auth.refreshSession();
          } catch (error) {
            debugPrint('Refresh sesi setelah ubah email gagal: $error');
          }
          if (!mounted) return;
          setState(() {
            emailStep = _EmailStep.idle;
            emailOpen = false;
            emailLamaController.clear();
            passwordEmailController.clear();
            emailBaruController.clear();
          });
          showSuccess('Email akun berhasil diubah menjadi ${user.email}.');
        } else if (manual) {
          showMessage(
            'Tautan di email baru belum dikonfirmasi. '
            'Buka Gmail lalu tekan tautannya.',
          );
        }
      }
    } catch (error) {
      debugPrint('Gagal memeriksa status ubah email: $error');
      if (manual) showMessage('Gagal memeriksa status. Periksa koneksi.');
    } finally {
      _polling = false;
    }
  }

  /// Tahap 1: verifikasi email lama + password, lalu kirim tautan
  /// konfirmasi ke email lama.
  Future<void> kirimTautanEmailLama() async {
    if (emailBusy) return;

    final emailLama = emailLamaController.text.trim();
    final password = passwordEmailController.text;
    final user = SupabaseService.currentUser;

    if (user == null || user.email == null) {
      showMessage('Sesi pengguna tidak ditemukan. Silakan login kembali.');
      return;
    }
    if (emailLama.isEmpty || password.isEmpty) {
      showMessage('Email lama dan password wajib diisi.');
      return;
    }
    if (!_emailRegex.hasMatch(emailLama)) {
      showMessage('Format email lama tidak valid.');
      return;
    }
    if (emailLama.toLowerCase() != user.email!.toLowerCase()) {
      showMessage('Email lama tidak sesuai dengan akun yang sedang login.');
      return;
    }

    setState(() => emailBusy = true);
    FocusScope.of(context).unfocus();

    try {
      // Verifikasi ulang kredensial akun yang sedang aktif.
      await SupabaseService.client.auth.signInWithPassword(
        email: emailLama,
        password: password,
      );

      // Catat waktu login terakhir sebagai pembanding.
      final fresh = await SupabaseService.client.auth.getUser();
      _baselineSignIn =
          _parseDate(fresh.user?.lastSignInAt) ?? DateTime.now();
      await _saveBaselineSignIn(_baselineSignIn!);

      // Kirim tautan konfirmasi ke email lama.
      await SupabaseService.sendEmailVerificationLink(
        email: emailLama,
      );

      // Hapus status konfirmasi lama, tetapi pertahankan baseline baru.
      await _clearOldVerified();
      if (!mounted) return;

      setState(() => emailStep = _EmailStep.waitingOld);
      _startPolling();
      showSuccess(
        'Tautan konfirmasi dikirim ke $emailLama. Buka Gmail lalu tekan tautannya.',
      );
    } on AuthException catch (error) {
      showMessage(_pesanAuth(error));
    } catch (error) {
      debugPrint('Gagal mengirim tautan email lama: $error');
      showMessage('Gagal mengirim tautan. Periksa koneksi dan konfigurasi.');
    } finally {
      if (mounted) setState(() => emailBusy = false);
    }
  }

  /// Tahap 2: kirim tautan konfirmasi ke email baru.
  /// Hanya boleh berjalan jika tahap 1 sudah berhasil.
  Future<void> kirimTautanEmailBaru() async {
    if (emailBusy) return;

    if (emailStep != _EmailStep.oldConfirmed) {
      showMessage('Konfirmasi email lama terlebih dahulu.');
      return;
    }

    // Pastikan konfirmasi email lama belum kedaluwarsa.
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    final millis = prefs.getInt(_prefKey);
    final valid = millis != null &&
        DateTime.now().difference(DateTime.fromMillisecondsSinceEpoch(millis)) <=
            _oldConfirmValidity;
    if (!valid) {
      await _clearOldVerified(clearBaseline: true);
      if (!mounted) return;
      setState(() => emailStep = _EmailStep.idle);
      showMessage(
        'Konfirmasi email lama sudah kedaluwarsa. Ulangi dari awal.',
      );
      return;
    }

    final emailBaru = emailBaruController.text.trim();
    final emailLama = SupabaseService.currentUser?.email ?? '';

    if (emailBaru.isEmpty) {
      showMessage('Masukkan email baru.');
      return;
    }
    if (!_emailRegex.hasMatch(emailBaru)) {
      showMessage('Format email baru tidak valid.');
      return;
    }
    if (emailBaru.toLowerCase() == emailLama.toLowerCase()) {
      showMessage('Email baru tidak boleh sama dengan email lama.');
      return;
    }

    setState(() => emailBusy = true);
    FocusScope.of(context).unfocus();

    try {
      await SupabaseService.updateEmail(
        newEmail: emailBaru,
      );

      if (!mounted) return;
      setState(() => emailStep = _EmailStep.waitingNew);
      _startPolling();
      showSuccess(
        'Permintaan perubahan email dikirim. Buka email lama dan email baru, '
        'lalu tekan tautan konfirmasi yang dikirim Supabase sampai alamat '
        'email akun berubah.',
      );
    } on AuthException catch (error) {
      showMessage(_pesanAuth(error));
    } catch (error) {
      debugPrint('Gagal mengirim tautan email baru: $error');
      showMessage('Gagal mengirim tautan. Periksa koneksi dan konfigurasi.');
    } finally {
      if (mounted) setState(() => emailBusy = false);
    }
  }

  Future<void> batalkanUbahEmail() async {
    _stopPolling();
    await _clearOldVerified(clearBaseline: true);
    if (!mounted) return;
    FocusScope.of(context).unfocus();
    setState(() {
      emailStep = _EmailStep.idle;
      emailOpen = false;
      emailLamaController.clear();
      passwordEmailController.clear();
      emailBaruController.clear();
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
    if (!RegExp(r'^[0-9]{6,8}$').hasMatch(otp)) {
      showMessage('Masukkan kode OTP dari email Anda.');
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
      await SupabaseService.verifyPasswordResetOtp(
        email: email,
        token: otp,
      );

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
      return 'Tunggu sebentar sebelum meminta tautan lagi.';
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
    final busyStep = emailStep != _EmailStep.idle;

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
                'Ganti email akun dengan konfirmasi dua tahap melalui Gmail.',
          ),
          const SizedBox(height: 12),
          if (!emailOpen)
            _primaryButton(
              label: 'Ubah Email',
              icon: CupertinoIcons.mail,
              onPressed: () => setState(() => emailOpen = true),
            )
          else ...[
            _stepTitle(
              number: 1,
              title: 'Konfirmasi email lama',
              done: emailStep == _EmailStep.oldConfirmed ||
                  emailStep == _EmailStep.waitingNew,
            ),
            const SizedBox(height: 10),
            _buildInputLabel('Email lama'),
            const SizedBox(height: PageStyle.labelGap),
            _buildTextField(
              controller: emailLamaController,
              hint: 'Masukkan email lama',
              icon: CupertinoIcons.mail,
              keyboardType: TextInputType.emailAddress,
              enabled: emailStep == _EmailStep.idle && !emailBusy,
            ),
            const SizedBox(height: 12),
            _buildInputLabel('Password'),
            const SizedBox(height: PageStyle.labelGap),
            _buildTextField(
              controller: passwordEmailController,
              hint: 'Masukkan password',
              icon: CupertinoIcons.lock,
              obscureText: obscurePasswordEmail,
              enabled: emailStep == _EmailStep.idle && !emailBusy,
              suffix: _visibilityButton(
                obscurePasswordEmail,
                () => setState(
                  () => obscurePasswordEmail = !obscurePasswordEmail,
                ),
              ),
            ),
            const SizedBox(height: 12),
            if (emailStep == _EmailStep.idle)
              _primaryButton(
                label: 'Kirim Tautan ke Email Lama',
                icon: CupertinoIcons.paperplane,
                loading: emailBusy,
                onPressed: kirimTautanEmailLama,
              )
            else if (emailStep == _EmailStep.waitingOld) ...[
              _statusBox(
                'Tautan konfirmasi sudah dikirim ke email lama. '
                'Buka Gmail dan tekan tautannya, lalu kembali ke aplikasi.',
              ),
              const SizedBox(height: 10),
              _outlineButton(
                label: 'Saya sudah konfirmasi, periksa',
                onPressed: () => _checkEmailProgress(manual: true),
              ),
            ] else
              _statusBox(
                'Email lama berhasil dikonfirmasi.',
                success: true,
              ),
            const SizedBox(height: 14),
            Divider(color: AppColors.border.withValues(alpha: 0.9), height: 1),
            const SizedBox(height: 14),
            _stepTitle(
              number: 2,
              title: 'Email baru',
              done: false,
              locked: emailStep == _EmailStep.idle ||
                  emailStep == _EmailStep.waitingOld,
            ),
            const SizedBox(height: 10),
            _buildInputLabel('Email baru'),
            const SizedBox(height: PageStyle.labelGap),
            _buildTextField(
              controller: emailBaruController,
              hint: 'Masukkan email baru',
              icon: CupertinoIcons.mail,
              keyboardType: TextInputType.emailAddress,
              enabled: emailStep == _EmailStep.oldConfirmed && !emailBusy,
            ),
            const SizedBox(height: 12),
            _primaryButton(
              label: 'Kirim Link Tautan Pembaruan Email',
              icon: CupertinoIcons.paperplane,
              loading: emailBusy && emailStep == _EmailStep.oldConfirmed,
              onPressed: emailStep == _EmailStep.oldConfirmed
                  ? kirimTautanEmailBaru
                  : null,
            ),
            if (emailStep == _EmailStep.waitingNew) ...[
              const SizedBox(height: 10),
              _statusBox(
                'Tautan pembaruan sudah dikirim ke email baru. Buka Gmail '
                'dan tekan tautannya. Email akun akan berubah otomatis.',
              ),
              const SizedBox(height: 10),
              _outlineButton(
                label: 'Saya sudah konfirmasi, periksa',
                onPressed: () => _checkEmailProgress(manual: true),
              ),
            ],
            const SizedBox(height: 10),
            _outlineButton(
              label: busyStep ? 'Batalkan Proses' : 'Tutup',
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
              'Kode OTP akan dikirim ke $emailAktif. Masukkan kode tersebut '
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
              'Kode OTP sudah dikirim ke $emailAktif. Cek Gmail Anda lalu '
              'masukkan kodenya di bawah.',
            ),
            const SizedBox(height: 12),
            _buildInputLabel('Kode OTP'),
            const SizedBox(height: PageStyle.labelGap),
            Pinput(
              controller: otpController,
              length: 8,
              enabled: !passwordBusy,
              keyboardType: TextInputType.number,
              autofillHints: const [AutofillHints.oneTimeCode],
              separatorBuilder: (index) => const SizedBox(width: 4),
              defaultPinTheme: PinTheme(
                width: 29,
                height: 54,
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
                width: 29,
                height: 54,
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
                width: 29,
                height: 54,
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
                () => setState(
                  () => obscurePasswordBaru = !obscurePasswordBaru,
                ),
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

  Widget _stepTitle({
    required int number,
    required String title,
    required bool done,
    bool locked = false,
  }) {
    final color = done
        ? AppColors.success
        : locked
            ? AppColors.muted
            : AppColors.cyan;

    return Row(
      children: [
        Container(
          width: 20,
          height: 20,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: color.withValues(alpha: 0.15),
            border: Border.all(color: color),
          ),
          child: done
              ? Icon(CupertinoIcons.check_mark, size: 12, color: color)
              : Text(
                  '$number',
                  style: TextStyle(
                    color: color,
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                  ),
                ),
        ),
        const SizedBox(width: 8),
        Text(
          title,
          style: PageStyle.body.copyWith(
            fontWeight: FontWeight.w700,
            color: locked ? AppColors.muted : AppColors.text,
          ),
        ),
        if (locked) ...[
          const SizedBox(width: 6),
          const Icon(CupertinoIcons.lock,
              size: 13, color: AppColors.muted),
        ],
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
          prefixIconConstraints:
              const BoxConstraints(minWidth: 40, minHeight: 40),
          suffixIconConstraints:
              const BoxConstraints(minWidth: 40, minHeight: 40),
          filled: true,
          fillColor: enabled
              ? AppColors.background
              : AppColors.background.withValues(alpha: 0.5),
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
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
