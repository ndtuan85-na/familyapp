import 'package:flutter/material.dart';
import 'customer_search.dart';
import 'field_caption.dart';

typedef QuickSupplierSave = Future<Map<String,String>> Function(
    String name, String phone, String address);

/// Add a shared supplier without losing the current purchase draft.
Future<Map<String,String>?> showQuickSupplier(BuildContext context, {
  String query = '', required QuickSupplierSave save,
}) => showDialog<Map<String,String>>(
  context:context,barrierDismissible:false,
  builder:(_)=>QuickSupplierDialog(query:query,save:save),
);

class QuickSupplierDialog extends StatefulWidget {
  const QuickSupplierDialog({super.key,required this.query,required this.save});
  final String query;
  final QuickSupplierSave save;
  @override State<QuickSupplierDialog> createState()=>_QuickSupplierDialogState();
}

class _QuickSupplierDialogState extends State<QuickSupplierDialog>{
  late final name=TextEditingController(text:CustomerSearch.isPhoneQuery(widget.query)?'':widget.query.trim());
  late final phone=TextEditingController(text:CustomerSearch.isPhoneQuery(widget.query)?widget.query.trim():'');
  final address=TextEditingController();
  bool busy=false;
  String? error;
  @override void dispose(){name.dispose();phone.dispose();address.dispose();super.dispose();}

  Future<void> _save()async{
    if(busy)return;
    final n=name.text.trim(),p=phone.text.trim(),a=address.text.trim();
    if(n.isEmpty||n.length>120||p.length>240||a.length>300){
      setState(()=>error='Nhập tên nhà cung cấp và kiểm tra độ dài thông tin.');
      return;
    }
    setState((){busy=true;error=null;});
    FocusScope.of(context).unfocus();
    try{
      final result=await widget.save(n,p,a);
      if(mounted)Navigator.pop(context,result);
    }catch(e){
      if(mounted)setState((){
        busy=false;
        error=e is StateError ? '${e.message}' : 'Chưa lưu được nhà cung cấp. Kiểm tra kết nối và thử lại; phiếu nhập vẫn được giữ.';
      });
    }
  }

  @override Widget build(BuildContext context)=>PopScope(canPop:!busy,child:AlertDialog(
    title:const Text('Thêm nhà cung cấp'),
    content:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,crossAxisAlignment:CrossAxisAlignment.stretch,children:[
      FieldCaption(label:'Tên nhà cung cấp *',child:TextField(controller:name,enabled:!busy,maxLength:120,
        textCapitalization:TextCapitalization.words,decoration:const InputDecoration())),
      FieldCaption(label:'Số điện thoại (không bắt buộc)',child:TextField(controller:phone,enabled:!busy,maxLength:240,
        keyboardType:TextInputType.phone,decoration:const InputDecoration(helperText:'Nhiều số: ngăn cách bằng dấu /'))),
      FieldCaption(label:'Địa chỉ (không bắt buộc)',child:TextField(controller:address,enabled:!busy,maxLength:300,
        textCapitalization:TextCapitalization.sentences,decoration:const InputDecoration())),
      const Text('Lưu vào danh mục chung và chọn vào phiếu đang lập. Cần kết nối mạng.',style:TextStyle(fontSize:12)),
      if(error!=null)Padding(padding:const EdgeInsets.only(top:8),child:Text(error!,style:TextStyle(color:Theme.of(context).colorScheme.error))),
    ])),
    actions:[
      TextButton(onPressed:busy?null:()=>Navigator.pop(context),child:const Text('Hủy')),
      FilledButton(onPressed:busy?null:_save,child:Text(busy?'Đang lưu…':'Lưu và chọn')),
    ],
  ));
}
