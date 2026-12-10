import 'kaasi_data.dart';
import 'models.dart';

/// The phone's database, or the phone over the network in the browser.
abstract interface class KaasiStorage {
  Future<List<Account>> accounts();
  Future<List<Entry>> entries();
  Future<List<Detection>> detections();
  Future<List<Category>> categories();

  Future<void> save({
    List<Account> accounts = const [],
    List<int> positions = const [],
    List<Entry> entries = const [],
    List<Category> categories = const [],
    List<String> deleteAccounts = const [],
    List<String> deleteEntries = const [],
    List<Detection> detections = const [],
    List<String> deleteDetections = const [],
  });

  Future<void> replaceAll(KaasiData data);
}
