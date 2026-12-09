import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'config.dart';
import 'parent.dart';
import 'child.dart';
import 'share.dart';
import 'notify.dart';
import 'lock.dart';
import 'theme.dart';

/// Re-runs [refreshNow] every 20 seconds and whenever the app comes back to the foreground, so screens show changes made elsewhere.
mixin AutoRefresh<T extends StatefulWidget> on State<T>, WidgetsBindingObserver {
  Timer? _ar;
  void refreshNow();
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _ar = Timer.periodic(const Duration(seconds: 20), (_) { if (mounted) refreshNow(); });
  }
  @override
  void didChangeAppLifecycleState(AppLifecycleState s) { if (s == AppLifecycleState.resumed && mounted) refreshNow(); }
  @override
  void dispose() {
    _ar?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }
}

final sb = () => Supabase.instance.client;
/// Bump to make the Gate re-check the user's role (after creating a family or redeeming a code).
final refreshGate = ValueNotifier<int>(0);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Supabase.initialize(url: supabaseUrl, anonKey: supabaseKey);
  runApp(const KidsMissionApp());
  initShare();
  initNotifications();
}

class KidsMissionApp extends StatelessWidget {
  const KidsMissionApp({super.key});
  @override
  Widget build(BuildContext context) => ValueListenableBuilder<String>(valueListenable: themeId, builder: (c, tid, _) => MaterialApp(
        navigatorKey: navKey,
        title: 'إدارة الأولاد',
        debugShowCheckedModeBanner: false,
        locale: const Locale('ar'),
        supportedLocales: const [Locale('ar'), Locale('en')],
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        theme: themeFor(tid),
        home: const Gate(),
      ));
}

/// Decides which screen to show: welcome, parent home, or child home.
class Gate extends StatefulWidget {
  const Gate({super.key});
  @override
  State<Gate> createState() => _GateState();
}

class _GateState extends State<Gate> {
  @override
  Widget build(BuildContext context) => ValueListenableBuilder<int>(
      valueListenable: refreshGate,
      builder: (c, _, __) => StreamBuilder<AuthState>(
        stream: sb().auth.onAuthStateChange,
        builder: (c, _) {
          final user = sb().auth.currentUser;
          if (user == null) return const Welcome();
          return FutureBuilder<String>(
            future: _role(),
            builder: (c, s) {
              if (!s.hasData) return const Scaffold(body: Center(child: CircularProgressIndicator()));
              if (s.data == 'child') return const ChildHome();
              if (s.data == 'parent') return ValueListenableBuilder<bool>(valueListenable: chooserPending, builder: (c, p, _) => p ? const ModeChooser() : const ParentHome());
              return const Welcome(needsSetup: true);
            },
          );
        },
      ));

  Future<String> _role() async {
    final m = await sb().from('family_members').select('id').limit(1);
    if ((m as List).isNotEmpty) return 'parent';
    final l = await sb().from('child_links').select('child_id').limit(1);
    if ((l as List).isNotEmpty) return 'child';
    return 'none';
  }
}

void toast(BuildContext c, String m) =>
    ScaffoldMessenger.of(c).showSnackBar(SnackBar(content: Text(m)));

class Welcome extends StatefulWidget {
  final bool needsSetup;
  const Welcome({super.key, this.needsSetup = false});
  @override
  State<Welcome> createState() => _WelcomeState();
}

class _WelcomeState extends State<Welcome> {
  final email = TextEditingController(), pass = TextEditingController(), code = TextEditingController();
  bool busy = false;

  Future<void> _run(Future<void> Function() f) async {
    setState(() => busy = true);
    try {
      await f();
    } on AuthException catch (e) {
      if (mounted) toast(context, e.message);
    } on PostgrestException catch (e) {
      if (mounted) toast(context, e.message);
    } catch (e) {
      if (mounted) toast(context, 'حصل خطأ: $e');
    }
    if (mounted) setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final signed = sb().auth.currentUser != null;
    return Scaffold(
      appBar: AppBar(title: const Text('إدارة الأولاد')),
      body: ListView(padding: const EdgeInsets.all(20), children: [
        if (!signed || widget.needsSetup) ...[
          const Text('أنا ولي أمر', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          if (!signed) ...[
            TextField(controller: email, keyboardType: TextInputType.emailAddress, decoration: const InputDecoration(labelText: 'الإيميل')),
            TextField(controller: pass, obscureText: true, decoration: const InputDecoration(labelText: 'كلمة السر (٦ حروف على الأقل)')),
            const SizedBox(height: 8),
            Row(children: [
              Expanded(child: FilledButton(onPressed: busy ? null : () => _run(() async { await sb().auth.signInWithPassword(email: email.text.trim(), password: pass.text); chooserPending.value = true; }), child: const Text('دخول'))),
              const SizedBox(width: 8),
              Expanded(child: OutlinedButton(onPressed: busy ? null : () => _run(() async {
                final r = await sb().auth.signUp(email: email.text.trim(), password: pass.text);
                if (r.session == null && mounted) toast(context, 'افتح رسالة التأكيد في الإيميل ثم سجل الدخول');
              }), child: const Text('حساب جديد'))),
            ]),
          ] else
            ...[FilledButton(onPressed: busy ? null : () => _run(() async { await sb().rpc('create_family', params: {'fname': 'عائلتي'}); refreshGate.value++; }), child: const Text('إنشاء العائلة')), const SizedBox(height: 8),
            const Text('أو عندي كود دعوة ولي أمر', style: TextStyle(fontWeight: FontWeight.bold)),
            TextField(controller: code, keyboardType: TextInputType.number, maxLength: 8, decoration: const InputDecoration(labelText: 'كود الدعوة')),
            OutlinedButton(onPressed: busy ? null : () => _run(() async { await sb().rpc('redeem_guardian_code', params: {'c': code.text.trim()}); refreshGate.value++; }), child: const Text('انضم كولي أمر')),
          ],
          const Divider(height: 40),
        ],
        if (!signed || widget.needsSetup) ...[
          const Text('أنا طفل (معايا كود من بابا)', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          TextField(controller: code, keyboardType: TextInputType.number, maxLength: 8, decoration: const InputDecoration(labelText: 'الكود (٨ أرقام)')),
          FilledButton.tonal(onPressed: busy ? null : () => _run(() async {
            if (sb().auth.currentUser == null) await sb().auth.signInAnonymously();
            await sb().rpc('redeem_child_code', params: {'c': code.text.trim()});
            refreshGate.value++;
          }), child: const Text('ادخل')),
        ],
        if (signed)
          TextButton(onPressed: () => sb().auth.signOut(), child: const Text('تسجيل خروج')),
      ]),
    );
  }
}
