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

/// Dùng chung khi chọn khách hàng cho phiếu bán và thu tiền.
Future<String?> chooseCustomer(BuildContext context, List<Map<String, String>> people, {String title = 'Chọn khách hàng', Map<String,int> counts = const {}, Map<String,int> recent = const {}}) {
  return showModalBottomSheet<String>(
    context: context, isScrollControlled: true, showDragHandle: true,
    builder: (ctx) => Padding(padding: EdgeInsets.only(bottom:MediaQuery.viewInsetsOf(ctx).bottom),child:FractionallySizedBox(heightFactor: .76, child: _CustomerPicker(people: people,title:title,counts:counts,recent:recent))),
  );
}

class _CustomerPicker extends StatefulWidget {
  final List<Map<String, String>> people;
  final String title;
  final Map<String,int> counts, recent;
  const _CustomerPicker({required this.people,required this.title,required this.counts,required this.recent});
  @override State<_CustomerPicker> createState() => _CustomerPickerState();
}
class _CustomerPickerState extends State<_CustomerPicker> {
  String query = '';
  final controller = TextEditingController();
  @override void dispose() { controller.dispose(); super.dispose(); }
  @override Widget build(BuildContext context) {
    final results = CustomerSearch.ordered(widget.people, query, name:(p)=>p['name']??'', phone:(p)=>p['phone']??'', count:(p)=>widget.counts[p['id']]??0, recent:(p)=>widget.recent[p['id']]??0);
    return SafeArea(child: Padding(padding: const EdgeInsets.all(16), child: Column(children: [
      Text(widget.title, style: Theme.of(context).textTheme.titleLarge),
      const SizedBox(height: 12),
      TextField(controller:controller, onChanged: (s) => setState(() => query=s),
        keyboardType: TextInputType.text,
        decoration: InputDecoration(prefixIcon: const Icon(Icons.search), hintText: 'Tên, tên không dấu hoặc SĐT', suffixIcon: query.isEmpty ? null : IconButton(tooltip:'Xóa tìm kiếm', icon:const Icon(Icons.clear), onPressed:(){controller.clear();setState(()=>query='');}), border: const OutlineInputBorder())),
      const SizedBox(height: 8),
      Align(alignment:Alignment.centerLeft,child:Text(query.trim().isEmpty?'Gợi ý theo giao dịch, sau đó A–Z':'Kết quả: ${results.length}',style:Theme.of(context).textTheme.bodySmall)),
      Expanded(child: results.isEmpty
        ? const Center(child: Text('Không tìm thấy đối tác'))
        : ListView.builder(itemCount: results.length, itemBuilder: (ctx, i) {
          final p=results[i];
          return ListTile(leading: const CircleAvatar(child: Icon(Icons.person_outline)),
            title: Text(p['name'] ?? ''), subtitle: Text([p['phone']??'', if((widget.counts[p['id']]??0)>0) '${widget.counts[p['id']]} giao dịch'].where((v)=>v.isNotEmpty).join(' · ')),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.of(ctx).pop(p['id']));
        })),
    ])));
  }
}
