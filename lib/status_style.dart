import 'package:flutter/material.dart';

/// Consistent accessible light colors; status is always written as text too.
enum StatusTone { success, attention, urgent, info, neutral }
class StatusPill extends StatelessWidget {
  const StatusPill(this.label,this.tone,this.icon,{super.key});
  final String label;
  final StatusTone tone;
  final IconData icon;
  static (Color,Color) colors(StatusTone tone)=>switch(tone){
    StatusTone.success=>(const Color(0xffe0f4e9),const Color(0xff126444)),
    StatusTone.attention=>(const Color(0xffffefd4),const Color(0xff8b4b00)),
    StatusTone.urgent=>(const Color(0xffffe3e3),const Color(0xffa61928)),
    StatusTone.info=>(const Color(0xffe5f0ff),const Color(0xff205b9a)),
    StatusTone.neutral=>(const Color(0xffedf0f3),const Color(0xff52606b)),
  };
  @override Widget build(BuildContext context){
    final (bg,fg)=colors(tone);
    return Container(padding:const EdgeInsets.symmetric(horizontal:9,vertical:5),
      decoration:BoxDecoration(color:bg,borderRadius:BorderRadius.circular(10)),
      child:Row(mainAxisSize:MainAxisSize.min,children:[
        Icon(icon,size:15,color:fg),const SizedBox(width:5),
        Flexible(child:Text(label,style:TextStyle(color:fg,fontWeight:FontWeight.w700,fontSize:12))),
      ]));
  }
}
