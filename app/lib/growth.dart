import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'main.dart';
import 'theme.dart';

/// Reusable state wrapper: loading / error / empty handling for async screens.
/// Usage: AsyncBox<List>(load: () async => ..., builder: (ctx, data) => Widget).
class AsyncBox<T> extends StatefulWidget {
  final Future<T> Function() load;
  final Widget Function(BuildContext, T, VoidCallback reload) builder;
  const AsyncBox({super.key, required this.load, required this.builder});
  @override
  State<AsyncBox<T>> createState() => _AsyncBoxState<T>();
}

class _AsyncBoxState<T> extends State<AsyncBox<T>> {
  late Future<T> _f = widget.load();
  void _reload() => setState(() => _f = widget.load());
  @override
  Widget build(BuildContext context) => FutureBuilder<T>(
      future: _f,
      builder: (c, s) {
        if (s.hasError) return Center(child: Column(mainAxisSize: MainAxisSize.min, children: [Text('${s.error}'), TextButton(onPressed: _reload, child: const Text('جرّب تاني'))]));
        if (!s.hasData) return const Center(child: CircularProgressIndicator());
        return widget.builder(c, s.data as T, _reload);
      });
}

/// Tree that grows with [leaves] (one leaf per good deed). Pure painter, no state.
class TreePainter extends CustomPainter {
  final int leaves;
  final Color leaf, trunk;
  TreePainter(this.leaves, this.leaf, this.trunk);
  @override
  void paint(Canvas c, Size s) {
    final g = Paint()..color = const Color(0xFFB7E4A0);
    c.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(0, s.height - 18, s.width, 18), const Radius.circular(9)), g);
    final stage = (leaves / 40).clamp(0.25, 1.0);
    final h = s.height * 0.62 * stage;
    final tp = Paint()..color = trunk..strokeWidth = 8 + 10 * stage..strokeCap = StrokeCap.round;
    final base = Offset(s.width / 2, s.height - 14), top = Offset(s.width / 2, s.height - 14 - h);
    c.drawLine(base, top, tp);
    final rnd = math.Random(7);
    final shown = leaves.clamp(0, 150);
    final lp = Paint()..color = leaf;
    final lp2 = Paint()..color = Color.lerp(leaf, Colors.white, .3)!;
    final r = s.width * (0.12 + 0.26 * stage);
    for (var i = 0; i < shown; i++) {
      final a = rnd.nextDouble() * 2 * math.pi, d = math.sqrt(rnd.nextDouble()) * r;
      final p = top + Offset(math.cos(a) * d * 1.3, math.sin(a) * d - r * 0.3);
      c.drawOval(Rect.fromCenter(center: p, width: 14, height: 9), i.isEven ? lp : lp2);
    }
    if (leaves == 0) c.drawCircle(top, 6, lp);
  }
  @override
  bool shouldRepaint(TreePainter o) => o.leaves != leaves || o.leaf != leaf;
}

String treeStage(int n) => n < 5 ? 'برعم صغير 🌱' : n < 20 ? 'شجرة صغيرة 🌿' : n < 60 ? 'شجرة كبيرة 🌳' : 'شجرة مثمرة 🍎';

/// Child "growth" screen: tree, goal reward, prayer stars, rights and duties, printable view.
class GrowthPage extends StatelessWidget {
  final Map child;
  const GrowthPage({super.key, required this.child});
  String get id => child['id'];

  Future<Map<String, dynamic>> _load() async {
    final since = DateTime.now().subtract(const Duration(days: 6)).toIso8601String().substring(0, 10);
    final r = await Future.wait([
      sb().from('tasks').select('id').eq('child_id', id).eq('status', 'done'),
      sb().from('prayer_log').select('day,prayer').eq('child_id', id).gte('day', since),
      sb().from('rewards').select().order('cost'),
      sb().from('child_goal').select('reward_id').eq('child_id', id),
      sb().from('children').select('fuel').eq('id', id),
      sb().from('prayer_log').select('day').eq('child_id', id),
    ]);
    return {'done': (r[0] as List).length, 'week': r[1], 'rewards': r[2], 'goal': (r[3] as List).isEmpty ? null : (r[3] as List).first['reward_id'], 'fuel': (r[4] as List).first['fuel'], 'allPrayers': (r[5] as List).length};
  }

