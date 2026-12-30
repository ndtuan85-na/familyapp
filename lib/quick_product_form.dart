import 'package:flutter/material.dart';
import 'field_caption.dart';

import 'product_catalog_identity.dart';

/// Shared catalog-only creation dialog for purchase and preorder.
class QuickProductDialog extends StatefulWidget {
  const QuickProductDialog({super.key,required this.initialName,required this.save,this.preorder=false});
  final String initialName;
  final bool preorder;
  final Future<QuickProductResult> Function(String name,String category,String unit) save;
  @override
  State<QuickProductDialog> createState()=>_QuickProductDialogState();
}

class _QuickProductDialogState extends State<QuickProductDialog>{
  late final name=TextEditingController(text:widget.initialName.trim());
  final category=TextEditingController(text:'Hải sản');
  final unit=TextEditingController(text:'kg');
  bool busy=false;
  String? error;
  @override
  void dispose(){name.dispose();category.dispose();unit.dispose();super.dispose();}

  Future<void> _save()async{
    if(busy)return;
    final n=name.text.trim(),c=category.text.trim(),u=unit.text.trim();
    if(n.isEmpty||n.length>120||u.isEmpty||u.length>30||c.length>120){
      setState(()=>error='Nhập tên mặt hàng và đơn vị chuẩn hợp lệ.');
      return;
    }
    setState((){busy=true;error=null;});
    try{
      final result=await widget.save(n,c.isEmpty?'Hải sản':c,u);
      if(mounted)Navigator.pop(context,result);
    }catch(e){
      if(mounted)setState((){
        busy=false;
        error=e is StateError ? '${e.message}' : 'Chưa lưu được danh mục. Kiểm tra mạng và thử lại; phiếu đang lập vẫn được giữ.';
      });
    }
  }
  @override
  Widget build(BuildContext context)=>PopScope(canPop:!busy,child:AlertDialog(
    title:const Text('Thêm hải sản'),
    content:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,crossAxisAlignment:CrossAxisAlignment.stretch,children:[
      FieldCaption(label:'Tên hải sản *',child:TextField(controller:name,enabled:!busy,maxLength:120,
        autofocus:widget.initialName.trim().isEmpty,decoration:const InputDecoration())),
      const SizedBox(height:8),
      FieldCaption(label:'Nhóm',child:TextField(controller:category,enabled:!busy,maxLength:120,decoration:const InputDecoration())),
      const SizedBox(height:8),
      FieldCaption(label:'Đơn vị chuẩn *',child:TextField(controller:unit,enabled:!busy,maxLength:30,
        decoration:const InputDecoration(helperText:'Ví dụ: kg, lít, con, hộp'))),
      Text(widget.preorder?'Chỉ tạo danh mục, chưa nhập kho hoặc ghi tiền. Giá bán lấy khi chuyển thành đơn bán. Cần có mạng để lưu.':'Giá nhập, giá bán và số lượng sẽ nhập trên phiếu. Cần có mạng để lưu danh mục.',style:const TextStyle(fontSize:12)),
      if(error!=null)Padding(padding:const EdgeInsets.only(top:8),child:Text(error!,style:TextStyle(color:Theme.of(context).colorScheme.error))),
    ])),
    actions:[
      TextButton(onPressed:busy?null:()=>Navigator.pop(context),child:const Text('Hủy')),
      FilledButton(onPressed:busy?null:_save,child:Text(busy?'Đang lưu…':'Lưu và chọn')),
    ],
  ));
}
