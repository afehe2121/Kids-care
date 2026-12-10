import 'package:flutter/material.dart';
import 'main.dart';
import 'theme.dart';

/// Ready-made routine packs. Each item becomes a daily recurring task for the child.
/// [title, kind, minutes, points, from, to]
const packs = <String, Map<String, dynamic>>{
  'morning': {'name': 'روتين الصباح', 'items': [
    ['أرتب سريري فور استيقاظي', 'chore', 5, 2, '06:00', '09:00'],
    ['أغسل وجهي وأسناني', 'chore', 5, 2, '06:00', '09:00'],
    ['أجهز شنطتي وملابسي', 'chore', 5, 2, '06:00', '09:00'],
  ]},
  'evening': {'name': 'روتين المساء', 'items': [
    ['أضع ملابسي المتسخة في السلة', 'chore', 3, 2, '18:00', '21:00'],
    ['أعيد ألعابي لمكانها', 'chore', 5, 2, '18:00', '21:00'],
    ['أجهز شنطة بكرة', 'chore', 5, 2, '18:00', '21:00'],
    ['أغسل أسناني قبل النوم', 'chore', 3, 2, '20:00', '22:30'],
  ]},
  'azkar': {'name': 'أذكار الصباح والمساء', 'items': [
    ['أذكار الصباح', 'prayer', 5, 3, '05:30', '10:00'],
    ['أذكار المساء', 'prayer', 5, 3, '16:30', '21:00'],
  ]},
  'behaviour': {'name': 'جدول السلوك', 'items': [
    ['كنت صادقاً اليوم', 'other', null, 3, '19:00', '22:00'],
    ['تكلمت بهدوء بدون صراخ', 'other', null, 3, '19:00', '22:00'],
    ['ساعدت شخص اليوم', 'other', null, 3, '19:00', '22:00'],
    ['قلت شكراً ولو سمحت', 'other', null, 2, '19:00', '22:00'],
  ]},
  'health': {'name': 'مستكشف الصحة', 'items': [
    ['شرب ٥ كوبايات ماية', 'other', null, 2, '17:00', '21:00'],
    ['أكل فاكهة أو خضار', 'other', null, 2, '17:00', '21:00'],
    ['شاشة ساعة واحدة بس', 'other', null, 2, '19:00', '22:00'],
    ['حركة أو لعب رياضة', 'sport', 20, 3, '16:00', '20:00', 'exercise'],
  ]},
  'chores': {'name': 'أبطال المنزل', 'items': [
    ['أساعد في تجهيز السفرة', 'chore', 10, 2, '12:00', '14:00'],
    ['أساعد في جمع الأطباق', 'chore', 10, 2, '13:00', '15:00'],
    ['أرتب ألعابي', 'chore', 10, 2, '17:00', '20:00'],
    ['أسقي النباتات', 'chore', 5, 2, '16:00', '18:00'],
  ]},
  'study': {'name': 'خطوات المذاكرة', 'items': [
    ['أجهز مكان المذاكرة', 'study', 5, 2, '16:00', '17:00'],
    ['المادة الأولى (مذاكرة أو واجب)', 'homework', 15, 4, '16:00', '18:00'],
    ['استراحة حركة', 'sport', 5, 1, '16:00', '18:30', 'exercise'],
    ['المادة الثانية', 'homework', 15, 4, '16:00', '19:00'],
    ['مراجعة سريعة', 'study', 10, 3, '17:00', '20:00'],
  ]},
  'prayers': {'name': 'صلاتي بالنجوم', 'items': [
    ['صلاة الفجر', 'prayer', 10, 4, '04:30', '07:00'],
    ['صلاة الظهر', 'prayer', 10, 4, '12:00', '15:30'],
    ['صلاة العصر', 'prayer', 10, 4, '15:30', '18:00'],
    ['صلاة المغرب', 'prayer', 10, 4, '18:00', '19:30'],
    ['صلاة العشاء', 'prayer', 10, 4, '19:30', '22:30'],
  ]},
};

class RoutinePacks extends StatefulWidget {
  final String childId;
  final String? themeId;
  const RoutinePacks({super.key, required this.childId, this.themeId});

  @override
  State<RoutinePacks> createState() => _RoutinePacksState();
}

class _RoutinePacksState extends State<RoutinePacks> {
  String? _adding;
  String? _message;

