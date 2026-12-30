// Minimal OOXML workbook, no network, plugins or additional dependencies.
// ZIP uses stored entries (no compression), portable across Dart VM and Web.
import 'dart:convert';
import 'dart:typed_data';
import 'pending_order_summary.dart';
import 'preorder_logic.dart';
import 'sales_report.dart';

String _xml(String value) {
  final clean = String.fromCharCodes(value.runes.where((c) =>
      c == 9 || c == 10 || c == 13 ||
      (c >= 32 && c <= 0xd7ff) ||
      (c >= 0xe000 && c <= 0xfffd) || (c >= 0x10000 && c <= 0x10ffff)));
  return clean.replaceAll('&', '&amp;').replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;').replaceAll('"', '&quot;').replaceAll("'", '&apos;');
}

Uint8List pendingOrdersXlsx(List<PendingCustomerSummary> groups, {
  required bool cached, required String Function(String) localLabel,
}) {
  groups=groupedPendingSummaries(groups).values.expand((g)=>g).toList();
  const maxCell = 32767;
  String cell(String col, int row, String value, int style) {
    if (value.length > maxCell) throw StateError('Danh sách một khách quá dài cho một ô Excel. Hãy lọc phạm vi nhỏ hơn.');
    // inlineStr stores names and descriptions as literal text, never formulas.
    return '<c r="$col$row" s="$style" t="inlineStr"><is><t xml:space="preserve">${_xml(value)}</t></is></c>';
  }
  if (groups.length >= 1048576) throw StateError('Danh sách vượt giới hạn dòng Excel.');
  final sheet = StringBuffer('<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">'
      '<sheetViews><sheetView workbookViewId="0"><pane ySplit="1" topLeftCell="A2" activePane="bottomLeft" state="frozen"/></sheetView></sheetViews>'
      '<sheetFormatPr defaultRowHeight="18"/>'
      '<cols><col min="1" max="1" width="25" customWidth="1"/><col min="2" max="2" width="29" customWidth="1"/>'
      '<col min="3" max="3" width="80" customWidth="1"/><col min="4" max="4" width="44" customWidth="1"/></cols><sheetData>');
  sheet.write('<row r="1" ht="24" customHeight="1">${cell('A',1,'Nhóm khách',1)}${cell('B',1,'Tên khách hàng',1)}${cell('C',1,'Danh sách hàng chưa giao',1)}${cell('D',1,'Lưu ý',1)}</row>');
  for (var i = 0; i < groups.length; i++) {
    final row = i + 2, g = groups[i];
    final items = g.items.isEmpty ? 'Chưa có thông tin hàng' : g.items;
    final warning = g.warning(cached: cached, localLabel: localLabel);
    final lines = [(items.length / 70).ceil(), (g.name.length / 25).ceil(), (warning.length / 38).ceil(), 1]
        .reduce((a, b) => a > b ? a : b);
    final height = (lines * 19 + 8).clamp(27, 409);
    sheet.write('<row r="$row" ht="$height" customHeight="1">${cell('A',row,g.group,2)}${cell('B',row,g.name,2)}${cell('C',row,items,2)}${cell('D',row,warning,2)}</row>');
  }
  sheet.write('</sheetData><autoFilter ref="A1:D${groups.length+1}"/></worksheet>');
  return _workbook(sheet.toString(),'Đơn chưa giao');
}

/// Customer-facing price workbook; numbers remain real numeric Excel cells.
Uint8List customerPricesXlsx(List<({String name,String unit,int? price,String note})> rows,{required bool wholesale}) {
  String txt(String c,int r,String v,int style)=>'<c r="$c$r" s="$style" t="inlineStr"><is><t xml:space="preserve">${_xml(v)}</t></is></c>';
  if(rows.length>=1048576)throw StateError('Danh sách vượt giới hạn dòng Excel.');
  final sheet=StringBuffer('<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main"><sheetViews><sheetView workbookViewId="0"><pane ySplit="1" topLeftCell="A2" activePane="bottomLeft" state="frozen"/></sheetView></sheetViews><sheetFormatPr defaultRowHeight="23"/><cols><col min="1" max="1" width="38" customWidth="1"/><col min="2" max="2" width="12" customWidth="1"/><col min="3" max="3" width="20" customWidth="1"/><col min="4" max="4" width="44" customWidth="1"/></cols><sheetData>');
  sheet.write('<row r="1">${txt('A',1,'Tên hải sản',1)}${txt('B',1,'Đơn vị',1)}${txt('C',1,wholesale?'Giá sỉ (đ)':'Giá lẻ (đ)',1)}${txt('D',1,'Ghi chú',1)}</row>');
  for(var i=0;i<rows.length;i++){
    final x=rows[i],r=i+2;
    final height=((x.name.length/32).ceil()*19+8).clamp(27,409);
    final price=x.price==null?txt('C',r,'Chưa đặt',2):'<c r="C$r" s="3"><v>${x.price}</v></c>';
    sheet.write('<row r="$r" ht="$height" customHeight="1">${txt('A',r,x.name,2)}${txt('B',r,x.unit,2)}$price${txt('D',r,x.note,2)}</row>');
  }
  sheet.write('</sheetData><autoFilter ref="A1:D${rows.length+1}"/></worksheet>');
  return _workbook(sheet.toString(),wholesale?'Bảng giá sỉ':'Bảng giá lẻ');
}

