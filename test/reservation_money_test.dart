import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/services.dart';
import '../lib/money_input.dart';
import '../lib/v2_api.dart';
void main(){
 test('VND formatting',(){expect(moneyText(1300000),'1.300.000');expect(const MoneyInput().formatEditUpdate(TextEditingValue.empty,const TextEditingValue(text:'200000')).text,'200.000');});
 test('Physical stock and reservations',(){final s=<String,dynamic>{'qtyMilli':5000,'holds':{'a':1000,'b':2000}};expect(FamilyApi.availableStock(s),2000);expect(FamilyApi.availableStock(s,excluding:'a'),3000);s['qtyMilli']=4000;(s['holds'] as Map).remove('a');expect(FamilyApi.availableStock(s),2000);(s['holds'] as Map).remove('b');expect(FamilyApi.availableStock(s),4000);});
 test('Wholesale fallback',(){expect(FamilyApi.wholesalePrice({'retailVnd':200000,'wholesaleVnd':0}),200000);expect(FamilyApi.wholesalePrice({'retailVnd':200000,'wholesaleVnd':180000}),180000);});
}
