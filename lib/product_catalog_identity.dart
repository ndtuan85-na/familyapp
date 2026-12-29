class QuickProductResult {
  const QuickProductResult(this.id,this.data,{required this.created});
  final String id;
  final Map<String,dynamic> data;
  final bool created;
}

// Case/space insensitive, preserving Vietnamese accents so distinct seafood
// names are not silently merged.
String productNameKey(String name) =>
    name.trim().replaceAll(RegExp(r'\s+'),' ').toLowerCase();
