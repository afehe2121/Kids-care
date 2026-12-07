import 'package:flutter/material.dart';
import 'main.dart';

/// Ready-made routine packs. Each item becomes a daily recurring task for the child.
/// [title, kind, minutes, points, from, to]
const packs = <String, Map<String, dynamic>>{
  'morning': {'name': 'روتين الصباح ☀️', 'items': [
    ['أرتب سريري فور استيقاظي', 'chore', 5, 2, '06:00', '09:00'],
    ['أغسل وجهي وأسناني', 'chore', 5, 2, '06:00', '09:00'],
    ['أجهز شنطتي وملابسي', 'chore', 5, 2, '06:00', '09:00'],
  ]},
  'evening': {'name': 'روتين المساء 🌙', 'items': [
    ['أضع ملابسي المتسخة في السلة', 'chore', 3, 2, '18:00', '21:00'],
    ['أعيد ألعابي لمكانها', 'chore', 5, 2, '18:00', '21:00'],
    ['أجهز شنطة بكرة', 'chore', 5, 2, '18:00', '21:00'],
    ['أغسل أسناني قبل النوم', 'chore', 3, 2, '20:00', '22:30'],
  ]},
  'azkar': {'name': 'أذكار الصباح والمساء 📿', 'items': [
    ['أذكار الصباح', 'prayer', 5, 3, '05:30', '10:00'],
    ['أذكار المساء', 'prayer', 5, 3, '16:30', '21:00'],
  ]},
  'behaviour': {'name': 'جدول السلوك 🌟', 'items': [
    ['كنت صادقاً اليوم', 'other', null, 3, '19:00', '22:00'],
    ['تكلمت بهدوء بدون صراخ', 'other', null, 3, '19:00', '22:00'],
    ['ساعدت شخص اليوم', 'other', null, 3, '19:00', '22:00'],
    ['قلت شكراً ولو سمحت', 'other', null, 2, '19:00', '22:00'],
  ]},
  'health': {'name': 'مستكشف الصحة 💧', 'items': [
    ['شرب ٥ كوبايات ماية', 'other', null, 2, '17:00', '21:00'],
    ['أكل فاكهة أو خضار', 'other', null, 2, '17:00', '21:00'],
    ['شاشة ساعة واحدة بس', 'other', null, 2, '19:00', '22:00'],
    ['حركة أو لعب رياضة', 'sport', 20, 3, '16:00', '20:00', 'exercise'],
  ]},
  'chores': {'name': 'أبطال المنزل 🏠', 'items': [
    ['أساعد في تجهيز السفرة', 'chore', 10, 2, '12:00', '14:00'],
    ['أساعد في جمع الأطباق', 'chore', 10, 2, '13:00', '15:00'],
    ['أرتب ألعابي', 'chore', 10, 2, '17:00', '20:00'],
    ['أسقي النباتات', 'chore', 5, 2, '16:00', '18:00'],
  ]},
  'study': {'name': 'خطوات المذاكرة 📚', 'items': [
    ['أجهز مكان المذاكرة', 'study', 5, 2, '16:00', '17:00'],
    ['المادة الأولى (مذاكرة أو واجب)', 'homework', 15, 4, '16:00', '18:00'],
    ['استراحة حركة', 'sport', 5, 1, '16:00', '18:30', 'exercise'],
    ['المادة الثانية', 'homework', 15, 4, '16:00', '19:00'],
    ['مراجعة سريعة', 'study', 10, 3, '17:00', '20:00'],
  ]},
  'prayers': {'name': 'صلاتي بالنجوم ⭐', 'items': [
    ['صلاة الفجر', 'prayer', 10, 4, '04:30', '07:00'],
    ['صلاة الظهر', 'prayer', 10, 4, '12:00', '15:30'],
    ['صلاة العصر', 'prayer', 10, 4, '15:30', '18:00'],
    ['صلاة المغرب', 'prayer', 10, 4, '18:00', '19:30'],
    ['صلاة العشاء', 'prayer', 10, 4, '19:30', '22:30'],
  ]},
};

class RoutinePacks extends StatelessWidget {
  final String childId;
  const RoutinePacks({super.key, required this.childId});

