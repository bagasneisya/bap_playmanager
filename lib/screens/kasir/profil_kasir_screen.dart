import 'package:material_ui/material_ui.dart';

import '../../widgets/account_page.dart';

class ProfilKasirScreen extends StatelessWidget {
  const ProfilKasirScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const AccountPage(roleLabel: 'Kasir');
  }
}
