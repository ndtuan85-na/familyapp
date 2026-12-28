import 'package:flutter_test/flutter_test.dart';
import 'package:seafood_family_app/family_names.dart';
void main(){
  test('known identities canonicalize legacy names and exact emails',(){
    expect(knownFamilyName([uyenUid]),'Uyên');
    expect(knownFamilyName(['Quỹ NDTUAN.689@gmail.com']),'Tuấn');
    expect(knownFamilyName([uyenEmail]),'Uyên');
    expect(fundName('person_$uyenUid',{'name':'Quỹ $uyenUid','balance':25000}), 'Quỹ Uyên');
    expect(fundName('person_other',{'name':'Quỹ $tuanEmail','balance':10000}), 'Quỹ Tuấn');
    expect(fundName('manual',{'name':'Tiền mặt'}),'Tiền mặt');
  });
  test('infer only exact two member household and prefer owner identity',(){
    expect(householdAlias('other',[uyenUid,'other']),'Tuấn');
    expect(householdAlias('other',[uyenUid,'other','third']),isNull);
    expect(householdAlias('other',['other','unknown']),isNull);
    expect(fundName('person_other',{'name':'Quỹ Uyên'},alias:'Tuấn'),'Quỹ Tuấn');
    expect(fundName('person_$uyenUid',{},alias:'Tuấn'),'Quỹ Uyên');
  });
}
