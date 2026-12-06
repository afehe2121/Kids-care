import 'package:flutter/material.dart';
import 'main.dart';

const kinds = {'study': 'مذاكرة', 'homework': 'واجب', 'prayer': 'صلاة', 'sport': 'رياضة', 'chore': 'مهمة بيت', 'other': 'أخرى'};
const prayers = {'fajr': 'الفجر', 'dhuhr': 'الظهر', 'asr': 'العصر', 'maghrib': 'المغرب', 'isha': 'العشاء'};

class ParentHome extends StatefulWidget {
  const ParentHome({super.key});
  @override
  State<ParentHome> createState() => _ParentHomeState();
}

class _ParentHomeState extends State<ParentHome> {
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
        appBar: AppBar(title: const Text('أولادي'), actions: [IconButton(icon: const Icon(Icons.logout), onPressed: () => sb().auth.signOut())]),
        floatingActionButton: FloatingActionButton.extended(onPressed: _addChild, icon: const Icon(Icons.add), label: const Text('طفل')),
        body: FutureBuilder<List<dynamic>>(
          future: _load(),
          builder: (c, s) {
            if (s.hasError) return Center(child: Text('${s.error}'));
            if (!s.hasData) return const Center(child: CircularProgressIndicator());
            if (s.data!.isEmpty) return const Center(child: Text('أضف أول طفل من الزر تحت'));
            return ListView(children: [
              for (final ch in s.data!)
                ListTile(
                  leading: const CircleAvatar(child: Icon(Icons.child_care)),
                  title: Text(ch['name']),
                  subtitle: Text('النقاط: ${ch['fuel']}'),
                  trailing: const Icon(Icons.chevron_left),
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

class _ChildDetailState extends State<ChildDetail> {
  String get id => widget.child['id'];

  Future<void> _addTask() async {
    final title = TextEditingController(), pts = TextEditingController(text: '10'), mins = TextEditingController();
    String kind = 'study';
    final ok = await showDialog<bool>(
        context: context,
        builder: (c) => StatefulBuilder(
            builder: (c, set) => AlertDialog(
                  title: const Text('مهمة جديدة'),
                  content: Column(mainAxisSize: MainAxisSize.min, children: [
                    TextField(controller: title, decoration: const InputDecoration(labelText: 'العنوان')),
                    DropdownButton<String>(value: kind, isExpanded: true, items: [for (final e in kinds.entries) DropdownMenuItem(value: e.key, child: Text(e.value))], onChanged: (v) => set(() => kind = v!)),
                    TextField(controller: mins, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'المدة بالدقائق (اختياري)')),
                    TextField(controller: pts, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'النقاط')),
                  ]),
                  actions: [
                    TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('إلغاء')),
                    FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('حفظ')),
                  ],
                )));
    if (ok != true || title.text.trim().isEmpty) return;
    await sb().from('tasks').insert({'child_id': id, 'title': title.text.trim(), 'kind': kind, 'minutes': int.tryParse(mins.text), 'points': int.tryParse(pts.text) ?? 10, 'created_by': sb().auth.currentUser!.id});
    setState(() {});
  }

  Future<void> _code() async {
    try {
      final code = await sb().rpc('create_child_invite', params: {'cid': id});
      if (!mounted) return;
      showDialog(context: context, builder: (c) => AlertDialog(title: const Text('كود الطفل'), content: Text('$code\nيصلح 24 ساعة ولمرة واحدة. الطفل يفتح التطبيق ويكتب الكود.', style: const TextStyle(fontSize: 18)), actions: [TextButton(onPressed: () => Navigator.pop(c), child: const Text('تم'))]));
    } catch (e) {
      if (mounted) toast(context, '$e');
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(widget.child['name']), actions: [IconButton(tooltip: 'كود دخول الطفل', icon: const Icon(Icons.qr_code), onPressed: _code)]),
        floatingActionButton: FloatingActionButton.extended(onPressed: _addTask, icon: const Icon(Icons.add_task), label: const Text('مهمة')),
        body: FutureBuilder<List<List<dynamic>>>(
          future: Future.wait([
            sb().from('tasks').select().eq('child_id', id).order('created_at', ascending: false),
            sb().from('prayer_log').select().eq('child_id', id).eq('day', DateTime.now().toIso8601String().substring(0, 10)),
            sb().from('children').select('fuel').eq('id', id),
          ]),
          builder: (c, s) {
            if (s.hasError) return Center(child: Text('${s.error}'));
            if (!s.hasData) return const Center(child: CircularProgressIndicator());
            final tasks = s.data![0], pr = s.data![1].map((e) => e['prayer']).toSet(), fuel = s.data![2].first['fuel'];
            return ListView(padding: const EdgeInsets.all(12), children: [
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
                      : IconButton(icon: const Icon(Icons.delete_outline), onPressed: () async { await sb().from('tasks').delete().eq('id', t['id']); setState(() {}); }),
                ),
            ]);
          },
        ),
      );
}