  Future<void> _add(String key) async {
    if (_adding != null) return;
    setState(() { _adding = key; _message = null; });
    final p = packs[key]!;
    try {
      final me = sb().auth.currentUser!.id;
      final existing = (await sb().from('task_templates').select('title').eq('child_id', widget.childId)).map((e) => e['title']).toSet();
      final rows = [
        for (final it in p['items'] as List)
          if (!existing.contains(it[0])) {'child_id': widget.childId, 'title': it[0], 'kind': it[1], 'minutes': it[2], 'points': it[3], 'unit': 'day', 'every_n': 1, 'times_per_day': 1, 'window_start': '${it[4]}:00', 'window_end': '${it[5]}:00', 'created_by': me, 'activity': it.length > 6 ? it[6] : null}
      ];
      if (rows.isNotEmpty) await sb().from('task_templates').insert(rows);
      if (mounted) toast(context, rows.isEmpty ? 'الحزمة دي مضافة قبل كده' : 'اتضافت ${rows.length} مهمة يومية');
    } catch (_) {
      if (mounted) setState(() => _message = 'مقدرناش نتأكد إن الحزمة اتضافت. جرّب تاني.');
    } finally {
      if (mounted) setState(() => _adding = null);
    }
  }

  static const _icons = <String, IconData>{
    'morning': Icons.wb_sunny_outlined, 'evening': Icons.dark_mode_outlined,
    'azkar': Icons.favorite_border, 'behaviour': Icons.star_border,
    'health': Icons.water_drop_outlined, 'chores': Icons.house_outlined,
    'study': Icons.menu_book, 'prayers': Icons.mosque_outlined,
  };

  @override
  Widget build(BuildContext context) {
    final theme = kt(widget.themeId);
    return Theme(data: themeFor(theme.id), child: Scaffold(
      appBar: AppBar(title: const Text('حزم جاهزة')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Card(color: theme.soft, child: ListTile(
          leading: Icon(Icons.auto_awesome, size: 30, color: theme.c1),
          title: const Text('مهام يومية جاهزة'),
          subtitle: const Text('اختار حزمة. تقدر تعدّل أو تحذف أي مهمة بعد الإضافة.'),
        )),
        if (_message != null) Padding(padding: const EdgeInsets.all(8), child: Text(_message!)),
        for (final entry in packs.entries)
          Card(child: Padding(padding: const EdgeInsets.all(16), child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ListTile(contentPadding: EdgeInsets.zero,
                leading: CircleAvatar(backgroundColor: theme.soft, foregroundColor: theme.c1, child: Icon(_icons[entry.key])),
                title: Text(entry.value['name'] as String),
                subtitle: Text('${(entry.value['items'] as List).length} مهام يومية'),
              ),
              for (final it in entry.value['items'] as List)
                Padding(padding: const EdgeInsets.only(top: 6), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Icon(Icons.circle, size: 6, color: theme.c1), const SizedBox(width: 8), Expanded(child: Text(it[0] as String))])),
              const SizedBox(height: 12),
              FilledButton.tonalIcon(
                onPressed: _adding == null ? () => _add(entry.key) : null,
                icon: _adding == entry.key ? const SizedBox.square(dimension: 16, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.add),
                label: Text(_adding == entry.key ? 'بنضيف الحزمة...' : 'أضف الحزمة'),
              ),
            ],
          ))),
      ]),
    ));
  }
}

/// Weekly chart: colourful card per task with seven day circles (Saturday first), daily totals and a weekly hero badge.
class WeeklyChart extends StatelessWidget {
  final String childId;
  final String? themeOverride;
  const WeeklyChart({super.key, required this.childId, this.themeOverride});
  static const dn = ['السبت', 'الأحد', 'الاثنين', 'الثلاثاء', 'الأربعاء', 'الخميس', 'الجمعة'];
  static const pastel = [Color(0xFFFFD6E0), Color(0xFFFFE3C2), Color(0xFFFFF3B0), Color(0xFFD4F5D0), Color(0xFFCDEBFF), Color(0xFFE3D5FF), Color(0xFFFFD9F2)];

  @override
  Widget build(BuildContext context) {
    final n = DateTime.now();
    final today = DateTime(n.year, n.month, n.day);
    final ws = today.subtract(Duration(days: (today.weekday + 1) % 7)); // Saturday
    final startIso = ws.toUtc().toIso8601String();
    return FutureBuilder<List>(
      future: (() async => [
            (await sb().from('tasks').select('title,status,points,starts_at,created_at').eq('child_id', childId).or('starts_at.gte.$startIso,and(starts_at.is.null,created_at.gte.$startIso)')) as List,
            (await sb().from('children').select('name,theme').eq('id', childId).single()),
          ])(),
      builder: (c, s) {
        final t = kt(s.hasData ? (s.data![1] as Map)['theme'] as String? : themeOverride);
        return Theme(
          data: themeFor(t.id),
          child: Scaffold(
            appBar: AppBar(title: const Text('جدول الأسبوع')),
            body: !s.hasData ? const Center(child: CircularProgressIndicator()) : _body(context, t, (s.data![0] as List), '${(s.data![1] as Map)['name']}', ws, today),
          ),
        );
      },
    );
  }

  static Widget body(BuildContext context, KT t, List tasks, String name, DateTime ws, DateTime today) => WeeklyChart(childId: '')._body(context, t, tasks, name, ws, today);

