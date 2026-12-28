/// Display aliases only. Never use names to authorize, route or identify a payment.
const uyenUid = 'Xz8WDEnRznMrpOGWxUmj6BtrnbI3';
const tuanEmail = 'ndtuan.689@gmail.com';
const uyenEmail = 'touyen.ubna@gmail.com';

String? knownFamilyName(Iterable<dynamic> identities) {
  for (final value in identities) {
    if (value == null) continue;
    var key = value.toString().trim();
    if (key.startsWith('Quỹ ')) key = key.substring(4).trim();
    if (key.startsWith('person_')) key = key.substring(7);
    if (key == uyenUid || key.toLowerCase() == uyenEmail || key == 'Uyên') return 'Uyên';
    if (key.toLowerCase() == tuanEmail || key == 'Tuấn') return 'Tuấn';
  }
  return null;
}

/// The household was explicitly identified as these two people. Only infer
/// the partner when the authenticated member list contains the exact Uyên UID
/// and exactly two entries; never infer using a partial Firebase UID.
String? householdAlias(String uid, Iterable<String> memberIds) {
  final ids = memberIds.toSet();
  if (uid == uyenUid) return 'Uyên';
  if (ids.length == 2 && ids.contains(uyenUid) && ids.contains(uid)) return 'Tuấn';
  return null;
}

String fundName(String id, Map<String,dynamic> data, {String? email, String? alias}) {
  final saved = '${data['name']??''}'.trim();
  if (!id.startsWith('person_')) return saved.isEmpty ? 'Quỹ' : saved;
  final name = knownFamilyName([data['owner'], id, email]) ?? alias ?? knownFamilyName([saved]);
  if (name != null) return 'Quỹ $name';
  if (saved.isNotEmpty) return saved;
  return 'Quỹ ${email??data['owner']??id.substring(7)}';
}
