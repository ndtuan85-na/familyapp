import 'dart:convert';
import 'dart:js_interop';
@JS('familyappContactsAvailable')
external JSBoolean _available();
@JS('familyappPickContacts')
external JSPromise<JSString> _pick();
bool phonePickerAvailable(){try{return _available().toDart;}catch(_){return false;}}
Future<List<Map<String,String>>> pickPhoneContacts() async {
  final rows=jsonDecode((await _pick().toDart).toDart) as List;
  return rows.map((r)=>Map<String,String>.from(r as Map)).toList();
}
