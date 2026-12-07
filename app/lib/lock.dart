import 'package:flutter/material.dart';
import 'main.dart';
import 'notify.dart';

/// True right after a fresh parent sign-in: the app asks "Parent or Child?".
final chooserPending = ValueNotifier<bool>(false);

class ModeChooser extends StatelessWidget {
  const ModeChooser({super.key});

  Future<void> _parent(BuildContext c) async {
    final p = TextEditingController();
    final ok = await showDialog<bool>(context: c, builder: (d) => AlertDialog(title: const Text('اكتب كلمة سر الحساب'), content: TextField(controller: p, obscureText: true, autofocus: true), actions: [TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('إلغاء')), FilledButton(onPressed: () => Navigator.pop(d, true), child: const Text('دخول'))]));
    if (ok != true) return;
    try {
      await sb().auth.signInWithPassword(email: sb().auth.currentUser!.email!, password: p.text);
      chooserPending.value = false;
    } catch (_) {
      if (c.mounted) toast(c, 'كلمة السر غلط');
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('إدارة الأولاد')),
        body: Center(
            child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  const Text('الموبايل ده لمين؟', style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 20),
                  SizedBox(width: double.infinity, height: 64, child: FilledButton.icon(icon: const Icon(Icons.family_restroom), label: const Text('ولي أمر', style: TextStyle(fontSize: 20)), onPressed: () => _parent(context))),
                  const SizedBox(height: 14),
                  SizedBox(width: double.infinity, height: 64, child: FilledButton.tonalIcon(icon: const Icon(Icons.child_care), label: const Text('طفل', style: TextStyle(fontSize: 20)), onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const PairChild())))),
                ]))),
      );
}

class PairChild extends StatefulWidget {
  const PairChild({super.key});
  @override
  State<PairChild> createState() => _PairChildState();
}

class _PairChildState extends State<PairChild> {
  final code = TextEditingController();
  String? cid;
  List kids = [];
  bool busy = false;

  @override
  void initState() {
    super.initState();
    () async {
      try {
        await sb().rpc('start_pairing');
        final k = await sb().from('children').select('id,name').order('name');
        if (mounted) setState(() => kids = k as List);
      } catch (e) {
        if (mounted) toast(context, '$e');
      }
    }();
  }

  Future<void> _go() async {
    if (cid == null || code.text.trim().length != 6) { toast(context, 'اختار الطفل واكتب الكود'); return; }
    setState(() => busy = true);
    try {
      final invite = (await sb().rpc('confirm_pairing', params: {'c': code.text.trim(), 'cid': cid})) as String;
      await sb().auth.signOut();
      await sb().auth.signInAnonymously();
      await sb().rpc('redeem_child_code', params: {'c': invite});
      chooserPending.value = false;
      refreshGate.value++;
      if (mounted) Navigator.of(context).popUntil((r) => r.isFirst);
    } catch (e) {
      if (mounted) toast(context, 'حصل خطأ: $e');
    }
    if (mounted) setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('تحويل الموبايل لطفل')),
        body: ListView(padding: const EdgeInsets.all(20), children: [
          const Text('اتبعت كود من ٦ أرقام لموبايل ولي الأمر (يظهر كإشعار وفي أول شاشة أولادي). اكتبه هنا.'),
          const SizedBox(height: 12),
          DropdownButton<String>(isExpanded: true, hint: const Text('مين الطفل؟'), value: cid, items: [for (final k in kids) DropdownMenuItem(value: k['id'] as String, child: Text(k['name']))], onChanged: (v) => setState(() => cid = v)),
          TextField(controller: code, keyboardType: TextInputType.number, maxLength: 6, decoration: const InputDecoration(labelText: 'الكود')),
          const SizedBox(height: 8),
          FilledButton(onPressed: busy ? null : _go, child: const Text('تحويل لموبايل طفل (هيتقفل)')),
          const SizedBox(height: 8),
          const Text('بعد التحويل مفيش خروج أو تبديل حساب من غير الرقم السري أو كود موافقة من موبايلك.', style: TextStyle(fontSize: 12)),
        ]),
      );
}

/// Banner on the parent home: pending pairing / exit codes. Also fires a local notification once per new request.
class PendingRequests extends StatefulWidget {
  const PendingRequests({super.key});
  @override
  State<PendingRequests> createState() => _PendingRequestsState();
}

final _seen = <String>{};

class _PendingRequestsState extends State<PendingRequests> with WidgetsBindingObserver, AutoRefresh {
  @override
  void refreshNow() => setState(() {});

