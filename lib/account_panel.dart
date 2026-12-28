import 'field_caption.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'cloud_sync.dart';
import 'store.dart';

Future<void> showFamilyAccount(BuildContext context) async {
  final prefs = SharedPreferencesAsync();
  String remembered = '';
  try {
    remembered = await prefs.getString('familyapp.saved_email') ?? '';
    await prefs.remove('familyapp.saved_password');
  } catch (_) {}
  if (!context.mounted) return;
  await showDialog<void>(
    context: context, barrierDismissible: false,
    builder: (_) => _FamilyAccountDialog(prefs: prefs, remembered: remembered),
  );
}

class _FamilyAccountDialog extends StatefulWidget {
  const _FamilyAccountDialog({required this.prefs, required this.remembered});
  final SharedPreferencesAsync prefs;
  final String remembered;
  @override
  State<_FamilyAccountDialog> createState() => _FamilyAccountDialogState();
}

class _FamilyAccountDialogState extends State<_FamilyAccountDialog> {
  late final email = TextEditingController(text: widget.remembered);
  final password = TextEditingController();
  late bool remember = widget.remembered.isNotEmpty;
  bool busy = false, obscure = true;
  String? error;
  @override
  void dispose() { email.dispose(); password.dispose(); super.dispose(); }

  Future<void> login() async {
    if (busy || email.text.trim().isEmpty || password.text.isEmpty) {
      setState(() => error = 'Nhập email và mật khẩu.'); return;
    }
    setState(() { busy = true; error = null; });
    try {
      await CloudSync.instance.login(email.text.trim(), password.text);
      try {
        if (remember) {
          await widget.prefs.setString('familyapp.saved_email', email.text.trim());
        } else {
          await widget.prefs.remove('familyapp.saved_email');
        }
        await widget.prefs.remove('familyapp.saved_password');
      } catch (_) {}
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) setState(() => error = '$e');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> logout() async {
    setState(() { busy = true; error = null; });
    try {
      final sync = CloudSync.instance;
      final user = sync.currentUser;
      final hid = sync.householdId;
      if (user != null && hid != null) {
        await sync.sync();
        final pending = await Store.instance.pendingOperations(uid: user.uid, householdId: hid);
        final legacy = await Store.instance.pending();
        if (pending.isNotEmpty || legacy.isNotEmpty) {
          throw StateError('Còn giao dịch chờ đồng bộ. Hãy kết nối mạng và đồng bộ hết trước khi đăng xuất.');
        }
      }
      await sync.logout();
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) setState(() => error = '$e');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final sync = CloudSync.instance;
    final user = sync.currentUser;
    final signedIn = user != null && sync.householdId != null;
    return PopScope(
      canPop: !busy,
      child: AlertDialog(
        title: Text(signedIn ? 'Tài khoản gia đình' : 'Đăng nhập Tâm An'),
        content: SingleChildScrollView(child: Column(
          mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (signedIn) ...[
              const Icon(Icons.account_circle_outlined, size: 46, color: Color(0xff076f62)),
              const SizedBox(height: 12),
              Text(sync.personName(user!.uid), textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 8),
              if(user.email!=null)Text(user.email!,textAlign:TextAlign.center,style:const TextStyle(fontSize:12)),
              Text('Hộ gia đình: ${sync.householdId}', textAlign: TextAlign.center),
              const SizedBox(height: 10),
              const Text('Hai thành viên dùng tài khoản riêng nhưng cùng mã hộ gia đình. Dữ liệu được đồng bộ khi có mạng.'),
            ] else ...[
              const Text('Dùng tài khoản đã được cấp quyền vào hộ gia đình.'),
              const SizedBox(height: 14),
              FieldCaption(label: 'Email', child: TextField(controller: email, enabled: !busy, keyboardType: TextInputType.emailAddress,
                autofillHints: const [AutofillHints.username], decoration: const InputDecoration())),
              const SizedBox(height: 12),
              FieldCaption(label: 'Mật khẩu', child: TextField(controller: password, enabled: !busy, obscureText: obscure,
                autofillHints: const [AutofillHints.password],
                decoration: InputDecoration( suffixIcon: IconButton(
                  icon: Icon(obscure ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                  onPressed: () => setState(() => obscure = !obscure))))),
              CheckboxListTile(value: remember, contentPadding: EdgeInsets.zero,
                title: const Text('Ghi nhớ email'), subtitle: const Text('Không lưu mật khẩu trên thiết bị.'),
                onChanged: busy ? null : (v) => setState(() => remember = v ?? false)),
              if (!sync.ready) Text(sync.initializationError ?? 'Đang khởi tạo Firebase.', style: const TextStyle(fontSize: 12)),
            ],
            if (error != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(error!, style: TextStyle(color: Theme.of(context).colorScheme.error))),
            if (busy) const LinearProgressIndicator(),
          ],
        )),
        actions: [
          TextButton(onPressed: busy ? null : () => Navigator.pop(context), child: const Text('Đóng')),
          FilledButton(onPressed: busy ? null : (signedIn ? logout : login), child: Text(signedIn ? 'Đăng xuất' : 'Đăng nhập')),
        ],
      ),
    );
  }
}
