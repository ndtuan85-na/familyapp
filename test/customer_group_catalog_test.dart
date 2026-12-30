import 'package:flutter_test/flutter_test.dart';
import '../lib/customer_group_catalog.dart';
void main(){
  test('trim spaces and case-insensitive deterministic group id',(){
    expect(checkedGroupName('  Khu   C  '),'Khu C');
    expect(groupCatalogKey('Khu C'),groupCatalogKey(' khu   c '));
    expect(groupCatalogKey('Khu A'),isNot(groupCatalogKey('Khu B')));
    expect(groupCatalogKey('Khu xạ trị'),isNot(groupCatalogKey('Khu xa tri')));
  });
  test('validate empty and length, normalize builtin group',(){
    expect(()=>checkedGroupName('  '),throwsStateError);
    expect(()=>checkedGroupName(List.filled(61,'a').join()),throwsStateError);
    expect(checkedGroupName('khu a'),'Khu A');
  });
}
