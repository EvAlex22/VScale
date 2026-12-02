import 'package:flutter_test/flutter_test.dart';
import 'package:bioscale_mobile/services/cloud_sync.dart';

void main() {
  final user = {'kind':'users','data':{'name':'Test'}};
  Map<String,dynamic> measurement(int weight) =>
      {'kind':'measurements','data':{'owner':'u','weight_kg':weight}};
  test('independent offline measurements merge and retain stable IDs', () {
    expect(mergeCloudRecords({'u':user}, {'u':user,'a':measurement(80)},
      {'u':user,'b':measurement(81)}).keys.toSet(), {'u','a','b'});
  });
  test('deletion propagates without resurrection', () {
    final base = {'u':user,'a':measurement(80)};
    final result = mergeCloudRecords(base, {'u':user}, base);
    expect(result.keys.toSet(), {'u'});
  });
  test('conflicting changes and orphan records stop synchronization', () {
    final base = {'u':user,'a':measurement(80)};
    expect(() => mergeCloudRecords(base, {'u':user,'a':measurement(81)},
      {'u':user,'a':measurement(82)}), throwsA(isA<CloudConflict>()));
    expect(() => mergeCloudRecords({'u':user}, {}, {'u':user,'b':measurement(81)}),
      throwsA(isA<CloudConflict>()));
  });
  test('clear history survives stale server records and concurrent new records', () {
    final cutoff = DateTime.utc(2026, 12, 2, 10).millisecondsSinceEpoch;
    final cleared = {'kind':'users','data':{'name':'Test','history_cleared_ms':cutoff}};
    Map<String,dynamic> dated(String when) =>
        {'kind':'measurements','data':{'owner':'u','measured_at':when}};
    final old = dated('2026-12-02T09:00:00Z');
    final newer = dated('2026-12-02T11:00:00Z');
    final result = mergeCloudRecords({'u':user}, {'u':cleared},
        {'u':user,'old':old,'new':newer});
    expect(result.keys.toSet(), {'u','new'});
    expect(result['u']['data']['history_cleared_ms'], cutoff);
    final mergedAgain = mergeCloudRecords(result, result,
        {'u':user,'old':old,'new':newer});
    expect(mergedAgain.keys.toSet(), {'u','new'});
    expect(mergedAgain['u']['data']['history_cleared_ms'], cutoff);
  });
  test('durable individual deletion overrides an unacknowledged cloud insert', () {
    expect(mergeCloudRecords({'u':user}, {'u':user},
      {'u':user,'a':measurement(80)},deletedMeasurementIds:{'a'}).keys.toSet(), {'u'});
  });
  test('canonical comparison ignores key order', () {
    expect(canonicalJson({'a':1,'b':2}), canonicalJson({'b':2,'a':1}));
  });
}
