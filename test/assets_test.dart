import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:kasi/data/kasi_data.dart';
import 'package:kasi/data/kasi_store.dart';
import 'package:kasi/data/models.dart';
import 'package:kasi/theme/kasi_theme.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('assets add to net worth and can be edited and deleted', () {
    final s = KasiStore();
    final before = s.netWorth;
    s.saveAsset(name: 'Car', kind: AssetKind.vehicle.name, value: 6500000);
    expect(s.netWorth, before + 6500000);
    final car = s.assets.single;
    s.saveAsset(id: car.id, name: 'Car', kind: AssetKind.vehicle.name, value: 6000000);
    expect((s.assets.length, s.assetsTotal), (1, 6000000));
    s.deleteAsset(car.id);
    expect(s.netWorth, before);
  });

  test('assets are shared with the browser, kept across restarts and restored from a backup', () async {
    final s = KasiStore()..saveAsset(name: 'Gold chain', kind: AssetKind.gold.name, value: 250000);
    await s.flush();
    await Future<void>.delayed(Duration.zero);

    final browser = KasiStore()..applySharedSettings(s.sharedSettings);
    expect(browser.assets.single.name, 'Gold chain');

    final later = KasiStore();
    await later.loadSettings();
    expect(later.assets.single.kind, AssetKind.gold.name);

    await later.restore(KasiData(accounts: [], entries: [], categories: [], settings: {}));
    expect(later.assets, isEmpty);
    await later.restore(KasiData(accounts: [], entries: [], categories: [], settings: s.sharedSettings));
    expect(later.assets.single.value, 250000);
  });

  test('a new asset type is kept, and deleting it moves its assets to Other', () async {
    final s = KasiStore();
    final land = s.saveAssetType(label: 'Land', icon: 'yard', hue: Hue.green);
    s.saveAsset(name: 'Plot', kind: land, value: 900000);
    expect((s.assetType(land).label, s.assetTypes.last.id), ('Land', AssetKind.other.name));
    await s.flush();
    await Future<void>.delayed(Duration.zero);
    final later = KasiStore();
    await later.loadSettings();
    expect(later.assetType(later.assets.single.kind).label, 'Land');
    expect((KasiStore()..applySharedSettings(s.sharedSettings)).customAssetTypes.single.icon, 'yard');
    s.deleteAssetType(land);
    expect(s.customAssetTypes, isEmpty);
    expect(s.assets.single.kind, AssetKind.other.name);
  });
}
