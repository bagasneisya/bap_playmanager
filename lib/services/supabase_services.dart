
import 'package:supabase_flutter/supabase_flutter.dart';

import 'alarm_services.dart';

class SupabaseService {
  // Koneksi ke Supabase
  static final SupabaseClient client = Supabase.instance.client;

  // Mengambil pengguna yang sedang login
  static User? get currentUser => client.auth.currentUser;

  // Memeriksa apakah pengguna memiliki sesi login
  static bool get isLoggedIn => client.auth.currentSession != null;

  // Login menggunakan email dan password
  static Future<AuthResponse> login({
    required String email,
    required String password,
  }) async {
    final response = await client.auth.signInWithPassword(
      email: email.trim(),
      password: password,
    );

    return response;
  }

  // Logout
  static Future<void> logout() async {
    // Hentikan alarm dan nonaktifkan token FCM perangkat ini
    // sebelum sesi Supabase lokal dihapus.
    await AlarmService.instance.stopKasirAlarmSync();

    await client.auth.signOut(
      scope: SignOutScope.local,
    );
  }

  // Mengambil profil pengguna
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

  // Mengirim email pemulihan password
  static Future<void> sendPasswordResetEmail({
    required String email,
  }) async {
    await client.auth.resetPasswordForEmail(
      email.trim(),
      redirectTo: 'bapplaymanager://reset-password',
    );
  }

  // Memperbarui password
  static Future<UserResponse> updatePassword({
    required String newPassword,
  }) async {
    return await client.auth.updateUser(
      UserAttributes(password: newPassword),
    );
  }
}
