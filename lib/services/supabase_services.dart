import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'alarm_services.dart';

class SupabaseService {
  SupabaseService._();

  // =========================================================
  // CLIENT SUPABASE
  // =========================================================

  static final SupabaseClient client = Supabase.instance.client;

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
    await client.auth.signOut(
      scope: SignOutScope.local,
    );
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
    );
  }

  // =========================================================
  // MEMVERIFIKASI OTP RESET PASSWORD
  // =========================================================

  static Future<AuthResponse> verifyPasswordResetOtp({
    required String email,
    required String token,
  }) async {
    return await client.auth.verifyOTP(
      type: OtpType.recovery,
      email: email.trim(),
      token: token.trim(),
    );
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

  // =========================================================
  // KOMPATIBILITAS FUNGSI LAMA
  // =========================================================

  static Future<void> sendPasswordResetEmail({
    required String email,
  }) async {
    await sendPasswordResetOtp(email: email);
  }
}
