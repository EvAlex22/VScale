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
    expect(mergeCloudRecords(base, {'u':user}, base), {'u':user});
  });
  test('conflicting changes and orphan records stop synchronization', () {
    final base = {'u':user,'a':measurement(80)};
    expect(() => mergeCloudRecords(base, {'u':user,'a':measurement(81)},
      {'u':user,'a':measurement(82)}), throwsA(isA<CloudConflict>()));
    expect(() => mergeCloudRecords({'u':user}, {}, {'u':user,'b':measurement(81)}),
      throwsA(isA<CloudConflict>()));
  });
  test('canonical comparison ignores key order', () {
    expect(canonicalJson({'a':1,'b':2}), canonicalJson({'b':2,'a':1}));
  });
}