  @override
  Widget build(BuildContext context) {
    final t = kt(themeId.value);
    return Scaffold(
      appBar: AppBar(title: Text('${t.mascot} شجرتي وجوائزي'), actions: [IconButton(tooltip: 'صفحة للطباعة', icon: const Icon(Icons.print), onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => PrintPage(child: child))))]),
      body: AsyncBox<Map<String, dynamic>>(
          load: _load,
          builder: (c, d, reload) {
            final leaves = (d['done'] as int) + (d['allPrayers'] as int);
            final rewards = d['rewards'] as List, goal = d['goal'], fuel = d['fuel'] as int;
            final goalR = rewards.where((r) => r['id'] == goal).toList();
            return ListView(padding: const EdgeInsets.all(12), children: [
              Card(child: Padding(padding: const EdgeInsets.all(12), child: Column(children: [
                Semantics(label: 'شجرة فيها $leaves ورقة', child: SizedBox(height: 240, width: double.infinity, child: CustomPaint(painter: TreePainter(leaves, t.c2, const Color(0xFF8D6E63))))),
                Text('${treeStage(leaves)}  •  $leaves ورقة', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                const Text('كل مهمة أو صلاة تعملها بتطلّع ورقة جديدة'),
              ]))),
              _Section('هدفي (الجائزة اللي أنا اخترتها)'),
              if (goalR.isNotEmpty) Card(child: Padding(padding: const EdgeInsets.all(12), child: Column(children: [
                Text('🎁 ${goalR.first['title']}', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                const SizedBox(height: 8),
                LinearProgressIndicator(minHeight: 14, borderRadius: BorderRadius.circular(8), value: (fuel / (goalR.first['cost'] as int)).clamp(0, 1).toDouble()),
                Text(fuel >= goalR.first['cost'] ? 'وصلت! قول لبابا يسلمك الجائزة 🎉' : 'معاك $fuel من ${goalR.first['cost']} نقطة'),
              ]))),
              if (rewards.isEmpty) const Card(child: Padding(padding: EdgeInsets.all(12), child: Text('بابا لسه ما حطش جوائز.'))),
              for (final r in rewards)
                Card(child: ListTile(
                    leading: Icon(r['id'] == goal ? Icons.star : Icons.card_giftcard, color: r['id'] == goal ? Colors.amber : null),
                    title: Text(r['title']),
                    subtitle: Text('${r['cost']} نقطة'),
                    trailing: TextButton(onPressed: () async { try { await sb().rpc('set_my_goal', params: {'rid': r['id'] == goal ? null : r['id']}); reload(); } catch (e) { if (c.mounted) toast(c, '$e'); } }, child: Text(r['id'] == goal ? 'شيل' : 'اختاره')))),
              _Section('نجوم الصلاة هذا الأسبوع'),
              PrayerStars(rows: d['week'] as List),
              _Section('حقوقي وواجباتي'),
              const RightsDuties(),
            ]);
          }),
    );
  }
}

class _Section extends StatelessWidget {
  final String t;
  const _Section(this.t);
  @override
  Widget build(BuildContext context) => Padding(padding: const EdgeInsets.fromLTRB(8, 14, 8, 4), child: Semantics(header: true, child: Text(t, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold))));
}

const _dayNames = ['الإثنين', 'الثلاثاء', 'الأربعاء', 'الخميس', 'الجمعة', 'السبت', 'الأحد'];
const _pr = {'fajr': 'ف', 'dhuhr': 'ظ', 'asr': 'ع', 'maghrib': 'م', 'isha': 'ء'};
const _pastel = [Color(0xFFFFE0E0), Color(0xFFFFF0D6), Color(0xFFFFFAD1), Color(0xFFE2F5DC), Color(0xFFDCEEFF), Color(0xFFEBE0FF), Color(0xFFFFE0F1)];

