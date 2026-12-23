import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'alarm_services.dart';

class SupabaseService {
  SupabaseService._();

  // =========================================================
  // CLIENT SUPABASE
  // =========================================================

  static final SupabaseClient client = Supabase.instance.client;

  // Deep link yang sudah didaftarkan pada AndroidManifest.xml dan
  // perlu ditambahkan ke Supabase Auth > URL Configuration > Redirect URLs.
  static const String authRedirectUrl =
      'bapplaymanager://reset-password';

  // Menandai verifikasi OTP yang dimulai dari layar aplikasi sendiri.
  // AuthChangeEvent.passwordRecovery dari proses ini ditangani oleh layar
  // ResetPassword/AccountSecurity, bukan dinavigasikan dua kali oleh main.dart.
  static bool _manualRecoveryVerificationInProgress = false;
  static Timer? _manualRecoverySuppressionTimer;

  static bool get isManualRecoveryVerificationInProgress =>
      _manualRecoveryVerificationInProgress;

  /// Membersihkan penanda setelah event passwordRecovery manual diterima.
  /// Timer menjadi pengaman jika versi SDK tertentu tidak mengirim event.
  static void consumeManualRecoveryEvent() {
    _manualRecoverySuppressionTimer?.cancel();
    _manualRecoverySuppressionTimer = null;
    _manualRecoveryVerificationInProgress = false;
  }

  // =========================================================
  // PENGGUNA AKTIF
  // =========================================================

  static User? get currentUser => client.auth.currentUser;

  static bool get isLoggedIn => client.auth.currentSession != null;

  // =========================================================
  // LOGIN EMAIL DAN PASSWORD
  // =========================================================

  static Future<AuthResponse> login({
    required String email,
    required String password,
  }) async {
    return await client.auth.signInWithPassword(
      email: email.trim(),
      password: password,
    );
  }

  // =========================================================
  // LOGOUT NORMAL
  // =========================================================

  static Future<void> logout() async {
    try {
      await AlarmService.instance.stopKasirAlarmSync();
    } catch (error, stackTrace) {
      debugPrint('Gagal menghentikan sinkronisasi alarm: $error');
      debugPrintStack(stackTrace: stackTrace);
    } finally {
      await client.auth.signOut(
        scope: SignOutScope.local,
      );
    }
  }

  // =========================================================
  // LOGOUT SETELAH RESET PASSWORD
  // =========================================================

  static Future<void> signOutAfterPasswordReset() async {
    // Gunakan jalur logout yang sama agar subscription realtime dan token
    // alarm perangkat ini juga dihentikan setelah pemulihan password.
    await logout();
  }

  // =========================================================
  // MENGAMBIL PROFIL PENGGUNA
  // =========================================================

  static Future<Map<String, dynamic>?> getUserProfile() async {
    final user = currentUser;

    if (user == null) return null;

    final response = await client
        .from('profiles')
        .select('id, full_name, role')
        .eq('id', user.id)
        .maybeSingle();

    return response;
  }

  // =========================================================
  // MENGIRIM OTP RESET PASSWORD
  // =========================================================

  static Future<void> sendPasswordResetOtp({
    required String email,
  }) async {
    await client.auth.resetPasswordForEmail(
      email.trim(),
      redirectTo: authRedirectUrl,
    );
  }

  // =========================================================
  // MEMVERIFIKASI OTP RESET PASSWORD
  // =========================================================

  static Future<AuthResponse> verifyPasswordResetOtp({
    required String email,
    required String token,
  }) async {
    _manualRecoveryVerificationInProgress = true;
    _manualRecoverySuppressionTimer?.cancel();
    _manualRecoverySuppressionTimer = Timer(
      const Duration(seconds: 10),
      () {
        _manualRecoveryVerificationInProgress = false;
        _manualRecoverySuppressionTimer = null;
      },
    );

    try {
      return await client.auth.verifyOTP(
        type: OtpType.recovery,
        email: email.trim(),
        token: token.trim(),
      );
    } catch (_) {
      consumeManualRecoveryEvent();
      rethrow;
    }
  }

  // =========================================================
  // MEMPERBARUI PASSWORD
  // =========================================================

  static Future<UserResponse> updatePassword({
    required String newPassword,
  }) async {
    return await client.auth.updateUser(
      UserAttributes(
        password: newPassword,
      ),
    );
  }

  // Meminta Supabase mengirim OTP perubahan email ke email baru.
  static Future<UserResponse> updateEmail({
    required String newEmail,
  }) async {
    return await client.auth.updateUser(
      UserAttributes(email: newEmail.trim()),
      emailRedirectTo: authRedirectUrl,
    );
  }

  // Memverifikasi OTP email_change yang dikirim ke email baru.
  static Future<AuthResponse> verifyEmailChangeOtp({
    required String email,
    required String token,
  }) async {
    return await client.auth.verifyOTP(
      type: OtpType.emailChange,
      email: email.trim(),
      token: token.trim(),
    );
  }

  // Mengirim ulang OTP untuk permintaan perubahan email yang masih tertunda.
  static Future<void> resendEmailChangeOtp({
    required String email,
  }) async {
    await client.auth.resend(
      type: OtpType.emailChange,
      email: email.trim(),
    );
  }

  // =========================================================
  // KOMPATIBILITAS FUNGSI LAMA
  // =========================================================

  static Future<void> sendPasswordResetEmail({
    required String email,
  }) async {
    await sendPasswordResetOtp(email: email);
  }
}
