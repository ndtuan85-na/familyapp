import 'dart:js_interop';
@JS('familyPushEnable') external JSPromise<JSString> _enable(JSString token);
@JS('familyPushDisable') external JSPromise<JSAny?> _disable();
@JS('familyPushBadge') external void _badge(JSNumber n);
Future<String> enableFamilyPush(String token) async => (await _enable(token.toJS).toDart).toDart;
Future<void> disableFamilyPush() async { await _disable().toDart; }
void familyPushBadge(int n) { try { _badge(n.toJS); } catch (_) {} }
