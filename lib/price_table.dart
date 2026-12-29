import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

String priceNumber(int n)=>NumberFormat.decimalPattern('vi_VN').format(n);
String priceQuantity(int n)=>NumberFormat('0.###','vi_VN').format(n/1000);

class PriceRow {
  const PriceRow({required this.id,required this.name,required this.unit,
    required this.retail,required this.wholesale,required this.physical,required this.available,
    this.tierThreshold=0,this.tierPrice=0,this.fallbackWholesale=false});
  final String id,name,unit;
  final int? retail,wholesale,physical,available;
  final int tierThreshold,tierPrice;
  final bool fallbackWholesale;
  bool get hasTier=>tierThreshold>0&&tierPrice>0;
  String get tierText=>hasTier?'Từ ${priceQuantity(tierThreshold)} $unit: ${priceNumber(tierPrice)} đ/$unit':'';
  int? price(bool wholesaleMode)=>wholesaleMode?wholesale:retail;
}

/// A dense, ruled table. Units appear with the name, prices are right aligned,
/// and the available stock is shown above the physical stock in one column.
class CompactPriceTable extends StatelessWidget{
  const CompactPriceTable({super.key,required this.rows,this.onEdit});
  final List<PriceRow> rows;
  final ValueChanged<String>? onEdit;
  static const retailColor=Color(0xff08766c),wholesaleColor=Color(0xffa65c16);
  static const borderColor=Color(0xffd5e0dc);
  Widget cell(Widget child,{Alignment align=Alignment.centerLeft})=>Padding(
    padding:const EdgeInsets.symmetric(horizontal:5,vertical:7),
    child:Align(alignment:align,child:child));
  Widget header(String text,{Color? color,TextAlign align=TextAlign.left})=>cell(
    Text(text,textAlign:align,style:TextStyle(fontSize:12,fontWeight:FontWeight.w800,color:color)),
    align:align==TextAlign.left?Alignment.centerLeft:Alignment.centerRight);
  Widget number(String value,Color color)=>FittedBox(fit:BoxFit.scaleDown,alignment:Alignment.centerRight,
    child:Text(value,style:TextStyle(fontSize:14,fontWeight:FontWeight.w700,color:color)));
  Widget priceCell(int? amount,Color color,{String note=''})=>cell(Column(
    crossAxisAlignment:CrossAxisAlignment.end,mainAxisSize:MainAxisSize.min,children:[
      number(amount==null?'—':priceNumber(amount),color),
      if(note.isNotEmpty)Text(note,textAlign:TextAlign.right,style:const TextStyle(fontSize:10,color:Colors.blueGrey)),
    ]),align:Alignment.centerRight);
  @override Widget build(BuildContext context)=>LayoutBuilder(builder:(context,c){
    // At high accessibility text scaling, allow horizontal scrolling rather
    // than truncating names or overflowing a phone.
    final scale=MediaQuery.textScalerOf(context).scale(14)/14;
    final minWidth=300.0*(scale>1.15?scale:1.0);
    final width=c.maxWidth<minWidth?minWidth:c.maxWidth;
    return SingleChildScrollView(scrollDirection:Axis.horizontal,child:SizedBox(width:width,child:Table(
      border:TableBorder.all(color:borderColor,width:.8),
      columnWidths:const {0:FlexColumnWidth(1.55),1:FlexColumnWidth(1),2:FlexColumnWidth(1),3:FlexColumnWidth(.9)},
      defaultVerticalAlignment:TableCellVerticalAlignment.middle,
      children:[
        TableRow(decoration:const BoxDecoration(color:Color(0xffe3f1ed)),children:[
          header('Tên hải sản'),header('Giá lẻ',color:retailColor,align:TextAlign.right),
          header('Giá sỉ',color:wholesaleColor,align:TextAlign.right),header('Có thể bán',align:TextAlign.right),
        ]),
        for(var i=0;i<rows.length;i++)TableRow(
          decoration:BoxDecoration(color:i.isEven?Colors.white:const Color(0xfff5f8f7)),
          children:[
            InkWell(onTap:onEdit==null?null:()=>onEdit!(rows[i].id),child:cell(Column(
              crossAxisAlignment:CrossAxisAlignment.start,mainAxisSize:MainAxisSize.min,children:[
                Text(rows[i].name,style:const TextStyle(fontSize:13,fontWeight:FontWeight.w700,color:Color(0xff193b36))),
                Text(rows[i].unit,style:const TextStyle(fontSize:11,color:Colors.blueGrey)),
              ]))),
            priceCell(rows[i].retail,retailColor,note:rows[i].hasTier?'≥ ${priceQuantity(rows[i].tierThreshold)} ${rows[i].unit}: ${priceNumber(rows[i].tierPrice)}':''),
            priceCell(rows[i].wholesale,wholesaleColor,note:rows[i].fallbackWholesale?'= giá lẻ':''),
            cell(Column(crossAxisAlignment:CrossAxisAlignment.end,mainAxisSize:MainAxisSize.min,children:[
              number(rows[i].available==null?'—':priceQuantity(rows[i].available!),rows[i].available==null||rows[i].available==0?Colors.red:retailColor),
              Text('Kho: ${rows[i].physical==null?'—':priceQuantity(rows[i].physical!)}',textAlign:TextAlign.right,style:const TextStyle(fontSize:10,color:Colors.blueGrey)),
            ]),align:Alignment.centerRight),
          ]),
      ],
    )));
  });
}
