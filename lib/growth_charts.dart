import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

const revenueColor=Color(0xFF087F83);
const profitColor=Color(0xFF238249);
const costColor=Color(0xFFC17A13);
const expenseColor=Color(0xFFD65338);
const orderColor=Color(0xFF6154B5);
const cashInColor=Color(0xFF16855D);
const cashOutColor=Color(0xFFD65338);
const ink=Color(0xFF193C3E);

String fullMoney(int n)=>'${NumberFormat.decimalPattern('vi_VN').format(n)} đ';
String compactMoney(num n){
  final abs=n.abs();
  String short(num value)=>NumberFormat('0.#','vi_VN').format(value);
  if(abs>=1000000000)return '${short(n/1000000000)} tỷ';
  if(abs>=1000000)return '${short(n/1000000)} tr';
  if(abs>=1000)return '${short(n/1000)} k';
  return short(n);
}
String shortMonth(String key)=>'${key.substring(5)}/${key.substring(2,4)}';

class ChartSeries {
  const ChartSeries(this.label,this.color,this.values);
  final String label;
  final Color color;
  final List<int> values;
}

class ChartScale {
  ChartScale(Iterable<int> values,{bool money=true}){
    var lo=0,hi=0;
    for(final v in values){lo=math.min(lo,v);hi=math.max(hi,v);}
    hasValues=lo!=0||hi!=0;
    if(!hasValues){min=0;max=money?1000:1;step=max;return;}
    final range=(hi-lo).toDouble();
    final raw=math.max(1.0,range/4);
    final factor=math.pow(10,(math.log(raw)/math.ln10).floor()).toDouble();
    final norm=raw/factor;
    step=(norm<=1?1:norm<=2?2:norm<=5?5:10)*factor;
    min=(lo/step).floor()*step;max=(hi/step).ceil()*step;
    if(max==min)max=min+step;
  }
  late final bool hasValues;
  late final double min,max,step;
  double fraction(num n)=>((max-n)/(max-min)).clamp(0.0,1.0).toDouble();
  List<double> get ticks=>[for(var t=max;t>=min-step/1000;t-=step)t];
}

