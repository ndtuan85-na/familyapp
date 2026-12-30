import 'package:flutter/material.dart';
import 'customer_groups.dart';

Future<String?> pickCustomerGroup(BuildContext context,{required String current,required Iterable<String> options,required String customerName,bool updatesCustomer=true}) async {
  final custom=TextEditingController();
  String chosen=current;
  bool creating=false;
  try {
    return await showDialog<String>(context:context,builder:(ctx)=>StatefulBuilder(builder:(ctx,refresh){
      final groups={...options,current}.toList()..sort(compareCustomerGroups);
      return AlertDialog(title:Text('Nhóm của $customerName'),content:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,crossAxisAlignment:CrossAxisAlignment.stretch,children:[
        if(updatesCustomer)const Text('Nhóm được lưu vào danh mục khách; các đơn chưa giao tự cập nhật theo nhóm mới.'),
        const SizedBox(height:12),
        Wrap(spacing:6,runSpacing:4,children:[for(final g in groups)ChoiceChip(label:Text(g),selected:!creating&&chosen==g,onSelected:(_)=>refresh((){chosen=g;creating=false;}))]),
        TextButton.icon(onPressed:()=>refresh(()=>creating=true),icon:const Icon(Icons.add),label:const Text('Nhóm mới')),
        if(creating)TextField(controller:custom,maxLength:60,autofocus:true,decoration:const InputDecoration(labelText:'Tên nhóm mới'),onChanged:(_)=>refresh((){})),
      ])),actions:[TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('Hủy')),FilledButton(onPressed:creating&&custom.text.trim().isEmpty?null:()=>Navigator.pop(ctx,creating?normalizeCustomerGroup(custom.text):chosen),child:const Text('Lưu nhóm'))]);
    }));
  }finally{custom.dispose();}
}
