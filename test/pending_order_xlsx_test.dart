import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import '../lib/pending_order_summary.dart';
import '../lib/pending_order_xlsx.dart';
import '../lib/sales_report.dart';

SaleRow order(String id, String status, String customer, String name, List<Map<String,dynamic>> lines) =>
    SaleRow(id, {'status':status,'counterpartyId':customer,'counterpartyName':name,'lines':lines}, {}, (_) => null);
Map<String,dynamic> line(String id, String name, String unit, int q) =>
    {'productId':id,'productName':name,'unit':unit,'quantityMilli':q};
List<SaleRow> orders() => [
  order('a','pending','x','Nguyễn Văn A',[line('fish','cá thu','kg',500),line('squid','mực','kg',500)]),
  order('b','pending','x','Nguyễn Văn A',[line('fish','cá thu','kg',500)]),
  order('c','confirmed','x','Nguyễn Văn A',[line('fish','cá thu','kg',9000)]),
  order('d','cancelled','x','Nguyễn Văn A',[line('fish','cá thu','kg',9000)]),
  order('e','pending','y','Nguyễn Thị B',[line('sauce','nước mắm','lít',1000)]),
  order('f','pending','z','Nguyễn Văn A',[line('fish','cá thu','con',2000)]),
];

// Parse stored ZIP local entries, verify CRC and central directory pointers.
Map<String,String> unpack(Uint8List bytes) {
  final data=ByteData.sublistView(bytes);
  int u16(int i)=>data.getUint16(i,Endian.little);
  int u32(int i)=>data.getUint32(i,Endian.little);
  final entries=<String,String>{}, offsets=<String,int>{};
  var p=0;
  while(u32(p)==0x04034b50){
    expect(u16(p+8),0);
    final size=u32(p+18), n=u16(p+26), extra=u16(p+28);
    final name=utf8.decode(bytes.sublist(p+30,p+30+n));
    final start=p+30+n+extra, raw=bytes.sublist(start,start+size);
    // Independent reflected CRC implementation.
    var crc=0xffffffff;
    for(final b in raw){
      var x=(crc^b)&255;
      for(var i=0;i<8;i++){x=(x&1)!=0?(x>>>1)^0xedb88320:x>>>1;}
      crc=(crc>>>8)^x;
    }
    expect((crc^0xffffffff).toUnsigned(32),u32(p+14));
    entries[name]=utf8.decode(raw);offsets[name]=p;
    p=start+size;
  }
  final centralStart=p;
  for(var i=0;i<entries.length;i++){
    expect(u32(p),0x02014b50);
    final n=u16(p+28), extra=u16(p+30), comment=u16(p+32);
    final name=utf8.decode(bytes.sublist(p+46,p+46+n));
    expect(u32(p+42),offsets[name]);
    p+=46+n+extra+comment;
  }
  expect(u32(p),0x06054b50);
  expect(u16(p+10),entries.length);
  expect(u32(p+12),p-centralStart);
  expect(u32(p+16),centralStart);
  expect(p+22,bytes.length);
  return entries;
}

void main(){
  test('compact summary combines pending orders, excludes delivered and cancelled, preserves customer IDs',(){
    final groups=pendingSummaries(orders());
    expect(groups.length,3);
    expect(groups.first.description,'Nguyễn Văn A: 1 kg cá thu; 0,5 kg mực');
    expect(groups[1].description,'Nguyễn Thị B: 1 lít nước mắm');
    expect(groups[2].description,'Nguyễn Văn A: 2 con cá thu');
  });
  test('same item different units and customers lacking IDs stay separate',(){
    final groups=pendingSummaries([
      order('a','pending','','A',[line('fish','cá','kg',1250),line('fish','cá','con',1000)]),
      order('b','pending','','A',[line('fish','cá','kg',1000)]),
    ]);
    expect(groups.length,2);
    expect(groups.first.items,'1,25 kg cá; 1 con cá');
    expect(pendingQuantity(1000000),'1000');
    expect(pendingQuantity(1),'0,001');
  });
  test('local warning visible for incomplete data or unconfirmed action',(){
    final g=pendingSummaries([order('a','pending','x','A',[line('fish','cá','kg',0)])]).single;
    expect(g.hasIncompleteLines,isTrue);
    expect(g.warning(cached:true,localLabel:(_)=>'Hủy chờ đồng bộ'),contains('Hủy chờ đồng bộ'));
    expect(g.warning(cached:true,localLabel:(_)=>''),contains('Dữ liệu có thể chưa mới nhất'));
  });
  test('XLSX is a valid stored ZIP with literal Unicode cells and one row per customer',(){
    final entries=unpack(pendingOrdersXlsx(pendingSummaries(orders()),cached:false,localLabel:(_)=>''));
    expect(entries.keys,containsAll(['[Content_Types].xml','_rels/.rels','xl/workbook.xml','xl/_rels/workbook.xml.rels','xl/styles.xml','xl/worksheets/sheet1.xml']));
    final xml=entries['xl/worksheets/sheet1.xml']!;
    expect(xml,contains('1 kg cá thu; 0,5 kg mực'));
    expect(xml,contains('1 lít nước mắm'));
    expect(xml,contains('A1:C4'));
    expect(xml, isNot(contains('9 kg cá thu')));
    expect(RegExp('<row r=').allMatches(xml).length,4);
  });
  test('formula-like names are literal text and XML characters escaped',(){
    final g=pendingSummaries([order('a','pending','x','=1+1 & <A>',[line('fish','cá & mực','kg',500)])]);
    final xml=unpack(pendingOrdersXlsx(g,cached:true,localLabel:(_)=>'Chờ đồng bộ'))['xl/worksheets/sheet1.xml']!;
    expect(xml,contains('=1+1 &amp; &lt;A&gt;'));
    expect(xml,contains('0,5 kg cá &amp; mực'));
    expect(xml,contains('t="inlineStr"'));
    expect(xml,isNot(contains('<f>')));
    expect(xml,contains('Chờ đồng bộ'));
  });
}
