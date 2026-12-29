import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'pending_order_xlsx.dart';
import 'price_table.dart';
import 'sales_export.dart';

const priceImagePageSize=18;
typedef CustomerPrice=({String name,String unit,int? price,String note});

/// Deliberately omit stock, cost, and the other selling price.
List<CustomerPrice> customerPriceRows(List<PriceRow> rows,bool wholesale)=>
  [for(final r in rows)(name:r.name,unit:r.unit,price:r.price(wholesale),note:wholesale?'':r.tierText)];

Future<Uint8List> customerPricesPng(List<CustomerPrice> rows,{required bool wholesale,required DateTime date,required int page,required int pages})async{
  final title=wholesale?'BẢNG GIÁ BÁN SỈ':'BẢNG GIÁ BÁN LẺ';
  const width=900.0,margin=26.0,usable=width-margin*2;
  const nameWidth=450.0,unitWidth=95.0,priceWidth=usable-nameWidth-unitWidth;
  const ink=Color(0xff193b36),green=Color(0xff08766c),orange=Color(0xffaa631e),rule=Color(0xffd6e5df);
  final color=wholesale?orange:green;
  TextPainter layout(String text,double w,{double size=24,Color color=ink,bool bold=false,TextAlign align=TextAlign.left}){
    return TextPainter(text:TextSpan(text:text,style:TextStyle(fontSize:size,color:color,fontWeight:bold?FontWeight.w700:FontWeight.w400)),textDirection:ui.TextDirection.ltr,textAlign:align)..layout(minWidth:w,maxWidth:w);
  }
  final nameTexts=[for(final r in rows)layout(r.name,nameWidth-24,bold:true)];
  final unitTexts=[for(final r in rows)layout(r.unit,unitWidth-10,size:20)];
  final priceTexts=[for(final r in rows)layout(r.price==null?'Chưa đặt':priceNumber(r.price!),priceWidth-20,color:color,bold:true,align:TextAlign.right)];
  final notes=[for(final r in rows)layout(r.note,usable-24,size:19,color:color)];
  final mainHeights=[for(var i=0;i<rows.length;i++)
    [52.0,nameTexts[i].height+20,unitTexts[i].height+20,priceTexts[i].height+20].reduce((a,b)=>a>b?a:b)];
  final heights=[for(var i=0;i<rows.length;i++) mainHeights[i]+(rows[i].note.isEmpty?0:notes[i].height+9)];
  final height=(178+heights.fold<double>(0,(a,b)=>a+b)+54).ceil();
  final recorder=ui.PictureRecorder(),canvas=Canvas(recorder);
  canvas.drawRect(Rect.fromLTWH(0,0,width,height.toDouble()),Paint()..color=Colors.white);
  canvas.drawRect(const Rect.fromLTWH(0,0,width,9),Paint()..color=green);
  void draw(String text,double x,double y,double w,{double size=24,Color color=ink,bool bold=false,TextAlign align=TextAlign.left}){
    final p=layout(text,w,size:size,color:color,bold:bold,align:align);
    p.paint(canvas,Offset(x,y));p.dispose();
  }
  draw('TÂM AN · HẢI SẢN GIA ĐÌNH',margin,24,usable,size:20,color:green,bold:true);
  draw(title,margin,56,usable,size:32,color:color,bold:true);
  draw('Ngày ${DateFormat('dd/MM/yyyy').format(date)} · Trang $page/$pages',margin,104,usable,size:20);
  var y=136.0;
  canvas.drawRect(Rect.fromLTWH(margin,y,usable,42),Paint()..color=const Color(0xffe3f1ed));
  draw('Tên hải sản',margin+12,y+8,nameWidth-24,bold:true,size:23);
  draw('ĐVT',margin+nameWidth+5,y+8,unitWidth-10,bold:true,size:20);
  draw('Giá (đ/ĐVT)',margin+nameWidth+unitWidth+8,y+8,priceWidth-20,bold:true,size:22,align:TextAlign.right);
  y+=42;
  for(var i=0;i<rows.length;i++){
    final r=rows[i],h=heights[i],mainHeight=mainHeights[i];
    canvas.drawRect(Rect.fromLTWH(margin,y,usable,h),Paint()..color=i.isEven?Colors.white:const Color(0xfff4f8f6));
    nameTexts[i].paint(canvas,Offset(margin+12,y+10));
    unitTexts[i].paint(canvas,Offset(margin+nameWidth+5,y+10));
    priceTexts[i].paint(canvas,Offset(margin+nameWidth+unitWidth+8,y+10));
    if(r.note.isNotEmpty)notes[i].paint(canvas,Offset(margin+12,y+mainHeight));
    canvas.drawLine(Offset(margin,y+h),Offset(width-margin,y+h),Paint()..color=rule);
    y+=h;
  }
  draw('Đơn giá tính theo đơn vị ghi trong bảng.',margin,y+14,usable,size:19,color:Colors.blueGrey);
  for(final p in [...nameTexts,...unitTexts,...priceTexts,...notes])p.dispose();
  final picture=recorder.endRecording();
  try{
    final image=await picture.toImage(width.toInt(),height);
    try{
      final bytes=await image.toByteData(format:ui.ImageByteFormat.png);
      if(bytes==null)throw StateError('Không tạo được ảnh bảng giá.');
      return bytes.buffer.asUint8List(bytes.offsetInBytes,bytes.lengthInBytes);
    }finally{image.dispose();}
  }finally{picture.dispose();}
}

