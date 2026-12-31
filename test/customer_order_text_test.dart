import 'package:flutter_test/flutter_test.dart';
import '../lib/customer_order_text.dart';
import '../lib/sales_report.dart';

SaleRow sample({Map<String,dynamic> extra=const {}})=>SaleRow('id',{
  'status':'pending','counterpartyName':'Khách A','counterpartyGroup':'Khu B',
  'grossVnd':2200000,'paidVnd':500000,'createdBy':'internal-user','counterpartyPhone':'0123456789',
  'lines':[
    {'productName':'Mực khô','quantityMilli':1000,'unit':'kg','total':1900000},
    {'productName':'Tôm he','quantityMilli':500,'unit':'kg','total':300000,'note':'Làm sạch'},
  ],...extra
},{},(_)=>null);
void main(){
  test('copy per order with exact VND and quantity formatting, not internal data',(){
    expect(customerOrderText(sample()),'Khách hàng: Khách A\n• Mực khô · 1 kg · 1.900.000 đ\n• Tôm he · 0,5 kg · 300.000 đ (Làm sạch)\nTổng tiền: 2.200.000 đ');
    final text=customerOrderText(sample());
    for(final secret in ['internal-user','0123456789','Khu B','500.000','Công nợ'])expect(text,isNot(contains(secret)));
  });
  test('include discount and surcharge, calculate from stored total',(){
    final text=customerOrderText(sample(extra:{'discountVnd':100000,'surchargeVnd':20000}));
    expect(text,contains('Tiền hàng: 2.200.000 đ'));
    expect(text,contains('Phụ thu: +20.000 đ'));
    expect(text,contains('Giảm giá: -100.000 đ'));
    expect(text,endsWith('Tổng tiền: 2.120.000 đ'));
  });
  test('reject mismatch, missing line amount, cancelled order, accept delivered',(){
    expect(()=>customerOrderText(sample(extra:{'grossVnd':120000})),throwsStateError);
    expect(()=>customerOrderText(sample(extra:{'lines':[{'productName':'Cá','quantityMilli':1000,'unit':'kg'}]})),throwsStateError);
    expect(()=>customerOrderText(sample(extra:{'status':'cancelled'})),throwsStateError);
    expect(customerOrderText(sample(extra:{'status':'confirmed'})),contains('2.200.000 đ'));
  });
}
