import 'package:flutter_test/flutter_test.dart';
import 'package:seafood_family_app/customer_search.dart';
import 'package:seafood_family_app/suggestion_history.dart';

void main() {
  test('Vietnamese text, partial words, reversed words, initials and categories', () {
    expect(CustomerSearch.matches('Tôm sú', '', 'tom su'), isTrue);
    expect(CustomerSearch.matches('Tôm sú', '', 'su to'), isTrue);
    expect(CustomerSearch.matches('Tôm sú', '', 'ts'), isTrue);
    expect(CustomerSearch.matches('To\u0302m sú', '', 'tom'), isTrue);
    expect(CustomerSearch.matches('Mực ống', '', 'mu dong'), isFalse);
    expect(CustomerSearch.matches('Cá thu', '', 'ca dong', extra:'Đông lạnh'), isTrue);
    expect(CustomerSearch.matches('Cá thu', '', 'xxx'), isFalse);
  });
  test('Multiple phones, Vietnamese prefix and individual number matching', () {
    const phones = '+84 912 345 678 / 0987654321';
    expect(CustomerSearch.matches('Chị Lan', phones, '0912345678'), isTrue);
    expect(CustomerSearch.matches('Chị Lan', phones, '0987'), isTrue);
    expect(CustomerSearch.matches('Chị Lan', phones, '6780987'), isFalse);
    expect(CustomerSearch.matches('Chị Lan', phones, 'abc 0987'), isFalse);
    expect(CustomerSearch.isPhoneQuery('+84 912 345 678'), isTrue);
  });
  test('Exact result beats frequency; history and partner rank on blank query', () {
    final items = ['Tôm hùm', 'Tôm', 'Tôm sú'];
    int count(String name) => name == 'Tôm hùm' ? 10 : 0;
    int preferred(String name) => name == 'Tôm sú' ? 1 : 0;
    expect(CustomerSearch.ordered(items, 'tom', name:(v)=>v, count:count).first, 'Tôm');
    expect(CustomerSearch.ordered(items, '', name:(v)=>v, count:count).first, 'Tôm hùm');
    expect(CustomerSearch.ordered(items, '', name:(v)=>v, count:count,preferred:preferred).first, 'Tôm sú');
  });
  test('History includes completed transactions only and deduplicates product lines', () {
    Map<String,dynamic> row(String kind,String status,String party,int time,List<String> products) =>
      {'kind':kind,'status':status,'counterpartyId':party,'createdAt':time,
       'lines':[for(final id in products) {'productId':id}]};
    final h=SuggestionHistory.fromRows([
      row('purchase','posted','s',10,['tom','tom']),
      row('purchase','posted','s',20,['ca']),
      row('sale','posted','c',30,['tom','tom']),
      row('sale','pending','c',40,['ca']),
      row('sale','cancelled','c',50,['ca']),
      row('sale_return','posted','c',60,['ca']),
    ],(v)=>v as int);
    expect(h.purchased, {'tom','ca'});
    expect(h.partyCounts('purchase'), {'s':2});
    expect(h.partyRecent('purchase'), {'s':20});
    expect(h.partyCounts('sale'), {'c':1});
    expect(h.productCounts('sale'), {'tom':1});
    expect(h.productCounts('purchase'), {'tom':1,'ca':1});
    expect(h.partnerProducts('sale','c'), {'tom':1});
    expect(h.partnerProducts('sale','other'), isEmpty);
  });
}
