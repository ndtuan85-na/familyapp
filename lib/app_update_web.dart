import 'dart:js_interop';

@JS('familyappAvailableVersion')
external JSPromise<JSString> _availableVersion();
@JS('familyappReload')
external void _reload();

Future<String?> availableAppVersion() async {
  try {
    final value = (await _availableVersion().toDart).toDart;
    return value.isEmpty || value == '9.9.9+20261230-spark-preorder-search' ? null : value;
  } catch (_) { return null; }
}
void reloadApp() => _reload();
