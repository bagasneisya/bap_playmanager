import 'package:material_ui/material_ui.dart';

import '../../widgets/account_page.dart';

class AkunAdminScreen extends StatelessWidget {
  const AkunAdminScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const AccountPage(roleLabel: 'Admin');
  }
}
