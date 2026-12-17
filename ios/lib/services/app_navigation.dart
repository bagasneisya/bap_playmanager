import 'package:material_ui/material_ui.dart';

/// Menyimpan NavigatorKey dan status alur pemulihan password dari deep link.
class AppNavigation {
  AppNavigation._();

  static final GlobalKey<NavigatorState> navigatorKey =
      GlobalKey<NavigatorState>();

  static bool _pendingPasswordRecovery = false;
  static bool _passwordRecoveryRouteOpen = false;

  static bool get isPasswordRecoveryRouteOpen =>
      _passwordRecoveryRouteOpen;

  /// Membuka layar recovery setelah Supabase memvalidasi link email.
  /// Builder diberikan dari main.dart agar service navigasi tidak bergantung
  /// pada screen tertentu.
  static void openPasswordRecovery(WidgetBuilder builder) {
    final navigator = navigatorKey.currentState;

    if (navigator == null) {
      _pendingPasswordRecovery = true;
      return;
    }

    if (_passwordRecoveryRouteOpen) return;

    _passwordRecoveryRouteOpen = true;
    navigator
        .push<void>(
          MaterialPageRoute<void>(
            settings: const RouteSettings(name: '/password-recovery'),
            builder: builder,
          ),
        )
        .whenComplete(markPasswordRecoveryRouteClosed);
  }

  /// Diambil oleh SplashScreen jika auth event tiba sebelum Navigator siap.
  static bool takePendingPasswordRecovery() {
    if (!_pendingPasswordRecovery) return false;
    _pendingPasswordRecovery = false;
    _passwordRecoveryRouteOpen = true;
    return true;
  }

  static void markPasswordRecoveryRouteClosed() {
    _passwordRecoveryRouteOpen = false;
  }
}