Uint8List _workbook(String sheet,String title)=>_storedZip({
    '[Content_Types].xml': '<?xml version="1.0" encoding="UTF-8"?>'
        '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
        '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
        '<Default Extension="xml" ContentType="application/xml"/>'
        '<Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>'
        '<Override PartName="/xl/worksheets/sheet1.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>'
        '<Override PartName="/xl/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml"/></Types>',
    '_rels/.rels': '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
        '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/></Relationships>',
    'xl/workbook.xml': '<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">'
        '<sheets><sheet name="${_xml(title)}" sheetId="1" r:id="rId1"/></sheets></workbook>',
    'xl/_rels/workbook.xml.rels': '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
        '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet1.xml"/>'
        '<Relationship Id="rId2" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles" Target="styles.xml"/></Relationships>',
    'xl/styles.xml': '<styleSheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">'
        '<fonts count="2"><font><sz val="11"/><name val="Calibri"/></font><font><b/><color rgb="FFFFFFFF"/><sz val="11"/><name val="Calibri"/></font></fonts>'
        '<fills count="3"><fill><patternFill patternType="none"/></fill><fill><patternFill patternType="gray125"/></fill><fill><patternFill patternType="solid"><fgColor rgb="FF076F62"/><bgColor indexed="64"/></patternFill></fill></fills>'
        '<borders count="1"><border><left/><right/><top/><bottom/><diagonal/></border></borders>'
        '<cellStyleXfs count="1"><xf numFmtId="0" fontId="0" fillId="0" borderId="0"/></cellStyleXfs>'
        '<cellXfs count="4"><xf numFmtId="0" fontId="0" fillId="0" borderId="0" xfId="0"/>'
        '<xf numFmtId="0" fontId="1" fillId="2" borderId="0" xfId="0" applyFont="1" applyFill="1" applyAlignment="1"><alignment vertical="center" wrapText="1"/></xf>'
        '<xf numFmtId="0" fontId="0" fillId="0" borderId="0" xfId="0" applyAlignment="1"><alignment vertical="top" wrapText="1"/></xf><xf numFmtId="3" fontId="0" fillId="0" borderId="0" xfId="0" applyNumberFormat="1"/></cellXfs>'
        '<cellStyles count="1"><cellStyle name="Normal" xfId="0" builtinId="0"/></cellStyles></styleSheet>',
    'xl/worksheets/sheet1.xml': sheet,
  });

int _crc32(List<int> bytes) {
  var crc = 0xffffffff;
  for (final byte in bytes) {
    crc ^= byte;
    for (var i = 0; i < 8; i++) {
      crc = (crc >>> 1) ^ ((crc & 1) == 1 ? 0xedb88320 : 0);
    }
  }
  return (crc ^ 0xffffffff).toUnsigned(32);
}

Uint8List _storedZip(Map<String, String> files) {
  final out = BytesBuilder(), central = BytesBuilder();
  void header(BytesBuilder target, List<int> values, List<int> sizes) {
    final data = ByteData(sizes.fold(0,(a,b)=>a+b));
    var pos=0;
    for(var i=0;i<values.length;i++){
      if(sizes[i]==2) { data.setUint16(pos,values[i],Endian.little); }
      else { data.setUint32(pos,values[i],Endian.little); }
      pos+=sizes[i];
    }
    target.add(data.buffer.asUint8List());
  }
  for(final e in files.entries){
    final name=utf8.encode(e.key), data=utf8.encode(e.value), crc=_crc32(data), offset=out.length;
    if (offset + data.length + name.length + 30 > 0xffffffff) throw StateError('File Excel quá lớn.');
    header(out,[0x04034b50,20,0x800,0,0,33,crc,data.length,data.length,name.length,0],[4,2,2,2,2,2,4,4,4,2,2]);
    out.add(name);out.add(data);
    header(central,[0x02014b50,20,20,0x800,0,0,33,crc,data.length,data.length,name.length,0,0,0,0,0,offset],
      [4,2,2,2,2,2,2,4,4,4,2,2,2,2,2,4,4]);
    central.add(name);
  }
  final offset=out.length, length=central.length;
  out.add(central.takeBytes());
  header(out,[0x06054b50,0,0,files.length,files.length,length,offset,0],[4,2,2,2,2,4,4,2]);
  return out.takeBytes();
}

