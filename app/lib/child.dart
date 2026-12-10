import 'dart:async';
import 'package:flutter/material.dart';
import 'growth.dart';
import 'lock.dart';
import 'main.dart';
import 'parent.dart' show prayers;
import 'prayer.dart';
import 'sport.dart';
import 'code_lab.dart';
import 'notify.dart';
import 'learn.dart';
import 'videos.dart';
import 'theme.dart';
import 'routines.dart';
import 'study_timer.dart';
import 'health.dart';

const themeWords = {
  'space': {'task': 'مهمة', 'points': 'وقود'},
  'cars': {'task': 'لفة', 'points': 'بنزين'},
  'animals': {'task': 'مغامرة', 'points': 'موز'},
  'cartoon': {'task': 'تحدي', 'points': 'نجوم'},
};

class ChildHome extends StatefulWidget {
  const ChildHome({super.key});
  @override
  State<ChildHome> createState() => _ChildHomeState();
}

class _ChildHomeState extends State<ChildHome> with WidgetsBindingObserver, AutoRefresh {
  @override
  void refreshNow() => _reload();
  String get today => DateTime.now().toIso8601String().substring(0, 10);
  Timer? _tick;
  String? _due; // in-app reminder text
  List _tasks = [];

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(seconds: 30), (_) => _checkDue());
  }

  @override
  void dispose() {
    themeId.value = 'default';
    _tick?.cancel();
    super.dispose();
  }

  void _checkDue() {
    final now = DateTime.now();
    final due = _tasks.where((t) => t['status'] != 'done' && t['starts_at'] != null && !DateTime.parse(t['starts_at']).toLocal().isAfter(now) && now.difference(DateTime.parse(t['starts_at']).toLocal()).inMinutes < 30).toList();
    final msg = due.isEmpty ? null : 'حان وقت: ${due.first['title']}${due.length > 1 ? ' (+${due.length - 1})' : ''}';
    if (msg != _due) setState(() => _due = msg);
  }

  late Future<List<dynamic>> _f = _load();
  void _reload() => setState(() => _f = _load());

  Future<List<dynamic>> _load() async {
    final ch = ((await sb().from('children').select()) as List).first;
    await sb().rpc('materialize_tasks', params: {'cid': ch['id']});
    final n = DateTime.now();
    final start = DateTime(n.year, n.month, n.day).toUtc().toIso8601String(), end = DateTime(n.year, n.month, n.day + 1).toUtc().toIso8601String();
    final tasks = await sb().from('tasks').select().eq('child_id', ch['id']).eq('approved', true).or('starts_at.is.null,and(starts_at.gte.$start,starts_at.lt.$end)').order('starts_at', ascending: true, nullsFirst: true);
    final pr = await sb().from('prayer_log').select().eq('child_id', ch['id']).eq('day', today);
    _tasks = tasks;
    scheduleAll(city: (ch['city'] ?? 'jeddah') as String, tasks: tasks);
    WidgetsBinding.instance.addPostFrameCallback((_) { if (mounted) _checkDue(); });
    return [ch, tasks, pr];
  }

  int _focusMinutes(Map ch) {
    final age = ch['birth_year'] == null ? 10 : DateTime.now().year - (ch['birth_year'] as int);
    return age <= 8 ? 10 : (age <= 12 ? 20 : 25); // shorter focus blocks for younger children
  }

  Future<String> _finishFocus(int minutes) async {
    final points = await sb().rpc('complete_focus', params: {'m': minutes});
    var syncedTask = true;
    try {
      await sb().rpc('complete_activity', params: {'a': 'focus'});
    } catch (_) {
      syncedTask = false;
    }
    if (mounted) _reload();
    final message = points == 0
        ? 'أحسنت! خلّصت الجلسة. وصلت للحد اليومي لنقاط التركيز.'
        : 'أحسنت! خلّصت الجلسة وكسبت $points نقطة.';
    return syncedTask ? message : '$message المهمة المرتبطة ما اتحدّثتش.';
  }

  Future<void> _suggest(String childId) async {
    final t = TextEditingController();
    final ok = await showDialog<bool>(context: context, builder: (c) => AlertDialog(title: const Text('اقترح مهمة'), content: TextField(controller: t), actions: [TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('إلغاء')), FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('ابعت لبابا'))]));
    if (ok != true || t.text.trim().isEmpty) return;
    await sb().from('tasks').insert({'child_id': childId, 'title': t.text.trim(), 'kind': 'other', 'origin': 'child', 'approved': false, 'created_by': sb().auth.currentUser!.id});
    if (mounted) toast(context, 'اتبعتت لبابا للموافقة');
  }

  String _clock(String? iso) {
    if (iso == null) return '';
    final d = DateTime.parse(iso).toLocal();
    return hm(d);
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<List<dynamic>>(
        future: _f,
        builder: (c, s) {
          if (s.hasError) return Scaffold(body: Center(child: FilledButton(onPressed: _reload, child: const Text('محاولة تحميل الصفحة تاني'))));
          if (!s.hasData) return const Scaffold(body: Center(child: CircularProgressIndicator()));
          final ch = s.data![0], tasks = s.data![1] as List, done = (s.data![2] as List).map((e) => e['prayer']).toSet();
          final tk = kt(ch['theme'] as String?);
          final w = tk.words;
          if (themeId.value != tk.id) WidgetsBinding.instance.addPostFrameCallback((_) => themeId.value = tk.id);
          final times = todayPrayerTimes((ch['city'] ?? 'jeddah') as String);
          final doneCount = tasks.where((t) => t['status'] == 'done').length;
          return Scaffold(
            appBar: AppBar(title: Text('${tk.mascot} ${ch['name']}'), actions: [IconButton(tooltip: 'تجربة الإشعارات', icon: const Icon(Icons.notifications_active), onPressed: () => showNotifTest(context)), IconButton(tooltip: 'الثيم', icon: const Icon(Icons.palette), onPressed: () async { final p = await pickTheme(context, tk.id); if (p != null) { try { await sb().rpc('set_my_theme', params: {'t': p}); themeId.value = p; _reload(); } catch (e) { if (mounted) toast(context, '$e'); } } }), IconButton(tooltip: 'شجرتي وجوائزي', icon: const Icon(Icons.park), onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => GrowthPage(child: ch)))), IconButton(tooltip: 'جدولي', icon: const Icon(Icons.grid_on), onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => WeeklyChart(childId: ch['id']))).then((_) => _reload())), IconButton(tooltip: 'كرتون', icon: const Icon(Icons.ondemand_video), onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ChildVideos(child: ch))).then((_) => _reload())), IconButton(tooltip: 'تعلّم', icon: const Icon(Icons.school), onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => LearnHub(child: ch))).then((_) => _reload())), IconButton(tooltip: 'برمجة', icon: const Icon(Icons.extension), onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => CodeLab(child: ch))).then((_) => _reload())), IconButton(tooltip: 'تمارين', icon: const Icon(Icons.sports_gymnastics), onPressed: () => openExerciseLibrary(context).then((_) => _reload())), IconButton(icon: const Icon(Icons.refresh), onPressed: _reload), IconButton(tooltip: 'خروج (بإذن ولي الأمر)', icon: const Icon(Icons.lock), onPressed: () => childExit(context))]),
            floatingActionButton: FloatingActionButton.extended(onPressed: () => _suggest(ch['id']), icon: const Icon(Icons.lightbulb), label: Text('اقترح ${w['task']}')),
            body: Backdrop(t: tk, child: ListView(padding: const EdgeInsets.all(12), children: [
              _due == null ? const SizedBox.shrink() : Card(color: Colors.amber.shade200, child: ListTile(leading: const Icon(Icons.alarm), title: Text(_due!))),
              HeroCard(t: tk, name: '${ch['name']}', points: (ch['fuel'] as num).toInt(), done: doneCount, total: tasks.length),
              StudyTimer(minutes: _focusMinutes(ch), finish: _finishFocus),
              Card(child: ListTile(
                leading: const Icon(Icons.water_drop_outlined),
                title: const Text('مستكشف الصحة'),
                subtitle: const Text('سجّل عاداتك الصحية النهاردة'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => HealthPage(childId: ch['id'], childTheme: tk))),
              )),
              const Padding(padding: EdgeInsets.all(8), child: Text('صلاة اليوم (٥ نقاط لكل صلاة)', style: TextStyle(fontWeight: FontWeight.bold))),
              Wrap(spacing: 8, children: [
                for (final p in prayers.entries)
                  FilterChip(
                    label: Text('${p.value} ${hm(times[p.key]!)}'),
                    selected: done.contains(p.key),
                    onSelected: done.contains(p.key) ? null : (_) async { await sb().from('prayer_log').insert({'child_id': ch['id'], 'day': today, 'prayer': p.key}); _reload(); },
                  )
              ]),
              Padding(padding: const EdgeInsets.all(8), child: Text('${w['task']}ات اليوم', style: const TextStyle(fontWeight: FontWeight.bold))),
              if (tasks.isEmpty) const Padding(padding: EdgeInsets.all(8), child: Text('مفيش مهام النهاردة، يوم جميل!')),
              for (final t in tasks)
                Card(child: CheckboxListTile(
                  value: t['status'] == 'done',
                  title: Text(t['title']),
                  subtitle: Text('${t['starts_at'] != null ? '${_clock(t['starts_at'])} • ' : ''}${t['points']} ${w['points']}${t['minutes'] != null ? ' • ${t['minutes']} دقيقة' : ''}'),
                  onChanged: t['status'] == 'done' ? null : (_) async { await sb().from('tasks').update({'status': 'done'}).eq('id', t['id']); _reload(); },
                )),
            ])),
          );
        },
      );
}
