import 'field_caption.dart';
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
      if(mounted&&sameSession&&selected.isNotEmpty)setState((){rows=selected;query='';status='';saved=false;});
    }catch(_){if(mounted)setState(()=>status='Không mở được danh bạ. Hãy chọn tệp .vcf hoặc nhập/dán thông tin.');}
    finally{if(mounted)setState(()=>busy=false);}
  }
  Future<void> _openFile() async {
    setState(()=>busy=true);
    try{
      final result=await FilePicker.platform.pickFiles(type:FileType.custom,allowedExtensions:['vcf'],withData:true,allowMultiple:false);
      if(result==null||!mounted)return;
      final file=result.files.single;
      if(!file.name.toLowerCase().endsWith('.vcf')||file.size>5*1024*1024||file.bytes==null)throw const FormatException('Chọn tệp .vcf tối đa 5 MB.');
      final parsed=parseContactVcards(utf8.decode(file.bytes!).replaceFirst('\uFEFF',''));
      if(parsed.isEmpty)throw const FormatException('Không tìm thấy liên hệ vCard UTF-8.');
      if(mounted&&sameSession)setState((){rows=parsed;query='';saved=false;status=parsed.length>=5000?'Chỉ hiển thị tối đa 5.000 mục.':'';});
    }catch(e){if(mounted)setState(()=>status='Không đọc được tệp danh bạ: $e');}
    finally{if(mounted)setState(()=>busy=false);}
  }
  Future<void> _use(Map<String,String> row) async {
    var name=row['name']??'', phone=row['phone']??'';
    final result=await showDialog<Map<String,String>>(context:context,builder:(ctx)=>StatefulBuilder(builder:(ctx,refresh)=>AlertDialog(
      title:const Text('Thông tin khách hàng'),
      content:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,children:[
        FieldCaption(label: 'Tên khách hàng', child: TextFormField(initialValue:name,decoration:const InputDecoration(),maxLength:120,onChanged:(v)=>refresh(()=>name=v))),
        FieldCaption(label: 'Các số điện thoại', child: TextFormField(initialValue:phone,decoration:const InputDecoration(helperText:'Ngăn cách bằng dấu /'),keyboardType:TextInputType.text,maxLength:240,onChanged:(v)=>refresh(()=>phone=v))),
      ])),
      actions:[TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('Quay lại')),
        FilledButton(onPressed:name.trim().isEmpty||name.trim().length>120||phone.trim().length>240?null:()=>Navigator.pop(ctx,{'name':name.trim(),'phone':contactPhones(phone).join(' / ')}),child:const Text('Chọn khách'))],
    )));
    if(mounted&&sameSession&&result!=null)Navigator.pop(context,result);
  }
  @override
  Widget build(BuildContext context){
    final visible=CustomerSearch.ordered(rows,query,name:(r)=>r['name']??'',phone:(r)=>r['phone']??'');
    return Scaffold(appBar:AppBar(title:const Text('Danh bạ khách hàng'),actions:[
      IconButton(tooltip:'Nhập hoặc cập nhật danh bạ',onPressed:busy?null:_openFile,icon:const Icon(Icons.file_upload_outlined)),
      IconButton(tooltip:'Nhập tay',onPressed:busy?null:()=>_use({}),icon:const Icon(Icons.person_add_alt_1)),
    ]),body:SafeArea(child:Column(children:[
      Padding(padding:const EdgeInsets.fromLTRB(16,12,16,8),child:TextField(
        enabled:rows.isNotEmpty,decoration:const InputDecoration(prefixIcon:Icon(Icons.search),hintText:'Tìm tên hoặc số điện thoại'),onChanged:(v)=>setState(()=>query=v))),
      if(busy)const LinearProgressIndicator(),
      if(status.isNotEmpty)Padding(padding:const EdgeInsets.all(12),child:Text(status)),
      if(rows.isEmpty)Expanded(child:SingleChildScrollView(padding:const EdgeInsets.all(16),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
        if(phonePickerAvailable()) FilledButton.icon(onPressed:busy?null:_selectNative,icon:const Icon(Icons.contacts_outlined),label:const Text('Mở danh bạ điện thoại')),
        const Text('Trên iPhone: mở Danh bạ → Danh sách → giữ danh sách → Xuất → Lưu vào Tệp. Sau đó nhập tệp .vcf tại đây.'),
        const SizedBox(height:16),
        FilledButton.icon(onPressed:busy?null:_openFile,icon:const Icon(Icons.folder_open),label:const Text('Nhập danh bạ (.vcf)')),
        TextButton.icon(onPressed:busy?null:()=>_use({}),icon:const Icon(Icons.edit_outlined),label:const Text('Nhập hoặc dán tên, số điện thoại')),
      ]))) else ...[
        Padding(padding:const EdgeInsets.symmetric(horizontal:16),child:Wrap(spacing:8,children:[
          Text('${visible.length} liên hệ'),
          if(saved)const Text('Đã lưu trên máy') else TextButton(onPressed:busy?null:_remember,child:const Text('Lưu danh bạ trên máy')),
          TextButton(onPressed:busy?null:_forget,child:const Text('Xóa bản lưu')),
          if(phonePickerAvailable())TextButton(onPressed:busy?null:_selectNative,child:const Text('Mở danh bạ điện thoại')),
        ])),
        const Divider(height:1),
        Expanded(child:visible.isEmpty?const Center(child:Text('Không tìm thấy liên hệ')):ListView.builder(itemCount:visible.length,itemBuilder:(context,index){
          final row=visible[index];final name=row['name']??'';
          final group=CustomerSearch.fold(name);final letter=group.isEmpty?'#':group.substring(0,1).toUpperCase();
          final previous=index==0?'':CustomerSearch.fold(visible[index-1]['name']??'');
          return Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
            if(query.isEmpty&&(previous.isEmpty||previous.substring(0,1).toUpperCase()!=letter))Padding(padding:const EdgeInsets.fromLTRB(16,12,16,4),child:Text(letter,style:const TextStyle(fontWeight:FontWeight.bold))),
            ListTile(leading:CircleAvatar(child:Text(letter)),title:Text(name),subtitle:Text(row['phone']??''),trailing:const Icon(Icons.chevron_right),onTap:busy?null:()=>_use(row)),
          ]);
        })),
      ],
      const Padding(padding:EdgeInsets.all(12),child:Text('Chỉ liên hệ được chọn mới đồng bộ. Bản lưu danh bạ chỉ nằm trên thiết bị.',style:TextStyle(fontSize:12))),
    ])));
  }
}
