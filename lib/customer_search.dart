import 'package:flutter/material.dart';
import 'contact_vcard.dart';

/// Tìm theo tên (kể cả không dấu) hoặc các chữ số liên tiếp trong điện thoại.
class CustomerSearch {
  static const _groups = <String, String>{
    'a': 'àáảãạăằắẳẵặâầấẩẫậ',
    'e': 'èéẻẽẹêềếểễệ',
    'i': 'ìíỉĩị',
    'o': 'òóỏõọôồốổỗộơờớởỡợ',
    'u': 'ùúủũụưừứửữự',
    'y': 'ỳýỷỹỵ',
    'd': 'đ',
  };
  static String fold(String value) {
    final out = StringBuffer();
    for (final r in value.toLowerCase().trim().runes) {
      if (r >= 0x0300 && r <= 0x036f) continue;
      final c = String.fromCharCode(r);
      var replacement = c;
      for (final group in _groups.entries) {
        if (group.value.contains(c)) { replacement = group.key; break; }
      }
      out.write(replacement);
    }
    return out.toString().replaceAll(RegExp(r'\s+'), ' ');
  }
  static String digits(String value) => value.replaceAll(RegExp(r'[^0-9]'), '');
  static bool isPhoneQuery(String q) =>
      digits(q).length >= 3 && RegExp(r'^[+0-9\s().-]+$').hasMatch(q.trim());

  // Lower rank is more relevant. Never select or create a record automatically.
  static int? score(String name, String phone, String query, {String extra = ''}) {
    final q = fold(query), n = fold(name);
    if (q.isEmpty) return 0;
    if (n == q) return 0;
    if (isPhoneQuery(q)) {
      final number = digits(q), key = contactPhoneKey(q);
      int? best;
      for (final p in contactPhones(phone)) {
        final raw = digits(p), normalized = contactPhoneKey(p);
        final exact = raw == number || (key.isNotEmpty && key == normalized);
        final prefix = raw.startsWith(number) || normalized.startsWith(number);
        final partial = raw.contains(number) || normalized.contains(number);
        final rank = exact ? 0 : prefix ? 1 : partial ? 3 : null;
        if (rank != null && (best == null || rank < best)) best = rank;
      }
      if (best != null) return best;
    }
    if (n.startsWith(q)) return 1;
    if (n.contains(q)) return 2;
    final words = n.split(RegExp(r'[^a-z0-9]+')).where((w) => w.isNotEmpty).toList();
    final tokens = q.split(RegExp(r'[^a-z0-9]+')).where((w) => w.isNotEmpty).toList();
    if (tokens.isEmpty) return null;
    if (tokens.every((t) => words.any((w) => w.startsWith(t)))) return 3;
    if (tokens.every((t) => words.any((w) => w.contains(t)))) return 4;
    final initials = words.map((w) => w[0]).join();
    if (q.length >= 2 && initials.startsWith(q)) return 5;
    final all = fold('$name $extra');
    if (extra.isNotEmpty && tokens.every(all.contains)) return 6;
    return null;
  }

  static bool matches(String name, String phone, String query, {String extra = ''}) =>
      score(name, phone, query, extra: extra) != null;

  static List<T> ordered<T>(Iterable<T> items, String query, {
    required String Function(T) name,
    String Function(T)? phone, String Function(T)? extra,
    int Function(T)? preferred, int Function(T)? count, int Function(T)? recent,
  }) {
    final ranks = <T, int>{};
    for (final item in items) {
      final rank = score(name(item), phone?.call(item) ?? '', query,
          extra: extra?.call(item) ?? '');
      if (rank != null) ranks[item] = rank;
    }
    return ranks.keys.toList()..sort((a, b) {
      var cmp = ranks[a]!.compareTo(ranks[b]!);
      if (cmp != 0) return cmp;
      cmp = (preferred?.call(b) ?? 0).compareTo(preferred?.call(a) ?? 0);
      if (cmp != 0) return cmp;
      cmp = (count?.call(b) ?? 0).compareTo(count?.call(a) ?? 0);
      if (cmp != 0) return cmp;
      cmp = (recent?.call(b) ?? 0).compareTo(recent?.call(a) ?? 0);
      return cmp != 0 ? cmp : fold(name(a)).compareTo(fold(name(b)));
    });
  }

}

