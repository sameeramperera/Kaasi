import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../data/kaasi_store.dart';
import '../lend_borrow_screen.dart';
import 'web_kit.dart';

/// Lend & borrow: who owes you and whom you owe.
class WebLendBorrow extends StatelessWidget {
  const WebLendBorrow({super.key});

  @override
  Widget build(BuildContext context) {
    final n = context.select<KaasiStore, int>((s) => s.accounts.where((a) => a.isLoan && !a.archived).length);
    return WebPage(
      title: 'Lend & borrow',
      subtitle: n == 0 ? 'Who owes whom' : '$n open',
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(constraints: BoxConstraints(maxWidth: 720), child: LendBorrowBody()),
      ),
    );
  }
}
