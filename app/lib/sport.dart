import 'dart:async';
import 'package:flutter/material.dart';
import 'main.dart';
import 'exercises.dart';
import 'moves.dart';
import 'moves_view.dart';

/// Two-frame looping animation of an exercise.
class ExerciseAnim extends StatefulWidget {
  final Exercise ex;
  final double size;
  const ExerciseAnim(this.ex, {super.key, this.size = 220});
  @override
  State<ExerciseAnim> createState() => _ExerciseAnimState();
}

class _ExerciseAnimState extends State<ExerciseAnim> {
  int f = 0;
  Timer? t;
  @override
  void initState() {
    super.initState();
    t = Timer.periodic(const Duration(milliseconds: 800), (_) => setState(() => f = 1 - f));
  }

  @override
  void dispose() {
    t?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox(
      width: widget.size,
      height: widget.size,
      child: Stack(fit: StackFit.expand, children: [
        // both frames stay mounted so switching is instant
        for (var i = 0; i < 2; i++)
          Opacity(opacity: f == i ? 1 : 0, child: Image.network(widget.ex.img(i), fit: BoxFit.cover, errorBuilder: (c, e, s) => const Center(child: Icon(Icons.broken_image)))),
      ]));
}

/// Browse exercise demos. If [pick] is true, the detail sheet offers an "add" button and returns [title, kind, minutes, points].
Future<List<Object>?> openExerciseLibrary(BuildContext context, {bool pick = false}) => Navigator.push<List<Object>>(context, MaterialPageRoute(builder: (_) => ExerciseLibrary(pick: pick)));

class ExerciseLibrary extends StatelessWidget {
  final bool pick;
  const ExerciseLibrary({super.key, this.pick = false});
  @override
  Widget build(BuildContext context) {
    final groups = <String>{for (final e in exercises) e.group, for (final m in moves) m.group}.toList();
    return DefaultTabController(
        length: groups.length,
        child: Scaffold(
          appBar: AppBar(title: const Text('تمارين بالحركة'), bottom: TabBar(isScrollable: true, tabs: [for (final g in groups) Tab(text: g)])),
          body: Column(children: [
            Expanded(
                child: TabBarView(children: [
              for (final g in groups)
                ListView(children: [
                  if (g.contains('مع شخص كبير')) const Padding(padding: EdgeInsets.all(10), child: Text('تنبيه: تمارين الجمباز تتعمل على سطح ناعم ومع شخص كبير قريب.', style: TextStyle(color: Colors.red))),
                  for (final m in moves.where((x) => x.group == g))
                    ListTile(
                      leading: ClipRRect(borderRadius: BorderRadius.circular(8), child: SizedBox(width: 56, height: 56, child: MoveAnim(m, size: 56))),
                      title: Text(m.ar),
                      subtitle: Text('${m.minutes} دقيقة • ${m.points} نقطة'),
                      onTap: () async {
                        final r = await showModalBottomSheet<List<Object>>(context: context, isScrollControlled: true, builder: (c) => _MoveDetail(m, pick));
                        if (r != null && context.mounted) Navigator.pop(context, r);
                      },
                    ),
                  for (final e in exercises.where((x) => x.group == g))
                    ListTile(
                      leading: ClipRRect(borderRadius: BorderRadius.circular(8), child: SizedBox(width: 56, height: 56, child: Image.network(e.img(0), fit: BoxFit.cover, errorBuilder: (c, x, s) => const Icon(Icons.fitness_center)))),
                      title: Text(e.ar),
                      subtitle: Text('${e.minutes} دقيقة • ${e.points} نقطة'),
                      onTap: () async {
                        final r = await showModalBottomSheet<List<Object>>(context: context, isScrollControlled: true, builder: (c) => _Detail(e, pick));
                        if (r != null && context.mounted) Navigator.pop(context, r);
                      },
                    )
                ])
            ])),
            const Padding(padding: EdgeInsets.all(6), child: Text('المصدر: صور free-exercise-db (ملكية عامة) ورسومات التطبيق نفسه لكرة القدم والجمباز. مع تمارين الرياضة اطلب وجود شخص كبير قريب.', style: TextStyle(fontSize: 11, color: Colors.grey))),
          ]),
        ));
  }
}

class _Detail extends StatelessWidget {
  final Exercise e;
  final bool pick;
  const _Detail(this.e, this.pick);
  @override
  Widget build(BuildContext context) => SafeArea(
      child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(e.ar, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            ClipRRect(borderRadius: BorderRadius.circular(12), child: ExerciseAnim(e, size: 260)),
            const SizedBox(height: 8),
            for (var i = 0; i < e.steps.length; i++) Align(alignment: Alignment.centerRight, child: Text('${i + 1}. ${e.steps[i]}', style: const TextStyle(fontSize: 16))),
            const SizedBox(height: 12),
            if (!pick) FilledButton.icon(onPressed: () async { try { final r = await sb().rpc('complete_activity', params: {'a': 'exercise'}); if (context.mounted) { toast(context, r == 1 ? 'برافو! اتسجلت المهمة تلقائي ✅' : 'برافو على التمرين 💪'); Navigator.pop(context); } } catch (_) { if (context.mounted) Navigator.pop(context); } }, icon: const Icon(Icons.check_circle), label: const Text('خلصت التمرين')),
            if (pick) FilledButton.icon(onPressed: () => Navigator.pop(context, <Object>[e.ar, 'sport', e.minutes, e.points]), icon: const Icon(Icons.add_task), label: const Text('اضافة كمهمة')),
          ])));
}

class _MoveDetail extends StatelessWidget {
  final Move m;
  final bool pick;
  const _MoveDetail(this.m, this.pick);
  @override
  Widget build(BuildContext context) => SafeArea(
      child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(m.ar, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            MoveAnim(m, size: 260),
            if (m.adult) const Padding(padding: EdgeInsets.only(top: 8), child: Text('مع شخص كبير قريب وعلى سطح ناعم', style: TextStyle(color: Colors.red, fontWeight: FontWeight.bold))),
            const SizedBox(height: 8),
            for (var i = 0; i < m.steps.length; i++) Align(alignment: Alignment.centerRight, child: Text('${i + 1}. ${m.steps[i]}', style: const TextStyle(fontSize: 16))),
            const SizedBox(height: 12),
            if (!pick) FilledButton.icon(onPressed: () async { try { final r = await sb().rpc('complete_activity', params: {'a': 'exercise'}); if (context.mounted) { toast(context, r == 1 ? 'برافو! اتسجلت المهمة تلقائي ✅' : 'برافو على التمرين 💪'); Navigator.pop(context); } } catch (_) { if (context.mounted) Navigator.pop(context); } }, icon: const Icon(Icons.check_circle), label: const Text('خلصت التمرين')),
            if (pick) FilledButton.icon(onPressed: () => Navigator.pop(context, <Object>[m.ar, 'sport', m.minutes, m.points]), icon: const Icon(Icons.add_task), label: const Text('اضافة كمهمة')),
          ])));
}
