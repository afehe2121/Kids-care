import 'package:flutter/material.dart';
import 'main.dart';
import 'prayer.dart';
import 'library.dart';
import 'sport.dart';
import 'code_lab.dart';
import 'learn.dart';
import 'videos.dart';
import 'routines.dart';
import 'health.dart';
import 'theme.dart';
import 'notify.dart';
import 'mgmt.dart';
import 'lock.dart';
import 'rewards_admin.dart';

const kinds = {'study': 'مذاكرة', 'homework': 'واجب', 'prayer': 'صلاة', 'sport': 'رياضة', 'chore': 'مهمة بيت', 'other': 'أخرى'};
const prayers = {'fajr': 'الفجر', 'dhuhr': 'الظهر', 'asr': 'العصر', 'maghrib': 'المغرب', 'isha': 'العشاء'};

class ParentHome extends StatefulWidget {
  const ParentHome({super.key});
  @override
  State<ParentHome> createState() => _ParentHomeState();
}

class _ParentHomeState extends State<ParentHome> with WidgetsBindingObserver, AutoRefresh {
  @override
  void refreshNow() => setState(() {});
  Future<List<dynamic>> _load() => sb().from('children').select().order('name');

  Future<void> _addChild() async {
    final name = TextEditingController(), year = TextEditingController();
    String theme = 'space';
    final ok = await showDialog<bool>(
        context: context,
        builder: (c) => StatefulBuilder(
            builder: (c, set) => AlertDialog(
                  title: const Text('إضافة طفل'),
                  content: Column(mainAxisSize: MainAxisSize.min, children: [
                    TextField(controller: name, decoration: const InputDecoration(labelText: 'الاسم')),
                    TextField(controller: year, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'سنة الميلاد')),
                    DropdownButton<String>(
                        value: theme,
                        isExpanded: true,
                        items: const [
                          DropdownMenuItem(value: 'space', child: Text('فضاء')),
                          DropdownMenuItem(value: 'cars', child: Text('سيارات')),
                          DropdownMenuItem(value: 'animals', child: Text('حيوانات')),
                          DropdownMenuItem(value: 'cartoon', child: Text('كرتون')),
                        ],
                        onChanged: (v) => set(() => theme = v!)),
                  ]),
                  actions: [
                    TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('إلغاء')),
                    FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('حفظ')),
                  ],
                )));
    if (ok != true || name.text.trim().isEmpty) return;
    final fam = (await sb().from('families').select('id').limit(1)) as List;
    await sb().from('children').insert({'family_id': fam.first['id'], 'name': name.text.trim(), 'birth_year': int.tryParse(year.text), 'theme': theme});
    setState(() {});
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('أولادي'), actions: [IconButton(tooltip: 'تجربة الإشعارات', icon: const Icon(Icons.notifications_active), onPressed: () => showNotifTest(context)), IconButton(tooltip: 'الجوائز', icon: const Icon(Icons.card_giftcard), onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const RewardsAdmin()))), IconButton(tooltip: 'رقم سري للخروج من وضع الطفل', icon: const Icon(Icons.pin), onPressed: () => setParentPin(context)), IconButton(icon: const Icon(Icons.logout), onPressed: () => sb().auth.signOut())]),
        floatingActionButton: FloatingActionButton.extended(onPressed: _addChild, icon: const Icon(Icons.add), label: const Text('طفل')),
        body: FutureBuilder<List<dynamic>>(
          future: _load(),
          builder: (c, s) {
            if (s.hasError) return Center(child: Text('${s.error}'));
            if (!s.hasData) return const Center(child: CircularProgressIndicator());
            if (s.data!.isEmpty) return const Center(child: Text('أضف أول طفل من الزر تحت'));
            scheduleAll(city: ((s.data!.first['city'] ?? 'jeddah') as String), tasks: const []);
            return ListView(children: [
              const PendingRequests(),
              for (final ch in s.data!)
                ListTile(
                  leading: CircleAvatar(child: Text('${ch['avatar'] ?? '🧒'}', style: const TextStyle(fontSize: 22))),
                  title: Text(ch['name']),
                  subtitle: Text('النقاط: ${ch['fuel']}'),
                  trailing: IconButton(tooltip: 'خيارات', icon: const Icon(Icons.more_vert), onPressed: () => showChildMenu(context, ch, () => setState(() {}))),
                  onLongPress: () => showChildMenu(context, ch, () => setState(() {})),
                  onTap: () async {
                    await Navigator.push(context, MaterialPageRoute(builder: (_) => ChildDetail(child: ch)));
                    setState(() {});
                  },
                )
            ]);
          },
        ),
      );
}

