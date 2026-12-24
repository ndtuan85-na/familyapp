import 'dart:convert';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'contact_picker.dart';
import 'contact_vcard.dart';
export 'contact_vcard.dart' show contactPhoneKey;

class PhoneContactsScreen extends StatefulWidget {
  const PhoneContactsScreen({super.key});
  @override
  State<PhoneContactsScreen> createState()=>_PhoneContactsState();
}
class _PhoneContactsState extends State<PhoneContactsScreen>{
  List<Map<String,String>> rows=[];
  String query='', status='';
  bool busy=false;
  Future<void> _selectNative() async {
    setState(()=>busy=true);
    try{
      // Invoke immediately from the button's user gesture.
      final selected=await pickPhoneContacts();
      if(mounted&&selected.isNotEmpty)setState((){rows=selected;query='';status='';});
    }catch(_){if(mounted)setState(()=>status='Không mở được danh bạ. Hãy chọn tệp .vcf hoặc nhập/dán thông tin.');}
    finally{if(mounted)setState(()=>busy=false);}
  }
  Future<void> _openFile() async {
    setState(()=>busy=true);
    try{
      final result=await FilePicker.platform.pickFiles(type:FileType.any,withData:true,allowMultiple:false);
      if(result==null||!mounted)return;
      final file=result.files.single;
      if(!file.name.toLowerCase().endsWith('.vcf')||file.size>5*1024*1024||file.bytes==null)throw const FormatException('Chọn tệp .vcf tối đa 5 MB.');
      final parsed=parseContactVcards(utf8.decode(file.bytes!).replaceFirst('\uFEFF',''));
      if(parsed.isEmpty)throw const FormatException('Không tìm thấy liên hệ vCard UTF-8.');
      if(mounted)setState((){rows=parsed;query='';status=parsed.length>=5000?'Chỉ hiển thị tối đa 5.000 mục.':'';});
    }catch(e){if(mounted)setState(()=>status='Không đọc được tệp danh bạ: $e');}
    finally{if(mounted)setState(()=>busy=false);}
  }
  Future<void> _use(Map<String,String> row) async {
    var name=row['name']??'', phone=row['phone']??'';
    final result=await showDialog<Map<String,String>>(context:context,builder:(ctx)=>StatefulBuilder(builder:(ctx,refresh)=>AlertDialog(
      title:const Text('Thông tin khách hàng'),
      content:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,children:[
        TextFormField(initialValue:name,decoration:const InputDecoration(labelText:'Tên khách hàng'),maxLength:120,onChanged:(v)=>refresh(()=>name=v)),
        TextFormField(initialValue:phone,decoration:const InputDecoration(labelText:'Số điện thoại'),keyboardType:TextInputType.phone,maxLength:40,onChanged:(v)=>refresh(()=>phone=v)),
      ])),
      actions:[TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('Quay lại')),
        FilledButton(onPressed:name.trim().isEmpty||name.trim().length>120||phone.trim().length>40?null:()=>Navigator.pop(ctx,{'name':name.trim(),'phone':phone.trim()}),child:const Text('Chọn khách'))],
    )));
    if(mounted&&result!=null)Navigator.pop(context,result);
  }
  @override
  Widget build(BuildContext context){
    final term=query.trim().toLowerCase();
    final visible=rows.where((r)=>term.isEmpty||r.values.any((v)=>v.toLowerCase().contains(term))).toList();
    return Scaffold(appBar:AppBar(title:const Text('Chọn từ danh bạ')),body:SafeArea(child:Column(children:[
      Padding(padding:const EdgeInsets.all(16),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
        if(phonePickerAvailable()) FilledButton.icon(onPressed:busy?null:_selectNative,icon:const Icon(Icons.contacts_outlined),label:const Text('Mở danh bạ điện thoại'))
        else const Text('Trên iPhone: mở Danh bạ → Danh sách → giữ danh sách → Xuất, lưu tệp .vcf vào Tệp. Sau đó chọn tệp tại đây.'),
        OutlinedButton.icon(onPressed:busy?null:_openFile,icon:const Icon(Icons.folder_open),label:const Text('Chọn tệp danh bạ (.vcf)')),
        TextButton.icon(onPressed:busy?null:()=>_use({}),icon:const Icon(Icons.edit_outlined),label:const Text('Nhập hoặc dán tên, số điện thoại')),
        const Text('Chỉ thông tin khách được chọn mới đưa vào phiếu; danh bạ không tải lên máy chủ.',style:TextStyle(fontSize:12)),
        if(busy)const LinearProgressIndicator(),
        if(status.isNotEmpty)Text(status),
        if(rows.isNotEmpty)TextField(decoration:const InputDecoration(prefixIcon:Icon(Icons.search),labelText:'Tìm tên hoặc số điện thoại'),onChanged:(v)=>setState(()=>query=v)),
      ])),
      Expanded(child:ListView.builder(itemCount:visible.length,itemBuilder:(ctx,i)=>ListTile(
        leading:const Icon(Icons.person_outline),title:Text(visible[i]['name']??''),subtitle:Text(visible[i]['phone']??''),onTap:()=>_use(visible[i]),
      ))),
    ])));
  }
}
