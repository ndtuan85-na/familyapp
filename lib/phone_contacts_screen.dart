import 'dart:convert';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'contact_picker.dart';
import 'customer_search.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'cloud_sync.dart';
import 'contact_vcard.dart';
export 'contact_vcard.dart' show contactPhoneKey, contactPhones, contactsSharePhone;

class PhoneContactsScreen extends StatefulWidget {
  const PhoneContactsScreen({super.key});
  @override
  State<PhoneContactsScreen> createState()=>_PhoneContactsState();
}
class _PhoneContactsState extends State<PhoneContactsScreen>{
  List<Map<String,String>> rows=[];
  String query='', status='';
  bool busy=false, saved=false;
  final owner=CloudSync.instance.currentUser?.uid;
  final household=CloudSync.instance.householdId;
  String get storageKey=>'familyapp.contacts.local.v1.$owner.$household';
  bool get sameSession=>owner!=null&&household!=null&&owner==CloudSync.instance.currentUser?.uid&&household==CloudSync.instance.householdId;
  @override void initState(){super.initState();_restore();}
  Future<void> _restore() async {
    if(!sameSession)return;
    try{
      final raw=await SharedPreferencesAsync().getString(storageKey);
      if(raw==null||!mounted||!sameSession||rows.isNotEmpty)return;
      final decoded=jsonDecode(raw) as List;
      setState((){rows=decoded.map((r)=>Map<String,String>.from(r as Map)).toList();saved=true;});
    }catch(_){}
  }
  Future<void> _remember() async {
    if(!sameSession||rows.isEmpty)return;
    try{await SharedPreferencesAsync().setString(storageKey,jsonEncode(rows));
      if(mounted&&sameSession)setState(()=>saved=true);
    }catch(_){if(mounted)setState(()=>status='Không lưu được danh bạ trên máy.');}
  }
  Future<void> _forget() async {
    try{await SharedPreferencesAsync().remove(storageKey);
      if(mounted)setState((){saved=false;rows=[];query='';});
    }catch(_){if(mounted)setState(()=>status='Không xóa được danh bạ trên máy.');}
  }
  Future<void> _selectNative() async {
    setState(()=>busy=true);
    try{
      // Invoke immediately from the button's user gesture.
      final selected=await pickPhoneContacts();
      if(mounted&&selected.isNotEmpty)setState((){rows=selected;query='';status='';saved=false;});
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
      if(mounted)setState((){rows=parsed;query='';saved=false;status=parsed.length>=5000?'Chỉ hiển thị tối đa 5.000 mục.':'';});
    }catch(e){if(mounted)setState(()=>status='Không đọc được tệp danh bạ: $e');}
    finally{if(mounted)setState(()=>busy=false);}
  }
  Future<void> _use(Map<String,String> row) async {
    var name=row['name']??'', phone=row['phone']??'';
    final result=await showDialog<Map<String,String>>(context:context,builder:(ctx)=>StatefulBuilder(builder:(ctx,refresh)=>AlertDialog(
      title:const Text('Thông tin khách hàng'),
      content:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,children:[
        TextFormField(initialValue:name,decoration:const InputDecoration(labelText:'Tên khách hàng'),maxLength:120,onChanged:(v)=>refresh(()=>name=v)),
        TextFormField(initialValue:phone,decoration:const InputDecoration(labelText:'Các số điện thoại',helperText:'Ngăn cách bằng dấu /'),keyboardType:TextInputType.text,maxLength:240,onChanged:(v)=>refresh(()=>phone=v)),
      ])),
      actions:[TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('Quay lại')),
        FilledButton(onPressed:name.trim().isEmpty||name.trim().length>120||phone.trim().length>240?null:()=>Navigator.pop(ctx,{'name':name.trim(),'phone':contactPhones(phone).join(' / ')}),child:const Text('Chọn khách'))],
    )));
    if(mounted&&sameSession&&result!=null)Navigator.pop(context,result);
  }
  @override
  Widget build(BuildContext context){
    final visible=rows.where((r)=>CustomerSearch.matches(r['name']??'',r['phone']??'',query)).toList()..sort((a,b)=>CustomerSearch.fold(a['name']??'').compareTo(CustomerSearch.fold(b['name']??'')));
    return Scaffold(appBar:AppBar(title:const Text('Chọn từ danh bạ')),body:SafeArea(child:ListView.builder(itemCount:visible.length+1,itemBuilder:(context,index){
      if(index>0){final row=visible[index-1];return ListTile(leading:const Icon(Icons.person_outline),title:Text(row['name']??''),subtitle:Text(row['phone']??''),onTap:()=>_use(row));}
      return 
      Padding(padding:const EdgeInsets.all(16),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
        if(phonePickerAvailable()) FilledButton.icon(onPressed:busy?null:_selectNative,icon:const Icon(Icons.contacts_outlined),label:const Text('Mở danh bạ điện thoại'))
        else if(rows.isEmpty) const Text('Safari/PWA chưa cho phép mở danh bạ trực tiếp. Trên iPhone: Danh bạ → Danh sách → giữ danh sách → Xuất → Lưu vào Tệp. Nhập tệp một lần rồi lưu trên máy.'),
        OutlinedButton.icon(onPressed:busy?null:_openFile,icon:const Icon(Icons.folder_open),label:const Text('Chọn tệp danh bạ (.vcf)')),
        TextButton.icon(onPressed:busy?null:()=>_use({}),icon:const Icon(Icons.edit_outlined),label:const Text('Nhập hoặc dán tên, số điện thoại')),
        if(rows.isNotEmpty) Wrap(spacing:8,children:[
          if(saved)const Chip(avatar:Icon(Icons.check_circle_outline),label:Text('Đã lưu trên máy')),
          if(!saved)FilledButton.tonalIcon(onPressed:busy?null:_remember,icon:const Icon(Icons.save_outlined),label:const Text('Lưu danh bạ trên máy')),
          TextButton.icon(onPressed:busy?null:_forget,icon:const Icon(Icons.delete_outline),label:const Text('Xóa danh bạ trên máy')),
        ]),
        const Text('Chỉ khách được chọn mới đồng bộ. Nếu lưu danh bạ, dữ liệu nằm trên trình duyệt này; có thể xóa bất cứ lúc nào.',style:TextStyle(fontSize:12)),
        if(busy)const LinearProgressIndicator(),
        if(status.isNotEmpty)Text(status),
        if(rows.isNotEmpty)TextField(decoration:const InputDecoration(prefixIcon:Icon(Icons.search),labelText:'Tìm tên hoặc số điện thoại'),onChanged:(v)=>setState(()=>query=v)),
      ]));
    })));
  }
}