/// Prayer-star chart: 7 pastel day columns x 5 prayers. [rows] = prayer_log rows (day, prayer).
class PrayerStars extends StatelessWidget {
  final List rows;
  const PrayerStars({super.key, required this.rows});
  @override
  Widget build(BuildContext context) {
    final today = DateTime.now();
    final days = [for (var i = 6; i >= 0; i--) today.subtract(Duration(days: i))];
    final done = {for (final r in rows) '${r['day']}|${r['prayer']}'};
    return Card(child: Padding(padding: const EdgeInsets.all(8), child: SingleChildScrollView(scrollDirection: Axis.horizontal, child: Row(children: [
      for (final d in days)
        Container(
          width: 74, margin: const EdgeInsets.all(3), padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(color: _pastel[d.weekday - 1], borderRadius: BorderRadius.circular(16)),
          child: Column(children: [
            Text(_dayNames[d.weekday - 1], style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
            for (final p in _pr.entries)
              Semantics(label: '${p.value} ${done.contains('${d.toIso8601String().substring(0, 10)}|${p.key}') ? 'تمت' : 'لم تتم'}', child: Padding(padding: const EdgeInsets.symmetric(vertical: 2), child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                Text(p.value, style: const TextStyle(fontSize: 12)),
                const SizedBox(width: 4),
                Icon(done.contains('${d.toIso8601String().substring(0, 10)}|${p.key}') ? Icons.star_rounded : Icons.star_border_rounded, color: Colors.amber.shade700, size: 24),
              ]))),
          ]),
        ),
    ]))));
  }
}

const kRights = ['أتعلم وألعب بأمان', 'أتغذى وأنام كفاية', 'أُحَب وأُحتَرم', 'أعبّر عن رأيي بأدب', 'أسأل وأتعلم'];
const kDuties = ['أصلي في وقتها', 'أطيع والديّ بالمعروف', 'أذاكر وأعمل واجبي', 'أرتب أغراضي وأساعد في البيت', 'أقول الصدق وأحترم الكبير'];

/// Two rounded cards: rights and duties.
class RightsDuties extends StatelessWidget {
  const RightsDuties({super.key});
  Widget _card(String t, List<String> items, Color bg, IconData i) => Card(color: bg, child: Padding(padding: const EdgeInsets.all(12), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [Icon(i), const SizedBox(width: 6), Text(t, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold))]),
        for (final x in items) Padding(padding: const EdgeInsets.only(top: 6), child: Text('• $x')),
      ])));
  @override
  Widget build(BuildContext context) => Column(children: [
        _card('حقوقي', kRights, const Color(0xFFE2F5DC), Icons.favorite),
        _card('واجباتي', kDuties, const Color(0xFFDCEEFF), Icons.task_alt),
      ]);
}

/// Clean, print-friendly view (browser: Ctrl+P / Share > Print; phone: screenshot or "print" from the system menu).
class PrintPage extends StatelessWidget {
  final Map child;
  const PrintPage({super.key, required this.child});
  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: Colors.white,
        appBar: AppBar(title: const Text('صفحة للطباعة')),
        body: AsyncBox<List>(
            load: () async {
              final since = DateTime.now().subtract(const Duration(days: 6)).toIso8601String().substring(0, 10);
              return [await sb().from('prayer_log').select('day,prayer').eq('child_id', child['id']).gte('day', since), await sb().from('tasks').select('id').eq('child_id', child['id']).eq('status', 'done')];
            },
            builder: (c, d, _) => ListView(padding: const EdgeInsets.all(16), children: [
                  Center(child: Text('${child['avatar'] ?? '🧒'} ${child['name']}', style: const TextStyle(fontSize: 28, fontWeight: FontWeight.bold))),
                  Center(child: Text('أسبوعي: ${(d[1] as List).length} مهمة منجزة')),
                  PrayerStars(rows: d[0] as List),
                  const RightsDuties(),
                ])),
      );
}
