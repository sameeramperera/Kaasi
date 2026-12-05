import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:kasi/data/kasi_db.dart';
import 'package:kasi/data/models.dart';
import 'package:kasi/theme/kasi_theme.dart';
import 'package:kasi/widgets/app_icon.dart';

Future<KasiDb> openWithStarters(String path) async {
  final db = await KasiDb.open(path: path, factory: databaseFactoryFfi);
  await db.save(
    accounts: [
      Account(id: 'cash', name: 'Cash', subtitle: 'In your pocket', icon: ms('payments'), hue: Hue.gray, group: AccountGroup.cash, balance: 0),
      Account(id: 'main', name: 'Bank', subtitle: 'Bank account', icon: ms('account_balance'), hue: Hue.blue, group: AccountGroup.bank, balance: 0),
    ],
    positions: [0, 1],
  );
  return db;
}
