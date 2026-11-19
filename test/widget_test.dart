
import 'package:flutter_test/flutter_test.dart';
import 'package:bap_playmanager/main.dart';

void main() {
  testWidgets('BAP PlayManager menampilkan Splash Screen',
      (WidgetTester tester) async {
    
    // Menampilkan aplikasi
    await tester.pumpWidget(const BAPPlayManagerApp());

    // Memastikan judul Splash Screen muncul
    expect(
      find.text('Main lancar Kelola pintar'),
      findsOneWidget,
    );

    // Memastikan deskripsi muncul
    expect(
      find.text('Satu kendali untuk seluruh rental Anda.'),
      findsOneWidget,
    );

    // Memastikan informasi versi muncul
    expect(
      find.text('© BAP PlayManager • Versi 1.0.0'),
      findsOneWidget,
    );
  });
}