/// Supplier selection returns a record, not a name, so the purchase keeps
/// the same shared document ID after adding a supplier.
Future<Map<String,String>?> chooseSupplier(BuildContext context, List<Map<String, String>> people, {
  Map<String,int> counts = const {}, Map<String,int> recent = const {},
  required Future<Map<String,String>?> Function(BuildContext context,String query) onAdd,
}) {
  return showModalBottomSheet<Map<String,String>>(
    context: context, isScrollControlled: true, showDragHandle: true,
    builder: (ctx) => Padding(
      padding: EdgeInsets.only(bottom:MediaQuery.viewInsetsOf(ctx).bottom),
      child: FractionallySizedBox(heightFactor: MediaQuery.viewInsetsOf(ctx).bottom > 0 ? .92 : .76,
        child: _SupplierPicker(people:people,counts:counts,recent:recent,onAdd:onAdd))),
  );
}

class _SupplierPicker extends StatefulWidget {
  final List<Map<String, String>> people;
  final Map<String,int> counts, recent;
  final Future<Map<String,String>?> Function(BuildContext context,String query) onAdd;
  const _SupplierPicker({required this.people,required this.counts,required this.recent,required this.onAdd});
  @override State<_SupplierPicker> createState()=>_SupplierPickerState();
}
class _SupplierPickerState extends State<_SupplierPicker> {
  String query = '';
  bool adding=false;
  final controller = TextEditingController();
  @override void dispose() { controller.dispose(); super.dispose(); }

  Future<void> _add()async{
    if(adding)return;
    FocusScope.of(context).unfocus();
    setState(()=>adding=true);
    try{
      final result=await widget.onAdd(context,query.trim());
      if(mounted&&result!=null)Navigator.pop(context,result);
    }finally{if(mounted)setState(()=>adding=false);}
  }

  @override Widget build(BuildContext context) {
    final results = CustomerSearch.ordered(widget.people, query, name:(p)=>p['name']??'', phone:(p)=>p['phone']??'', count:(p)=>widget.counts[p['id']]??0, recent:(p)=>widget.recent[p['id']]??0);
    // One scroll surface, including the header, keeps the add button reachable
    // even on small phones with the keyboard showing.
    return SafeArea(child:CustomScrollView(slivers:[
      SliverPadding(padding:const EdgeInsets.fromLTRB(16,4,16,8),sliver:SliverToBoxAdapter(child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
        Text('Chọn nhà cung cấp',style:Theme.of(context).textTheme.titleLarge,textAlign:TextAlign.center),
        const SizedBox(height:12),
        TextField(controller:controller,enabled:!adding,onChanged:(s)=>setState(()=>query=s),
          decoration:InputDecoration(prefixIcon:const Icon(Icons.search),hintText:'Tên, tên không dấu hoặc SĐT',suffixIcon:query.isEmpty?null:IconButton(tooltip:'Xóa tìm kiếm',icon:const Icon(Icons.clear),onPressed:(){controller.clear();setState(()=>query='');}))),
        const SizedBox(height:8),
        FilledButton.tonalIcon(onPressed:adding?null:_add,icon:const Icon(Icons.person_add_alt_1),label:const Text('Thêm nhà cung cấp mới')),
        const SizedBox(height:8),
        Text(query.trim().isEmpty?'Gợi ý theo giao dịch, sau đó A–Z':'Kết quả: ${results.length}',style:Theme.of(context).textTheme.bodySmall),
      ]))),
      if(results.isEmpty)const SliverToBoxAdapter(child:Padding(padding:EdgeInsets.all(24),child:Text('Không tìm thấy nhà cung cấp. Bấm Thêm nhà cung cấp mới để lưu.',textAlign:TextAlign.center))),
      SliverPadding(padding:const EdgeInsets.fromLTRB(16,0,16,16),sliver:SliverList(delegate:SliverChildBuilderDelegate((ctx,i){
        final p=results[i];
        final detail=[p['phone']??'',if((widget.counts[p['id']]??0)>0)'${widget.counts[p['id']]} giao dịch'].where((v)=>v.isNotEmpty).join(' · ');
        return ListTile(leading:const CircleAvatar(child:Icon(Icons.person_outline)),
          title:Text(p['name']??''),subtitle:detail.isEmpty?null:Text(detail),trailing:const Icon(Icons.chevron_right),
          onTap:adding?null:()=>Navigator.pop(context,p));
      },childCount:results.length))),
    ]));
  }
}