class ChildDetail extends StatefulWidget {
  final Map child;
  const ChildDetail({super.key, required this.child});
  @override
  State<ChildDetail> createState() => _ChildDetailState();
}

class _ChildDetailState extends State<ChildDetail> with WidgetsBindingObserver, AutoRefresh {
  @override
  void refreshNow() => setState(() {});
  String get id => widget.child['id'];

  Future<void> _addTask() async {
    final title = TextEditingController(), pts = TextEditingController(text: '10'), mins = TextEditingController(), n = TextEditingController(text: '1');
    String kind = 'study', rep = 'once';
    String? activity;
    TimeOfDay from = const TimeOfDay(hour: 8, minute: 0), to = const TimeOfDay(hour: 20, minute: 0);
    String fmt(TimeOfDay t) => '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}:00';
    final ok = await showDialog<bool>(
        context: context,
        builder: (c) => StatefulBuilder(
            builder: (c, set) => AlertDialog(
                  title: const Text('مهمة جديدة'),
                  content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
                    OutlinedButton.icon(
                        icon: const Icon(Icons.sports_gymnastics),
                        label: const Text('تمارين رياضة بالحركة'),
                        onPressed: () async {
                          final pick = await openExerciseLibrary(c, pick: true);
                          if (pick != null) set(() { title.text = pick[0] as String; kind = pick[1] as String; mins.text = '${pick[2]}'; pts.text = '${pick[3]}'; activity = 'exercise'; });
                        }),
                    OutlinedButton.icon(
                        icon: const Icon(Icons.library_books),
                        label: const Text('اختر من مكتبة الأنشطة'),
                        onPressed: () async {
                          final pick = await pickFromLibrary(c);
                          if (pick != null) set(() { title.text = pick[0] as String; kind = pick[1] as String; mins.text = '${pick[2]}'; pts.text = '${pick[3]}'; });
                        }),
                    TextField(controller: title, decoration: const InputDecoration(labelText: 'العنوان')),
                    DropdownButton<String>(value: kind, isExpanded: true, items: [for (final e in kinds.entries) DropdownMenuItem(value: e.key, child: Text(e.value))], onChanged: (v) => set(() => kind = v!)),
                    DropdownButton<String?>(value: activity, isExpanded: true, hint: const Text('يتسجل تلقائي لما الطفل يخلص نشاط في التطبيق؟'), items: const [
                      DropdownMenuItem(value: null, child: Text('لا، مهمة عادية (علامة صح يدوية)')),
                      DropdownMenuItem(value: 'exercise', child: Text('تلقائي: تمرين رياضة')),
                      DropdownMenuItem(value: 'learn', child: Text('تلقائي: اختبار تعلّم ناجح')),
                      DropdownMenuItem(value: 'code', child: Text('تلقائي: مرحلة برمجة')),
                      DropdownMenuItem(value: 'focus', child: Text('تلقائي: جلسة تركيز')),
                      DropdownMenuItem(value: 'video', child: Text('تلقائي: مشاهدة فيديو معتمد')),
                    ], onChanged: (v) => set(() => activity = v)),
                    DropdownButton<String>(value: rep, isExpanded: true, items: const [
                      DropdownMenuItem(value: 'once', child: Text('مرة واحدة')),
                      DropdownMenuItem(value: 'perday', child: Text('عدد مرات في اليوم')),
                      DropdownMenuItem(value: 'days', child: Text('كل عدد أيام')),
                      DropdownMenuItem(value: 'hours', child: Text('كل عدد ساعات')),
                      DropdownMenuItem(value: 'minutes', child: Text('كل عدد دقائق (٥ على الأقل)')),
                    ], onChanged: (v) => set(() => rep = v!)),
                    if (rep != 'once') TextField(controller: n, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: rep == 'perday' ? 'كام مرة في اليوم' : rep == 'days' ? 'كل كام يوم' : rep == 'hours' ? 'كل كام ساعة' : 'كل كام دقيقة')),
                    if (rep == 'perday' || rep == 'hours' || rep == 'minutes') Row(children: [
                      Expanded(child: TextButton(onPressed: () async { final t = await showTimePicker(context: c, initialTime: from); if (t != null) set(() => from = t); }, child: Text('من ${from.format(c)}'))),
                      Expanded(child: TextButton(onPressed: () async { final t = await showTimePicker(context: c, initialTime: to); if (t != null) set(() => to = t); }, child: Text('إلى ${to.format(c)}'))),
                    ]),
                    if (rep == 'days') Row(children: [Expanded(child: TextButton(onPressed: () async { final t = await showTimePicker(context: c, initialTime: from); if (t != null) set(() => from = t); }, child: Text('الساعة ${from.format(c)}')))]),
                    TextField(controller: mins, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'المدة بالدقائق (اختياري)')),
                    TextField(controller: pts, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: rep == 'once' ? 'النقاط' : 'النقاط لكل مرة (الحد اليومي ١٠٠)')),
                  ])),
                  actions: [
                    TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('إلغاء')),
                    FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('حفظ')),
                  ],
                )));
    if (ok != true || title.text.trim().isEmpty) return;
    try {
      final uid = sb().auth.currentUser!.id;
      final p = int.tryParse(pts.text) ?? 10, m = int.tryParse(mins.text), k = (int.tryParse(n.text) ?? 1).clamp(1, 365);
      if (rep == 'once') {
        await sb().from('tasks').insert({'child_id': id, 'title': title.text.trim(), 'kind': kind, 'minutes': m, 'points': p, 'created_by': uid, 'activity': activity});
      } else {
        await sb().from('task_templates').insert({
          'child_id': id, 'title': title.text.trim(), 'kind': kind, 'minutes': m, 'points': p.clamp(0, 50), 'created_by': uid, 'activity': activity,
          'unit': rep == 'hours' ? 'hour' : rep == 'minutes' ? 'minute' : 'day',
          'every_n': rep == 'perday' ? 1 : (rep == 'minutes' ? k.clamp(5, 365) : k),
          'times_per_day': rep == 'perday' ? k.clamp(1, 24) : 1,
          'window_start': fmt(from), 'window_end': fmt(to),
        });
        await sb().rpc('materialize_tasks', params: {'cid': id});
      }
    } catch (e) {
      if (mounted) toast(context, 'حصل خطأ: $e');
    }
    setState(() {});
  }

  Future<void> _code() async {
    try {
      final code = await sb().rpc('create_child_invite', params: {'cid': id});
      if (!mounted) return;
      showDialog(context: context, builder: (c) => AlertDialog(title: const Text('كود الطفل'), content: Text('$code\nيصلح ساعتين ولمرة واحدة. الطفل يفتح التطبيق ويكتب الكود.', style: const TextStyle(fontSize: 18)), actions: [TextButton(onPressed: () => Navigator.pop(c), child: const Text('تم'))]));
    } catch (e) {
      if (mounted) toast(context, '$e');
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(widget.child['name']), actions: [IconButton(tooltip: 'جدول الأسبوع', icon: const Icon(Icons.grid_on), onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => WeeklyChart(childId: id)))), IconButton(tooltip: 'حزم جاهزة', icon: const Icon(Icons.auto_awesome), onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => RoutinePacks(childId: id, themeId: widget.child['theme'] as String?)))), IconButton(tooltip: 'فيديوهات معتمدة', icon: const Icon(Icons.ondemand_video), onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => VideosAdmin(childId: id)))), IconButton(tooltip: 'ركن التعلّم (تجربة)', icon: const Icon(Icons.school), onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const LearnHub()))), IconButton(tooltip: 'معمل البرمجة (تجربة)', icon: const Icon(Icons.extension), onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const CodeLab()))), IconButton(tooltip: 'كود دخول الطفل', icon: const Icon(Icons.qr_code), onPressed: _code)]),
        floatingActionButton: FloatingActionButton.extended(onPressed: _addTask, icon: const Icon(Icons.add_task), label: const Text('مهمة')),
        body: FutureBuilder<List<List<dynamic>>>(
          future: () async {
            await sb().rpc('materialize_tasks', params: {'cid': id});
            final now = DateTime.now();
            final start = DateTime(now.year, now.month, now.day).toUtc().toIso8601String(), end = DateTime(now.year, now.month, now.day + 1).toUtc().toIso8601String();
            return Future.wait([
            sb().from('tasks').select().eq('child_id', id).or('starts_at.is.null,and(starts_at.gte.$start,starts_at.lt.$end)').order('starts_at', ascending: true, nullsFirst: true),
            sb().from('prayer_log').select().eq('child_id', id).eq('day', DateTime.now().toIso8601String().substring(0, 10)),
            sb().from('children').select('fuel,city').eq('id', id),
            sb().from('task_templates').select().eq('child_id', id).order('created_at'),
            sb().from('point_ledger').select('delta,created_at').eq('child_id', id).gte('created_at', DateTime.now().subtract(const Duration(days: 7)).toUtc().toIso8601String()),
            sb().from('prayer_log').select('day').eq('child_id', id).gte('day', DateTime.now().subtract(const Duration(days: 6)).toIso8601String().substring(0, 10)),
          ]);
          }(),
          builder: (c, s) {
            if (s.hasError) return Center(child: Text('${s.error}'));
            if (!s.hasData) return const Center(child: CircularProgressIndicator());
            final tasks = s.data![0], pr = s.data![1].map((e) => e['prayer']).toSet(), fuel = s.data![2].first['fuel'], city = s.data![2].first['city'] as String, tpls = s.data![3], week = s.data![4], weekPrayers = s.data![5];
            final weekPts = week.fold<int>(0, (a, e) => a + (e['delta'] as int)), doneToday = tasks.where((t) => t['status'] == 'done').length;
            final times = todayPrayerTimes(city);
            return ListView(padding: const EdgeInsets.all(12), children: [
              Card(child: ListTile(
                leading: const Icon(Icons.water_drop_outlined),
                title: const Text('مستكشف الصحة'),
                subtitle: const Text('تابع العادات اللي طفلك سجّلها'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => HealthPage(childId: id, childTheme: kt(widget.child['theme'] as String?), readOnly: true))),
              )),
              Card(child: Padding(padding: const EdgeInsets.all(12), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('ملخص الأسبوع', style: TextStyle(fontWeight: FontWeight.bold)),
                const SizedBox(height: 6),
                Text('نقاط آخر ٧ أيام: $weekPts • صلوات آخر ٧ أيام: ${weekPrayers.length} من ٣٥ • مهام اليوم: $doneToday من ${tasks.length}'),
                const SizedBox(height: 4),
                Text(weekPrayers.length >= 28 ? 'ممتاز، الالتزام بالصلاة عالي. شجعه بكلمة طيبة.' : weekPrayers.length >= 14 ? 'جيد. جرب تصلوا سوا في وقت ثابت، التكرار مع القدوة أنفع من التذكير.' : 'ابدأ بصلاة واحدة ثابتة (مثلاً المغرب) واحتفلوا بها، الأفضل خطوة صغيرة منتظمة.'),
              ]))),
              Card(child: Padding(padding: const EdgeInsets.all(12), child: Row(children: [
                const Text('مدينة مواقيت الصلاة: '),
                PopupMenuButton<String>(tooltip: 'ثيم الطفل', icon: const Icon(Icons.palette), onSelected: (v) async { await sb().from('children').update({'theme': v}).eq('id', id); if (mounted) toast(context, 'اتغير الثيم'); }, itemBuilder: (_) => [for (final t in kThemes.values) PopupMenuItem(value: t.id, child: Text(t.name))]),
                DropdownButton<String>(value: cities.containsKey(city) ? city : 'jeddah', items: [for (final e in cities.entries) DropdownMenuItem(value: e.key, child: Text(e.value[0] as String))], onChanged: (v) async { await sb().from('children').update({'city': v}).eq('id', id); setState(() {}); }),
              ]))),
              Card(child: Padding(padding: const EdgeInsets.all(12), child: Text(prayers.entries.map((e) => '${e.value} ${hm(times[e.key]!)}').join('  •  '), style: const TextStyle(fontSize: 13)))),
              if (tpls.isNotEmpty) ...[
                const Padding(padding: EdgeInsets.all(8), child: Text('المهام المتكررة', style: TextStyle(fontWeight: FontWeight.bold))),
                for (final t in tpls)
                  ListTile(
                    onTap: () => showTemplateMenu(context, t, childId: id, changed: () => setState(() {})),
                    onLongPress: () => showTemplateMenu(context, t, childId: id, changed: () => setState(() {})),
                    leading: Icon(Icons.repeat, color: t['active'] == true ? null : Colors.grey),
                    title: Text(t['title']),
                    subtitle: Text(repeatText(t)),
                    trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                      Switch(value: t['active'] == true, onChanged: (v) async { await sb().from('task_templates').update({'active': v}).eq('id', t['id']); setState(() {}); }),
                      IconButton(tooltip: 'خيارات', icon: const Icon(Icons.more_vert), onPressed: () => showTemplateMenu(context, t, childId: id, changed: () => setState(() {}))),
                    ]),
                  ),
              ],
              Card(child: ListTile(title: Text('النقاط: $fuel'), subtitle: Text('صلوات اليوم: ${pr.length} من 5 (${[for (final p in prayers.entries) if (pr.contains(p.key)) p.value].join('، ')})'))),
              const Padding(padding: EdgeInsets.all(8), child: Text('المهام', style: TextStyle(fontWeight: FontWeight.bold))),
              if (tasks.isEmpty) const Padding(padding: EdgeInsets.all(8), child: Text('مفيش مهام لسه')),
              for (final t in tasks)
                ListTile(
                  leading: Icon(t['status'] == 'done' ? Icons.check_circle : Icons.radio_button_unchecked, color: t['status'] == 'done' ? Colors.green : null),
                  title: Text(t['title']),
                  subtitle: Text('${kinds[t['kind']]} • ${t['points']} نقطة${t['approved'] == false ? ' • اقتراح من الطفل' : ''}'),
                  trailing: t['approved'] == false
                      ? TextButton(onPressed: () async { await sb().from('tasks').update({'approved': true}).eq('id', t['id']); setState(() {}); }, child: const Text('موافقة'))
                      : IconButton(tooltip: 'خيارات', icon: const Icon(Icons.more_vert), onPressed: () => showTaskMenu(context, t, childId: id, changed: () => setState(() {}))),
                  onTap: () => showTaskMenu(context, t, childId: id, changed: () => setState(() {})),
                  onLongPress: () => showTaskMenu(context, t, childId: id, changed: () => setState(() {})),
                ),
            ]);
          },
        ),
      );
}