  Widget _body(BuildContext context, KT t, List tasks, String name, DateTime ws, DateTime today) {
    final titles = <String>[];
    final cell = <String, Map<int, String>>{};
    var pts = 0, done = 0, total = 0;
    for (final x in tasks) {
      final d = DateTime.parse(x['starts_at'] ?? x['created_at']).toLocal();
      final idx = DateTime(d.year, d.month, d.day).difference(ws).inDays;
      if (idx < 0 || idx > 6) continue;
      final ti = x['title'] as String;
      if (!titles.contains(ti)) titles.add(ti);
      final cur = cell.putIfAbsent(ti, () => {});
      total++;
      if (x['status'] == 'done') { done++; pts += (x['points'] as int); cur[idx] = 'done'; } else if (cur[idx] != 'done') { cur[idx] = x['status'] == 'missed' ? 'missed' : 'todo'; }
    }
    final hero = total > 0 && done / total >= 0.8;
    final todayIdx = today.difference(ws).inDays;
    return Backdrop(t: t, child: ListView(padding: const EdgeInsets.all(12), children: [
      Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(gradient: LinearGradient(colors: [t.c1, t.c2]), borderRadius: BorderRadius.circular(26)),
        child: Row(children: [
          Container(width: 64, height: 64, alignment: Alignment.center, decoration: BoxDecoration(color: Colors.white24, shape: BoxShape.circle), child: Text(t.mascot, style: const TextStyle(fontSize: 38))),
          const SizedBox(width: 12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('جدول أبطال ${name.isEmpty ? 'البيت' : name}', style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold)),
            Text('أنجز $done من $total • $pts نقطة', style: const TextStyle(color: Colors.white)),
          ])),
        ]),
      ),
      const SizedBox(height: 10),
      Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          gradient: hero ? const LinearGradient(colors: [Color(0xFFFFE082), Color(0xFFFFB300)]) : null,
          color: hero ? null : Colors.white,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: Colors.amber, width: 2),
        ),
        child: Row(children: [
          Text(hero ? '🏅' : '🎯', style: const TextStyle(fontSize: 40)),
          const SizedBox(width: 12),
          Expanded(child: Text(hero ? '${t.words['hero']} الأسبوع! شكراً لك يا بطل 💛' : 'كمّل ${total == 0 ? '' : '(${(total * 0.8).ceil() - done > 0 ? (total * 0.8).ceil() - done : 0} مهمة كمان) '}عشان تبقى ${t.words['hero']}', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold))),
        ]),
      ),
      const SizedBox(height: 10),
      // day header
      Row(children: [
        for (var i = 0; i < 7; i++)
          Expanded(child: Container(
            margin: const EdgeInsets.symmetric(horizontal: 2),
            padding: const EdgeInsets.symmetric(vertical: 6),
            decoration: BoxDecoration(color: pastel[i], borderRadius: BorderRadius.circular(12), border: i == todayIdx ? Border.all(color: t.c1, width: 2.5) : null),
            child: Text(dn[i].replaceAll('ال', ''), textAlign: TextAlign.center, style: TextStyle(fontSize: 10.5, fontWeight: i == todayIdx ? FontWeight.bold : FontWeight.w500)),
          )),
      ]),
      if (titles.isEmpty) const Padding(padding: EdgeInsets.all(30), child: Center(child: Text('مفيش مهام الأسبوع ده لسه', style: TextStyle(fontSize: 16)))),
      for (final ti in titles)
        Container(
          margin: const EdgeInsets.only(top: 8),
          padding: const EdgeInsets.fromLTRB(8, 8, 8, 8),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18), boxShadow: [BoxShadow(color: Colors.black.withOpacity(.06), blurRadius: 6, offset: const Offset(0, 2))]),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Padding(padding: const EdgeInsets.fromLTRB(4, 0, 4, 6), child: Text(ti, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14))),
            Row(children: [
              for (var i = 0; i < 7; i++)
                Expanded(child: Container(
                  height: 38, margin: const EdgeInsets.symmetric(horizontal: 2),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: cell[ti]?[i] == 'done' ? pastel[i] : pastel[i].withOpacity(.35), borderRadius: BorderRadius.circular(12)),
                  child: Text({'done': '⭐', 'missed': '✖️', 'todo': ''}[cell[ti]?[i]] ?? '', style: const TextStyle(fontSize: 20)),
                )),
            ]),
          ]),
        ),
      const SizedBox(height: 8),
      Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(color: t.c1.withOpacity(.1), borderRadius: BorderRadius.circular(18)),
        child: Row(children: [
          for (var i = 0; i < 7; i++)
            Expanded(child: Column(children: [
              const Text('إنجاز', style: TextStyle(fontSize: 9, color: Colors.grey)),
              Text('${titles.where((x) => cell[x]?[i] == 'done').length}', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18, color: t.c1)),
            ])),
        ]),
      ),
      const SizedBox(height: 20),
    ]));
  }
}
