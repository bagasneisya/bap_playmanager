import 'dart:async';
import 'dart:ui' show DartPluginRegistrant;

import 'package:material_ui/material_ui.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'firebase_options.dart';
import 'screens/splash_screen.dart';
import 'screens/change_password_screen.dart';
import 'services/alarm_services.dart';
import 'services/app_navigation.dart';
import 'services/supabase_config.dart';
import 'services/supabase_services.dart';
import 'theme/app_theme.dart';

// =========================================================
// AUTH SUBSCRIPTION
// =========================================================

StreamSubscription<AuthState>? authSubscription;

// =========================================================
// HANDLER FCM BACKGROUND
// =========================================================

@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(
  RemoteMessage message,
) async {
  WidgetsFlutterBinding.ensureInitialized();
  DartPluginRegistrant.ensureInitialized();

  try {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );

    await Supabase.initialize(
      url: SupabaseConfig.url,
      publishableKey: SupabaseConfig.publishableKey,
    );

    debugPrint(
      'FCM Background Message: ${message.data}',
    );

    await AlarmService.instance.initialize();

    await AlarmService.instance.handleRemoteMessage(
      message,
    );

    debugPrint(
      'Pesan FCM background berhasil diproses.',
    );
  } catch (error, stackTrace) {
    debugPrint(
      'Gagal memproses FCM background: $error',
    );

    debugPrintStack(stackTrace: stackTrace);
  }
}

// =========================================================
// SINKRONISASI ALARM KASIR
// =========================================================

Future<void> handleKasirLogin() async {
  try {
    await AlarmService.instance.startKasirAlarmSync();

    debugPrint(
      'Sinkronisasi alarm login selesai.',
    );
  } catch (error, stackTrace) {
    debugPrint(
      'Gagal memulai sinkronisasi alarm: $error',
    );

    debugPrintStack(stackTrace: stackTrace);
  }
}

// =========================================================
// MAIN
// =========================================================

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // 1. Inisialisasi Firebase.
  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );

  // 2. Daftarkan handler FCM background.
  FirebaseMessaging.onBackgroundMessage(
    firebaseMessagingBackgroundHandler,
  );

  // 3. Inisialisasi Supabase.
  await Supabase.initialize(
    url: SupabaseConfig.url,
    publishableKey: SupabaseConfig.publishableKey,
  );

  // 4. Inisialisasi alarm lokal.
  try {
    await AlarmService.instance.initialize();

    debugPrint(
      'Alarm Service berhasil diinisialisasi.',
    );
  } catch (error, stackTrace) {
    debugPrint(
      'Alarm Service Error: $error',
    );

    debugPrintStack(stackTrace: stackTrace);
  }

  // 5. Listener autentikasi.
  authSubscription = Supabase.instance.client.auth.onAuthStateChange.listen(
    (data) async {
      try {
        // -------------------------------------------------
        // A. PEMULIHAN PASSWORD MELALUI OTP
        // -------------------------------------------------

        if (data.event == AuthChangeEvent.passwordRecovery) {
          debugPrint(
            'Sesi pemulihan password berhasil dibuat.',
          );

          // Verifikasi OTP manual di layar aplikasi ditangani oleh
          // ResetPasswordScreen atau AccountSecuritySections. Link recovery
          // dari email harus membuka layar Buat Password Baru.
          if (SupabaseService.isManualRecoveryVerificationInProgress) {
            // OTP yang diverifikasi langsung di layar aplikasi sudah
            // memiliki navigasi sendiri. Konsumsi event agar tidak membuka
            // ChangePasswordScreen kedua kali.
            SupabaseService.consumeManualRecoveryEvent();
          } else {
            // Link recovery dari email membuka layar password baru.
            AppNavigation.openPasswordRecovery(
              (_) => const ChangePasswordScreen(),
            );
          }

          return;
        }

        // -------------------------------------------------
        // B. LOGIN ATAU PEMULIHAN SESI NORMAL
        // -------------------------------------------------

        if (data.event == AuthChangeEvent.signedIn ||
            data.event == AuthChangeEvent.initialSession) {
          if (data.session?.user != null) {
            await handleKasirLogin();
          }
        }

        // -------------------------------------------------
        // C. LOGOUT
        // -------------------------------------------------

        if (data.event == AuthChangeEvent.signedOut) {
          debugPrint(
            'Pengguna telah logout dari perangkat ini.',
          );
        }
      } catch (error, stackTrace) {
        debugPrint(
          'Auth State Handler Error: $error',
        );

        debugPrintStack(stackTrace: stackTrace);
      }
    },
    onError: (error, stackTrace) {
      debugPrint(
        'Supabase Auth Stream Error: $error',
      );

      debugPrintStack(stackTrace: stackTrace);
    },
  );

  // 6. Jalankan aplikasi.
  runApp(const BAPPlayManagerApp());
}

// =========================================================
// ROOT APPLICATION
// =========================================================

class BAPPlayManagerApp extends StatefulWidget {
  const BAPPlayManagerApp({super.key});

  @override
  State<BAPPlayManagerApp> createState() => _BAPPlayManagerAppState();
}

class _BAPPlayManagerAppState extends State<BAPPlayManagerApp> {
  @override
  void dispose() {
    authSubscription?.cancel();
    authSubscription = null;

    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      navigatorKey: AppNavigation.navigatorKey,
      title: 'BAP PlayManager',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.darkTheme,
      home: const SplashScreen(),
    );
  }
}