String repeatText(Map t) {
  final n = t['every_n'], u = t['unit'], k = t['times_per_day'];
  final w = '${(t['window_start'] as String).substring(0, 5)}–${(t['window_end'] as String).substring(0, 5)}';
  if (u == 'minute') return 'كل $n دقيقة ($w)';
  if (u == 'hour') return 'كل $n ساعة ($w)';
  if (n == 1) return k == 1 ? 'يومياً الساعة ${(t['window_start'] as String).substring(0, 5)}' : '$k مرات في اليوم ($w)';
  return 'كل $n أيام';
}

Future<List<Object>?> pickFromLibrary(BuildContext context) => showModalBottomSheet<List<Object>>(
    context: context,
    isScrollControlled: true,
    builder: (c) => DefaultTabController(
        length: library.length,
        child: SizedBox(
            height: MediaQuery.of(c).size.height * 0.75,
            child: Column(children: [
              TabBar(isScrollable: true, tabs: [for (final k in library.keys) Tab(text: k)]),
              Expanded(
                  child: TabBarView(children: [
                for (final items in library.values)
                  ListView(children: [
                    for (final it in items)
                      ListTile(title: Text(it[0] as String), subtitle: Text('${it[2]} دقيقة • ${it[3]} نقطة'), onTap: () => Navigator.pop(c, it)),
                  ])
              ])),
            ]))));
