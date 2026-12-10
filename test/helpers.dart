import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:kaasi/data/kaasi_db.dart';
import 'package:kaasi/data/models.dart';
import 'package:kaasi/theme/kaasi_theme.dart';
import 'package:kaasi/widgets/app_icon.dart';

Future<KaasiDb> openWithStarters(String path) async {
  final db = await KaasiDb.open(path: path, factory: databaseFactoryFfi);
  await db.save(
    accounts: [
      Account(id: 'cash', name: 'Cash', subtitle: 'In your pocket', icon: ms('payments'), hue: Hue.gray, group: AccountGroup.cash, balance: 0),
      Account(id: 'main', name: 'Bank', subtitle: 'Bank account', icon: ms('account_balance'), hue: Hue.blue, group: AccountGroup.bank, balance: 0),
    ],
    positions: [0, 1],
  );
  return db;
}
