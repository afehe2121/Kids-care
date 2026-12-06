import 'package:flutter/material.dart';
import 'main.dart';
import 'parent.dart' show prayers;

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

class _ChildHomeState extends State<ChildHome> {
  String get today => DateTime.now().toIso8601String().substring(0, 10);

  Future<List<dynamic>> _load() async {
    final ch = ((await sb().from('children').select()) as List).first;
    final tasks = await sb().from('tasks').select().eq('child_id', ch['id']).eq('approved', true).order('created_at', ascending: false);
    final pr = await sb().from('prayer_log').select().eq('child_id', ch['id']).eq('day', today);
    return [ch, tasks, pr];
  }

  Future<void> _suggest(String childId) async {
    final t = TextEditingController();
    final ok = await showDialog<bool>(context: context, builder: (c) => AlertDialog(title: const Text('اقترح مهمة'), content: TextField(controller: t), actions: [TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('إلغاء')), FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('ابعت لبابا'))]));
    if (ok != true || t.text.trim().isEmpty) return;
    await sb().from('tasks').insert({'child_id': childId, 'title': t.text.trim(), 'kind': 'other', 'origin': 'child', 'approved': false, 'created_by': sb().auth.currentUser!.id});
    if (mounted) toast(context, 'اتبعتت لبابا للموافقة');
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<List<dynamic>>(
        future: _load(),
        builder: (c, s) {
          if (s.hasError) return Scaffold(body: Center(child: Text('${s.error}')));
          if (!s.hasData) return const Scaffold(body: Center(child: CircularProgressIndicator()));
          final ch = s.data![0], tasks = s.data![1] as List, done = (s.data![2] as List).map((e) => e['prayer']).toSet();
          final w = themeWords[ch['theme']] ?? themeWords['space']!;
          return Scaffold(
            appBar: AppBar(title: Text('أهلاً ${ch['name']}'), actions: [IconButton(icon: const Icon(Icons.logout), onPressed: () => sb().auth.signOut())]),
            floatingActionButton: FloatingActionButton.extended(onPressed: () => _suggest(ch['id']), icon: const Icon(Icons.lightbulb), label: Text('اقترح ${w['task']}')),
            body: ListView(padding: const EdgeInsets.all(12), children: [
              Card(color: Theme.of(context).colorScheme.primaryContainer, child: Padding(padding: const EdgeInsets.all(20), child: Text('${w['points']}: ${ch['fuel']}', style: const TextStyle(fontSize: 28, fontWeight: FontWeight.bold), textAlign: TextAlign.center))),
              const Padding(padding: EdgeInsets.all(8), child: Text('صلاة اليوم (٥ نقاط لكل صلاة)', style: TextStyle(fontWeight: FontWeight.bold))),
              Wrap(spacing: 8, children: [
                for (final p in prayers.entries)
                  FilterChip(
                    label: Text(p.value),
                    selected: done.contains(p.key),
                    onSelected: done.contains(p.key) ? null : (_) async { await sb().from('prayer_log').insert({'child_id': ch['id'], 'day': today, 'prayer': p.key}); setState(() {}); },
                  )
              ]),
              Padding(padding: const EdgeInsets.all(8), child: Text('${w['task']}ات اليوم', style: const TextStyle(fontWeight: FontWeight.bold))),
              for (final t in tasks)
                CheckboxListTile(
                  value: t['status'] == 'done',
                  title: Text(t['title']),
                  subtitle: Text('${t['points']} ${w['points']}${t['minutes'] != null ? ' • ${t['minutes']} دقيقة' : ''}'),
                  onChanged: t['status'] == 'done' ? null : (_) async { await sb().from('tasks').update({'status': 'done'}).eq('id', t['id']); setState(() {}); },
                ),
            ]),
          );
        },
      );
}