  Future<void> _add(BuildContext c, String key) async {
    final p = packs[key]!;
    try {
      final me = sb().auth.currentUser!.id;
      final existing = ((await sb().from('task_templates').select('title').eq('child_id', childId)) as List).map((e) => e['title']).toSet();
      final rows = [
        for (final it in p['items'] as List)
          if (!existing.contains(it[0])) {'child_id': childId, 'title': it[0], 'kind': it[1], 'minutes': it[2], 'points': it[3], 'unit': 'day', 'every_n': 1, 'times_per_day': 1, 'window_start': '${it[4]}:00', 'window_end': '${it[5]}:00', 'created_by': me, 'activity': it.length > 6 ? it[6] : null}
      ];
      if (rows.isNotEmpty) await sb().from('task_templates').insert(rows);
      if (c.mounted) toast(c, rows.isEmpty ? 'الحزمة دي مضافة قبل كده' : 'اتضافت ${rows.length} مهمة يومية');
    } catch (e) {
      if (c.mounted) toast(c, '$e');
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('حزم جاهزة')),
        body: ListView(padding: const EdgeInsets.all(12), children: [
          const Text('اختار حزمة وتتحول لمهام يومية متكررة. تقدر تعدّل أو تحذف أي مهمة بعدين.', style: TextStyle(color: Colors.grey)),
          for (final e in packs.entries)
            Card(child: ListTile(
              title: Text(e.value['name']),
              subtitle: Text((e.value['items'] as List).map((i) => i[0]).join(' • ')),
              trailing: FilledButton.tonal(onPressed: () => _add(context, e.key), child: const Text('أضف')),
            )),
        ]),
      );
}

/// Weekly chart: tasks (rows) x days (columns, Saturday first) with ticks and totals.
class WeeklyChart extends StatelessWidget {
  final String childId;
  const WeeklyChart({super.key, required this.childId});
  static const dn = ['السبت', 'الأحد', 'الاثنين', 'الثلاثاء', 'الأربعاء', 'الخميس', 'الجمعة'];

  @override
  Widget build(BuildContext context) {
    final n = DateTime.now();
    final today = DateTime(n.year, n.month, n.day);
    final ws = today.subtract(Duration(days: (today.weekday + 1) % 7)); // Saturday
    final startIso = ws.toUtc().toIso8601String();
    return Scaffold(
      appBar: AppBar(title: const Text('جدول الأسبوع')),
      body: FutureBuilder<List>(
        future: (() async => (await sb().from('tasks').select('title,status,points,starts_at,created_at').eq('child_id', childId).or('starts_at.gte.$startIso,and(starts_at.is.null,created_at.gte.$startIso)')) as List)(),
        builder: (c, s) {
          if (!s.hasData) return const Center(child: CircularProgressIndicator());
          final titles = <String>[];
          final cell = <String, Map<int, String>>{};
          var pts = 0, done = 0, total = 0;
          for (final t in s.data!) {
            final d = DateTime.parse(t['starts_at'] ?? t['created_at']).toLocal();
            final idx = DateTime(d.year, d.month, d.day).difference(ws).inDays;
            if (idx < 0 || idx > 6) continue;
            final ti = t['title'] as String;
            if (!titles.contains(ti)) titles.add(ti);
            final cur = cell.putIfAbsent(ti, () => {});
            total++;
            if (t['status'] == 'done') { done++; pts += (t['points'] as int); cur[idx] = 'done'; } else if (cur[idx] != 'done') { cur[idx] = t['status'] == 'missed' ? 'missed' : 'todo'; }
          }
          if (titles.isEmpty) return const Center(child: Text('مفيش مهام الأسبوع ده لسه'));
          final hero = total > 0 && done / total >= 0.8;
          return ListView(padding: const EdgeInsets.all(8), children: [
            Card(color: hero ? Colors.amber.shade100 : null, child: Padding(padding: const EdgeInsets.all(12), child: Text(hero ? '🏆 بطل الأسبوع! أنجز $done من $total مهمة وكسب $pts نقطة' : 'أنجز $done من $total مهمة • $pts نقطة هذا الأسبوع (بطل الأسبوع يحتاج ٨٠٪)', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)))),
            SingleChildScrollView(scrollDirection: Axis.horizontal, child: DataTable(
              columnSpacing: 10, headingRowHeight: 40, dataRowMinHeight: 40,
              columns: [const DataColumn(label: Text('المهمة')), for (var i = 0; i < 7; i++) DataColumn(label: Text(dn[i], style: TextStyle(fontSize: 12, fontWeight: ws.add(Duration(days: i)) == today ? FontWeight.bold : FontWeight.normal)))],
              rows: [
                for (final t in titles)
                  DataRow(cells: [
                    DataCell(SizedBox(width: 150, child: Text(t, style: const TextStyle(fontSize: 12)))),
                    for (var i = 0; i < 7; i++) DataCell(Center(child: Text({'done': '✅', 'missed': '❌', 'todo': '⬜'}[cell[t]?[i]] ?? '', style: const TextStyle(fontSize: 18)))),
                  ]),
                DataRow(cells: [
                  const DataCell(Text('المجموع', style: TextStyle(fontWeight: FontWeight.bold))),
                  for (var i = 0; i < 7; i++) DataCell(Center(child: Text('${titles.where((t) => cell[t]?[i] == 'done').length}', style: const TextStyle(fontWeight: FontWeight.bold)))),
                ]),
              ],
            )),
          ]);
        },
      ),
    );
  }
}