/// Responsive grouped bar chart. Shared y-axis for money series, zero baseline
/// for negative refunds/negative profit, and exact values via month selection.
class MonthlyBarChart extends StatefulWidget {
  const MonthlyBarChart({super.key,required this.months,required this.series,this.money=true,this.rawLabels=false,this.detailPrefix='Tháng'});
  final List<String> months;
  final List<ChartSeries> series;
  final bool money;
  final bool rawLabels;
  final String detailPrefix;
  @override State<MonthlyBarChart> createState()=>_MonthlyBarChartState();
}
class _MonthlyBarChartState extends State<MonthlyBarChart>{
  int? selected;
  String label(String key)=>widget.rawLabels?key:shortMonth(key);
  final scroll=ScrollController();
  @override void initState(){
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_){
      if(mounted&&scroll.hasClients)scroll.jumpTo(scroll.position.maxScrollExtent);
    });
  }
  @override void dispose(){scroll.dispose();super.dispose();}
  @override Widget build(BuildContext context){
    if(widget.months.isEmpty||widget.series.isEmpty)return const SizedBox.shrink();
    final scale=ChartScale(widget.series.expand((s)=>s.values),money:widget.money);
    final current=(selected??widget.months.length-1).clamp(0,widget.months.length-1).toInt();
    final axisStyle=TextStyle(fontSize:11,color:Colors.blueGrey.shade700,fontWeight:FontWeight.w500);
    const plotHeight=174.0;
    return Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
      Wrap(spacing:14,runSpacing:8,children:[for(final s in widget.series)Row(mainAxisSize:MainAxisSize.min,children:[
        Container(width:10,height:10,decoration:BoxDecoration(color:s.color,borderRadius:BorderRadius.circular(3))),
        const SizedBox(width:6),Text(s.label,style:const TextStyle(fontSize:12,fontWeight:FontWeight.w600))
      ])]),
      const SizedBox(height:13),
      if(!scale.hasValues)const Padding(padding:EdgeInsets.only(bottom:8),child:Text('Chưa có phát sinh trong kỳ',style:TextStyle(color:Colors.blueGrey,fontSize:12))),
      LayoutBuilder(builder:(context,box){
        final available=math.max(40.0,box.maxWidth-50);
        final groupWidth=math.max(48.0,available/widget.months.length);
        final plotWidth=groupWidth*widget.months.length;
        final zero=plotHeight*scale.fraction(0);
        return Row(crossAxisAlignment:CrossAxisAlignment.start,children:[
          SizedBox(width:48,height:plotHeight+12,child:Stack(clipBehavior:Clip.none,children:[
            for(final tick in scale.ticks)Positioned(top:plotHeight*scale.fraction(tick)-8,left:0,right:5,child:Text(widget.money?compactMoney(tick):tick.round().toString(),style:axisStyle,textAlign:TextAlign.right))
          ])),
          Expanded(child:Scrollbar(controller:scroll,thumbVisibility:plotWidth>available,child:SingleChildScrollView(controller:scroll,scrollDirection:Axis.horizontal,child:SizedBox(width:plotWidth,height:plotHeight+37,child:Stack(clipBehavior:Clip.none,children:[
            for(final tick in scale.ticks)Positioned(top:plotHeight*scale.fraction(tick),left:0,right:0,child:Container(height:tick.abs()<0.00001?1.5:1,color:tick.abs()<0.00001?const Color(0xFF819D9E):const Color(0xFFE3ECEC))),
            for(var i=0;i<widget.months.length;i++)Positioned(left:i*groupWidth,top:0,width:groupWidth,bottom:0,child:Semantics(button:true,selected:i==current,label:'${widget.detailPrefix} ${label(widget.months[i])}, ${widget.series.map((s)=>'${s.label} ${widget.money?fullMoney(s.values[i]):s.values[i]}').join(', ')}',child:GestureDetector(behavior:HitTestBehavior.opaque,onTap:()=>setState(()=>selected=i),child:Stack(children:[
              if(i==current)Positioned(top:0,bottom:24,left:2,right:2,child:Container(decoration:BoxDecoration(color:const Color(0xFF087F83).withValues(alpha:.065),borderRadius:BorderRadius.circular(9)))),
              for(var j=0;j<widget.series.length;j++)Builder(builder:(context){
                final s=widget.series[j],v=s.values[i],y=plotHeight*scale.fraction(v);
                final barWidth=math.min(15.0,(groupWidth-12)/widget.series.length-2);
                final totalWidth=(barWidth+2)*widget.series.length-2;
                return Positioned(left:(groupWidth-totalWidth)/2+j*(barWidth+2),top:math.min(y,zero),width:barWidth,height:(zero-y).abs(),child:DecoratedBox(decoration:BoxDecoration(color:s.color,borderRadius:BorderRadius.circular(3))));
              }),
              Positioned(top:plotHeight+9,left:0,right:0,child:Text(label(widget.months[i]),textAlign:TextAlign.center,style:axisStyle.copyWith(fontWeight:i==current?FontWeight.w800:FontWeight.w500,color:i==current?revenueColor:axisStyle.color)))
            ]))))
          ])))))
        ]);
      }),
      Container(padding:const EdgeInsets.all(12),decoration:BoxDecoration(color:const Color(0xFFF0F6F5),borderRadius:BorderRadius.circular(13)),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        Text('${widget.detailPrefix} ${label(widget.months[current])}',style:const TextStyle(fontWeight:FontWeight.w800,color:ink)),
        const SizedBox(height:5),
        for(final s in widget.series)Padding(padding:const EdgeInsets.symmetric(vertical:3),child:Row(children:[
          Container(width:8,height:8,decoration:BoxDecoration(shape:BoxShape.circle,color:s.color)),const SizedBox(width:8),
          Expanded(child:Text(s.label,style:const TextStyle(fontSize:13))),
          Text(widget.money?fullMoney(s.values[current]):'${s.values[current]} đơn',style:TextStyle(fontWeight:FontWeight.w700,color:s.values[current]<0?expenseColor:ink))
        ]))
      ]))
    ]);
  }
}