Uint8List supplierDemandXlsx(List<SupplierDemand> rows,{required bool shortageOnly}) {
  String cell(String col,int row,String value,int style)=>'<c r="$col$row" s="$style" t="inlineStr"><is><t xml:space="preserve">${_xml(value)}</t></is></c>';
  final sheet=StringBuffer('<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main"><cols><col min="1" max="1" width="35" customWidth="1"/><col min="2" max="2" width="20" customWidth="1"/><col min="3" max="3" width="70" customWidth="1"/></cols><sheetData>');
  sheet.write('<row r="1">${cell('A',1,'Hải sản',1)}${cell('B',1,shortageOnly?'Cần nhập thêm':'Tổng cần',1)}${cell('C',1,'Ghi chú nhu cầu tổng',1)}</row>');
  for(var i=0;i<rows.length;i++){final x=rows[i],r=i+2;sheet.write('<row r="$r" ht="38" customHeight="1">${cell('A',r,x.name,2)}${cell('B',r,'${pendingQuantity(shortageOnly?x.shortage:x.requested)} ${x.unit}',2)}${cell('C',r,x.noteText,2)}</row>');}
  sheet.write('</sheetData></worksheet>');
  return _workbook(sheet.toString(),'Gom hàng');
}

/// Detailed filtered sales, in the same group and within-group order as the screen.
Uint8List groupedSalesXlsx(List<SaleRow> rows,DateTime now,{required bool cached,required String Function(String) localLabel}) {
  final ordered=sortedSaleGroups(rows);
  if(ordered.length>=1048576)throw StateError('Danh sách vượt giới hạn dòng Excel.');
  String cell(String col,int row,String value,int style) {
    if(value.length>32767)throw StateError('Nội dung quá dài cho một ô Excel.');
    return '<c r="$col$row" s="$style" t="inlineStr"><is><t xml:space="preserve">${_xml(value)}</t></is></c>';
  }
  final sheet=StringBuffer('<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main"><sheetViews><sheetView workbookViewId="0"><pane ySplit="1" topLeftCell="A2" activePane="bottomLeft" state="frozen"/></sheetView></sheetViews><cols><col min="1" max="1" width="24" customWidth="1"/><col min="2" max="2" width="28" customWidth="1"/><col min="3" max="3" width="25" customWidth="1"/><col min="4" max="4" width="80" customWidth="1"/><col min="5" max="5" width="21" customWidth="1"/><col min="6" max="7" width="25" customWidth="1"/><col min="8" max="8" width="45" customWidth="1"/><col min="9" max="9" width="30" customWidth="1"/></cols><sheetData>');
  final headers=['Nhóm khách','Tên khách','Trạng thái','Hàng hóa','Thành tiền (đ)','Số điện thoại','Hẹn giao','Ghi chú / lưu ý','Mã đơn'];
  sheet.write('<row r="1" ht="24" customHeight="1">${List.generate(headers.length,(i)=>cell(String.fromCharCode(65+i),1,headers[i],1)).join()}</row>');
  for(var i=0;i<ordered.length;i++){
    final row=ordered[i],r=i+2;
    final warning=[row.note,if(cached)'Dữ liệu có thể chưa mới nhất',localLabel(row.id)].where((x)=>x.isNotEmpty).join('; ');
    final height=((row.items.length/68).ceil()*19+8).clamp(27,409);
    sheet.write('<row r="$r" ht="$height" customHeight="1">${cell('A',r,row.group,2)}${cell('B',r,row.name,2)}${cell('C',r,row.statusLabel(now),2)}${cell('D',r,row.items,2)}<c r="E$r" s="3"><v>${row.total}</v></c>${cell('F',r,row.phone,2)}${cell('G',r,row.scheduled?.toLocal().toIso8601String()??'',2)}${cell('H',r,warning,2)}${cell('I',r,row.id,2)}</row>');
  }
  sheet.write('</sheetData><autoFilter ref="A1:I${ordered.length+1}"/></worksheet>');
  return _workbook(sheet.toString(),'Đơn bán theo nhóm');
}