  @override
  Widget build(BuildContext context) => FutureBuilder<List<dynamic>>(
      future: () async {
        final since = DateTime.now().subtract(const Duration(minutes: 10)).toUtc().toIso8601String();
        final r = (await sb().from('pairing_requests').select('id,kind,code,child_id,children(name)').eq('used', false).gte('created_at', since)) as List;
        for (final x in r) {
          if (_seen.add(x['id'])) {
            notifyNow(x['kind'] == 'pair' ? 'طلب ربط موبايل طفل' : 'طفل يطلب الخروج', 'الكود: ${x['code']}');
          }
        }
        return r;
      }(),
      builder: (c, s) {
        final r = s.data ?? [];
        if (r.isEmpty) return const SizedBox.shrink();
        return Column(children: [
          for (final x in r)
            Card(
                color: Colors.amber.shade200,
                child: ListTile(
                    leading: const Icon(Icons.vpn_key),
                    title: Text('${x['code']}', style: const TextStyle(fontSize: 30, fontWeight: FontWeight.bold, letterSpacing: 4)),
                    subtitle: Text(x['kind'] == 'pair' ? 'كود ربط موبايل طفل. اكتبه على الموبايل اللي هتحوله.' : '${x['children']?['name'] ?? 'الطفل'} طلب الخروج من الحساب. اكتب الكود على موبايله لو موافق.'))),
        ]);
      });
}

Future<void> setParentPin(BuildContext context) async {
  final p = TextEditingController();
  final ok = await showDialog<bool>(context: context, builder: (d) => AlertDialog(title: const Text('رقم سري للخروج من وضع الطفل'), content: TextField(controller: p, keyboardType: TextInputType.number, obscureText: true, maxLength: 8, decoration: const InputDecoration(labelText: '٤ إلى ٨ أرقام')), actions: [TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('إلغاء')), FilledButton(onPressed: () => Navigator.pop(d, true), child: const Text('حفظ'))]));
  if (ok != true) return;
  try {
    await sb().rpc('set_parent_pin', params: {'p': p.text.trim()});
    if (context.mounted) toast(context, 'اتحفظ الرقم السري');
  } catch (e) {
    if (context.mounted) toast(context, '$e');
  }
}

/// Child phone: leaving needs the parent PIN or an approval code from the parent's phone.
Future<void> childExit(BuildContext context) async {
  final p = TextEditingController();
  var asked = false;
  await showDialog(
      context: context,
      builder: (d) => StatefulBuilder(builder: (d, set) => AlertDialog(
            title: const Text('الخروج من حساب الطفل'),
            content: Column(mainAxisSize: MainAxisSize.min, children: [
              const Text('اكتب الرقم السري بتاع ولي الأمر، أو اطلب كود موافقة يوصل لموبايله.'),
              TextField(controller: p, keyboardType: TextInputType.number, obscureText: !asked, decoration: InputDecoration(labelText: asked ? 'كود الموافقة (٦ أرقام)' : 'الرقم السري')),
            ]),
            actions: [
              TextButton(
                  onPressed: () async {
                    try {
                      await sb().rpc('child_request_exit');
                      set(() { asked = true; p.clear(); });
                    } catch (e) {
                      if (context.mounted) toast(context, '$e');
                    }
                  },
                  child: const Text('اطلب موافقة من ولي الأمر')),
              TextButton(onPressed: () => Navigator.pop(d), child: const Text('إلغاء')),
              FilledButton(
                  onPressed: () async {
                    try {
                      bool ok;
                      if (asked) {
                        ok = (await sb().rpc('child_confirm_exit', params: {'c': p.text.trim()})) == true;
                      } else {
                        final r = await sb().rpc('child_exit_with_pin', params: {'p': p.text.trim()});
                        if (r == 'nopin') { toast(context, 'ولي الأمر لسه ما حطش رقم سري. اطلب منه موافقة بالكود.'); return; }
                        if (r == 'locked') { toast(context, 'محاولات كتير غلط. استنى ١٠ دقايق.'); return; }
                        ok = r == 'ok';
                      }
                      if (!ok) { if (context.mounted) toast(context, 'غلط'); return; }
                      if (d.mounted) Navigator.pop(d);
                      await sb().auth.signOut();
                    } catch (e) {
                      if (context.mounted) toast(context, '$e');
                    }
                  },
                  child: const Text('خروج')),
            ],
          )));
}