/// Line chart gives trend and exact values for each selected period. Reuses
/// the bar chart's signed scale so losses and refunds remain below zero.
class TrendLineChart extends StatefulWidget{
  const TrendLineChart({super.key,required this.labels,required this.series});
  final List<String> labels;
  final List<ChartSeries> series;
  @override State<TrendLineChart> createState()=>_TrendLineChartState();
}
class _TrendLineChartState extends State<TrendLineChart>{
  int? selected;
  final scroll=ScrollController();
  @override void initState(){super.initState();WidgetsBinding.instance.addPostFrameCallback((_){if(mounted&&scroll.hasClients)scroll.jumpTo(scroll.position.maxScrollExtent);});}
  @override void dispose(){scroll.dispose();super.dispose();}
  @override Widget build(BuildContext context){
    if(widget.labels.isEmpty)return const SizedBox.shrink();
    final i=(selected??widget.labels.length-1).clamp(0,widget.labels.length-1).toInt();
    final scale=ChartScale(widget.series.expand((s)=>s.values));
    const h=190.0;
    final axis=TextStyle(fontSize:11,color:Colors.blueGrey.shade700);
    return Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
      Wrap(spacing:12,runSpacing:6,children:[for(final s in widget.series)Row(mainAxisSize:MainAxisSize.min,children:[Container(width:12,height:4,color:s.color),const SizedBox(width:6),Text(s.label,style:const TextStyle(fontSize:12))])]),
      const SizedBox(height:14),
      LayoutBuilder(builder:(context,c){
        final available=math.max(48.0,c.maxWidth-50),w=math.max(48.0,available/widget.labels.length);
        final plot=w*widget.labels.length;
        return Row(crossAxisAlignment:CrossAxisAlignment.start,children:[
          SizedBox(width:48,height:h+10,child:Stack(clipBehavior:Clip.none,children:[for(final t in scale.ticks)Positioned(top:h*scale.fraction(t)-8,left:0,right:5,child:Text(compactMoney(t),style:axis,textAlign:TextAlign.right))])),
          Expanded(child:Scrollbar(controller:scroll,thumbVisibility:plot>available,child:SingleChildScrollView(controller:scroll,scrollDirection:Axis.horizontal,child:SizedBox(width:plot,height:h+34,child:Stack(children:[
            Positioned(top:0,left:0,right:0,height:h,child:CustomPaint(painter:_TrendPainter(scale,widget.series,w,i))),
            for(var j=0;j<widget.labels.length;j++)Positioned(top:0,bottom:0,left:w*j,width:w,child:Semantics(button:true,selected:j==i,label:'Kỳ ${widget.labels[j]}',child:GestureDetector(behavior:HitTestBehavior.opaque,onTap:()=>setState(()=>selected=j),child:Align(alignment:Alignment.bottomCenter,child:Padding(padding:const EdgeInsets.only(bottom:12),child:Text(widget.labels[j],style:axis.copyWith(fontWeight:j==i?FontWeight.bold:FontWeight.normal)))))))
          ])))))
        ]);
      }),
      Container(padding:const EdgeInsets.all(12),decoration:BoxDecoration(color:const Color(0xFFF0F6F5),borderRadius:BorderRadius.circular(12)),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        Text('Kỳ ${widget.labels[i]}',style:const TextStyle(fontWeight:FontWeight.bold,color:ink)),
        for(final s in widget.series)Padding(padding:const EdgeInsets.only(top:5),child:Row(children:[Expanded(child:Text(s.label,style:TextStyle(color:s.color))),Text(fullMoney(s.values[i]),style:const TextStyle(fontWeight:FontWeight.bold))]))
      ]))
    ]);
  }
}
class _TrendPainter extends CustomPainter{
  _TrendPainter(this.scale,this.series,this.groupWidth,this.selected);
  final ChartScale scale;final List<ChartSeries> series;final double groupWidth;final int selected;
  @override void paint(Canvas canvas,Size size){
    final line=Paint()..strokeWidth=1..color=const Color(0xFFE0E8E6);
    for(final tick in scale.ticks){final y=size.height*scale.fraction(tick);canvas.drawLine(Offset(0,y),Offset(size.width,y),line..color=tick==0?const Color(0xFF91A5A4):const Color(0xFFE0E8E6));}
    final x=(selected+.5)*groupWidth;
    canvas.drawLine(Offset(x,0),Offset(x,size.height),Paint()..color=const Color(0xFFB1CECC)..strokeWidth=1.5);
    for(final s in series){
      final path=Path();
      for(var i=0;i<s.values.length;i++){
        final p=Offset((i+.5)*groupWidth,size.height*scale.fraction(s.values[i]));
        if(i==0){path.moveTo(p.dx,p.dy);}else{path.lineTo(p.dx,p.dy);}
      }
      canvas.drawPath(path,Paint()..color=s.color..strokeWidth=2.5..style=PaintingStyle.stroke..strokeJoin=StrokeJoin.round);
      for(var i=0;i<s.values.length;i++){final p=Offset((i+.5)*groupWidth,size.height*scale.fraction(s.values[i]));canvas.drawCircle(p,i==selected?4.4:3,Paint()..color=s.color);}
    }
  }
  @override bool shouldRepaint(covariant _TrendPainter old)=>true;
}
const capitalColors=[Color(0xFF458DE1),Color(0xFF36A86B),Color(0xFFE48645)];
class CapitalDonut extends StatelessWidget{
  const CapitalDonut({super.key,required this.slices});
  final List<int> slices;
  @override Widget build(BuildContext context){
    final total=slices.fold<int>(0,(n,v)=>n+v);
    return Center(child:SizedBox(width:182,height:182,child:Stack(alignment:Alignment.center,children:[
      Positioned.fill(child:CustomPaint(painter:_DonutPainter(slices))),
      SizedBox(width:112,child:Column(mainAxisSize:MainAxisSize.min,children:[const Text('Vốn dương',style:TextStyle(fontSize:12,color:Colors.blueGrey)),Text(compactMoney(total),textAlign:TextAlign.center,style:const TextStyle(fontSize:20,fontWeight:FontWeight.w800,color:ink)),const Text('đồng',style:TextStyle(fontSize:11))]))
    ])));
  }
}
class _DonutPainter extends CustomPainter{
  _DonutPainter(this.slices);final List<int> slices;
  @override void paint(Canvas canvas,Size size){
    final total=slices.fold<int>(0,(n,v)=>n+v),rect=Rect.fromCircle(center:size.center(Offset.zero),radius:size.shortestSide/2-20);
    final p=Paint()..style=PaintingStyle.stroke..strokeWidth=35;
    if(total<=0){canvas.drawArc(rect,0,math.pi*2,false,p..color=const Color(0xFFE1E8E5));return;}
    var angle=-math.pi/2;
    for(var i=0;i<slices.length;i++){if(slices[i]<=0)continue;final sweep=math.pi*2*slices[i]/total;canvas.drawArc(rect,angle,sweep,false,p..color=capitalColors[i]);angle+=sweep;}
  }
  @override bool shouldRepaint(covariant _DonutPainter old)=>true;
}
