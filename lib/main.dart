import 'dart:async';
import 'dart:ui' show DartPluginRegistrant;

import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'firebase_options.dart';
import 'screens/splash_screen.dart';
import 'screens/reset_password_screen.dart';
import 'services/alarm_services.dart';
import 'services/supabase_config.dart';
import 'theme/app_theme.dart';

final GlobalKey<NavigatorState> appNavigatorKey = GlobalKey<NavigatorState>();

bool pendingPasswordRecovery = false;
bool resetPageOpening = false;

StreamSubscription<AuthState>? authSubscription;

// =========================================================
// HANDLER FCM SAAT APLIKASI BERADA DI BACKGROUND
// =========================================================

@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(
  RemoteMessage message,
) async {
  WidgetsFlutterBinding.ensureInitialized();
  DartPluginRegistrant.ensureInitialized();

  try {
    // 1. Inisialisasi Firebase pada background isolate.
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );

    // 2. Inisialisasi Supabase pada background isolate.
    // Isolate background memiliki proses inisialisasi sendiri.
    await Supabase.initialize(
      url: SupabaseConfig.url,
      publishableKey: SupabaseConfig.publishableKey,
    );

    debugPrint('FCM Background Message: ${message.data}');

    // 3. Inisialisasi alarm lokal.
    await AlarmService.instance.initialize();

    // 4. Proses perintah FCM.
    await AlarmService.instance.handleRemoteMessage(message);

    debugPrint('Pesan FCM background berhasil diproses.');
  } catch (error, stackTrace) {
    debugPrint('Gagal memproses FCM background: $error');
    debugPrintStack(stackTrace: stackTrace);
  }
}

// =========================================================
// MEMULAI SINKRONISASI ALARM KASIR
// =========================================================

Future<void> handleKasirLogin() async {
  try {
    await AlarmService.instance.startKasirAlarmSync();

    debugPrint('Proses sinkronisasi alarm login selesai.');
  } catch (error, stackTrace) {
    debugPrint('Gagal memulai sinkronisasi alarm: $error');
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

  // 2. Mendaftarkan handler FCM background.
  FirebaseMessaging.onBackgroundMessage(
    firebaseMessagingBackgroundHandler,
  );

  // 3. Inisialisasi Supabase pada isolate utama.
  await Supabase.initialize(
    url: SupabaseConfig.url,
    publishableKey: SupabaseConfig.publishableKey,
  );

  // 4. Inisialisasi alarm lokal.
  try {
    await AlarmService.instance.initialize();

    debugPrint('Alarm Service berhasil diinisialisasi.');
  } catch (error, stackTrace) {
    debugPrint('Alarm Service Error: $error');
    debugPrintStack(stackTrace: stackTrace);
  }

  // 5. Listener autentikasi Supabase.
  authSubscription = Supabase.instance.client.auth.onAuthStateChange.listen(
    (data) async {
      try {
        // -------------------------------------------------
        // A. RESET PASSWORD
        // -------------------------------------------------

        if (data.event == AuthChangeEvent.passwordRecovery) {
          openResetPasswordPage();
          return;
        }

        // -------------------------------------------------
        // B. LOGIN ATAU PEMULIHAN SESI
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
        // Pembersihan alarm sudah dilakukan sebelum signOut()
        // melalui SupabaseService.logout(). Listener ini hanya
        // mencatat event agar tidak menghentikan alarm dua kali.

        if (data.event == AuthChangeEvent.signedOut) {
          debugPrint('Pengguna telah logout dari perangkat ini.');
        }
      } catch (error, stackTrace) {
        debugPrint('Auth State Handler Error: $error');
        debugPrintStack(stackTrace: stackTrace);
      }
    },
    onError: (error, stackTrace) {
      debugPrint('Supabase Auth Stream Error: $error');
      debugPrintStack(stackTrace: stackTrace);
    },
  );

  // 6. Menjalankan aplikasi.
  runApp(const BAPPlayManagerApp());
}

// =========================================================
// NAVIGASI RESET PASSWORD
// =========================================================

void openResetPasswordPage() {
  if (resetPageOpening) return;

  final navigator = appNavigatorKey.currentState;

  if (navigator == null) {
    pendingPasswordRecovery = true;
    return;
  }

  resetPageOpening = true;

  navigator
      .pushAndRemoveUntil(
    MaterialPageRoute(
      builder: (_) => const ResetPasswordScreen(),
    ),
    (route) => route.isFirst,
  )
      .then((_) {
    resetPageOpening = false;
  });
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
  void initState() {
    super.initState();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (pendingPasswordRecovery) {
        pendingPasswordRecovery = false;
        openResetPasswordPage();
      }
    });
  }

  @override
  void dispose() {
    authSubscription?.cancel();
    authSubscription = null;

    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      navigatorKey: appNavigatorKey,
      title: 'BAP PlayManager',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.darkTheme,
      home: const SplashScreen(),
    );
  }
}