Future<void> showPriceExport(BuildContext context,List<PriceRow> rows,{required bool Function() sessionValid})async{
  if(rows.isEmpty||!sessionValid())return;
  // Confirm which price is public before generating any file.
  final choice=await showDialog<({bool wholesale,bool image})>(context:context,builder:(ctx){
    bool wholesale=false;
    return StatefulBuilder(builder:(ctx,refresh)=>AlertDialog(
      title:const Text('Xuất bảng giá gửi khách'),
      content:Column(mainAxisSize:MainAxisSize.min,children:[
        Text('${rows.length} mặt hàng theo bộ lọc hiện tại. Không kèm tồn kho, giá vốn hoặc giá còn lại.'),
        RadioListTile<bool>(title:const Text('Giá bán lẻ'),value:false,groupValue:wholesale,onChanged:(v)=>refresh(()=>wholesale=v??false)),
        RadioListTile<bool>(title:const Text('Giá bán sỉ'),value:true,groupValue:wholesale,onChanged:(v)=>refresh(()=>wholesale=v??true)),
      ]),
      actions:[TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('Đóng')),
        OutlinedButton(onPressed:()=>Navigator.pop(ctx,(wholesale:wholesale,image:false)),child:const Text('Excel')),
        FilledButton(onPressed:()=>Navigator.pop(ctx,(wholesale:wholesale,image:true)),child:const Text('Ảnh PNG'))],
    ));
  });
  if(choice==null||!context.mounted||!sessionValid())return;
  final data=customerPriceRows(rows,choice.wholesale);
  final now=DateTime.now(),name='TamAn_gia_${choice.wholesale?'si':'le'}_${DateFormat('yyyyMMdd_HHmmss').format(now)}';
  try{
    if(!choice.image){
      await exportPriceFile('$name.xlsx',customerPricesXlsx(data,wholesale:choice.wholesale),'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet');
    }else{
      final pages=(data.length/priceImagePageSize).ceil();
      int? page=1;
      if(pages>1){
        page=await showDialog<int>(context:context,builder:(ctx)=>SimpleDialog(title:const Text('Chọn trang ảnh để tải'),children:[
          for(var i=1;i<=pages;i++)SimpleDialogOption(onPressed:()=>Navigator.pop(ctx,i),child:Text('Trang $i/$pages · Mặt hàng ${(i-1)*priceImagePageSize+1}–${(i*priceImagePageSize).clamp(1,data.length)}')),
        ]));
      }
      if(page==null||!context.mounted||!sessionValid())return;
      final subset=data.skip((page-1)*priceImagePageSize).take(priceImagePageSize).toList();
      final bytes=await customerPricesPng(subset,wholesale:choice.wholesale,date:now,page:page,pages:pages);
      if(!context.mounted||!sessionValid())return;
      await exportPriceFile('${name}_trang_$page.png',bytes,'image/png');
    }
    if(context.mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Đã gửi file để tải/chia sẻ. Kiểm tra ứng dụng Tệp trên iPhone.')));
  }catch(e){if(context.mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('Không xuất được bảng giá: $e')));}
}
