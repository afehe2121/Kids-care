import 'dart:async';
import 'package:flutter/material.dart';
import 'code_levels.dart';
import 'main.dart';

/// A program is a list of blocks. A block is 'F' (forward), 'L', 'R' or a Repeat.
class Blk {
  final String t; // F, L, R, REP
  int n; // repeat count
  final List<Blk> body;
  Blk(this.t, {this.n = 2, List<Blk>? body}) : body = body ?? [];
}

const _dirs = {'N': Offset(0, -1), 'E': Offset(1, 0), 'S': Offset(0, 1), 'W': Offset(-1, 0)};
const _right = {'N': 'E', 'E': 'S', 'S': 'W', 'W': 'N'};
const _left = {'E': 'N', 'S': 'E', 'W': 'S', 'N': 'W'};
const _arrow = {'N': '⬆️', 'E': '➡️', 'S': '⬇️', 'W': '⬅️'};

int countBlocks(List<Blk> p) => p.fold(0, (a, b) => a + 1 + countBlocks(b.body));

/// Flattens the program into primitive steps (max 500 to stop runaway loops).
List<String> flatten(List<Blk> p) {
  final out = <String>[];
  void go(List<Blk> l) {
    for (final b in l) {
      if (b.t == 'REP') {
        for (var i = 0; i < b.n && out.length < 500; i++) { go(b.body); }
      } else if (out.length < 500) {
        out.add(b.t);
      }
    }
  }
  go(p);
  return out;
}

class CodeLab extends StatelessWidget {
  final Map? child; // child row when opened from the child device (to save progress)
  const CodeLab({super.key, this.child});
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('معمل البرمجة')),
        body: FutureBuilder<List>(
          future: child == null ? Future.value([]) : sb().from('code_progress').select('level_id').eq('child_id', child!['id']),
          builder: (c, s) {
            final done = (s.data ?? []).map((e) => e['level_id']).toSet();
            return ListView(padding: const EdgeInsets.all(12), children: [
              const Card(child: Padding(padding: EdgeInsets.all(12), child: Text('رتّب بلوكات الأوامر ليمشي الروبوت للنجمة ⭐ . اسحب البلوك من تحت إلى البرنامج.'))),
              for (var i = 0; i < codeLevels.length; i++) ...[
                if (i == 0 || codeLevels[i].tier != codeLevels[i - 1].tier)
                  Padding(padding: const EdgeInsets.fromLTRB(8, 16, 8, 4), child: Text({'beginner': 'مبتدئ: تسلسل الأوامر', 'intermediate': 'متوسط: التكرار 🔁 (عدد بلوكات محدود)', 'expert': 'خبير: تكرار داخل تكرار (ميزانية ضيقة)'}[codeLevels[i].tier]!, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16))),
                ListTile(
                  leading: CircleAvatar(child: Text(codeLevels[i].id.substring(1))),
                  title: Text(codeLevels[i].title),
                  subtitle: Text('${codeLevels[i].cap > 0 ? 'حد أقصى ${codeLevels[i].cap} بلوك • ' : ''}${codeLevels[i].pts} نقطة'),
                  trailing: done.contains(codeLevels[i].id) ? const Icon(Icons.check_circle, color: Colors.green) : const Icon(Icons.chevron_left),
                  onTap: () async {
                    await Navigator.push(context, MaterialPageRoute(builder: (_) => LevelScreen(codeLevels[i], child: child)));
                    (c as Element).markNeedsBuild();
                  },
                ),
              ],
            ]);
          },
        ),
      );
}

class LevelScreen extends StatefulWidget {
  final CodeLevel level;
  final Map? child;
  const LevelScreen(this.level, {super.key, this.child});
  @override
  State<LevelScreen> createState() => _LevelScreenState();
}

class _LevelScreenState extends State<LevelScreen> {
  final prog = <Blk>[];
  late int x, y, gx = 0, gy = 0;
  late String dir;
  bool running = false;
  String? msg;
  Timer? timer;

  CodeLevel get lv => widget.level;
  int get h => lv.grid.length;
  int get w => lv.grid[0].length;

  @override
  void initState() {
    super.initState();
    _reset();
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  void _reset() {
    for (var r = 0; r < h; r++) {
      for (var c = 0; c < w; c++) {
        final ch = lv.grid[r][c];
        if (ch == 'S') { x = c; y = r; }
        if (ch == 'G') { gx = c; gy = r; }
      }
    }
    dir = 'E';
    msg = null;
    running = false;
    timer?.cancel();
  }

  bool _free(int cx, int cy) => cx >= 0 && cy >= 0 && cx < w && cy < h && lv.grid[cy][cx] != '#';

  void _run() {
    _reset();
    final steps = flatten(prog);
    if (steps.isEmpty) { setState(() => msg = 'ضيف بلوكات الأول'); return; }
    if (lv.cap > 0 && countBlocks(prog) > lv.cap) { setState(() => msg = 'البلوكات أكتر من الحد (${lv.cap}). استخدم 🔁 كرر'); return; }
    var i = 0;
    setState(() => running = true);
    timer = Timer.periodic(const Duration(milliseconds: 450), (t) async {
      if (i >= steps.length) {
        t.cancel();
        if (x == gx && y == gy) {
          setState(() { running = false; msg = '🎉 برافو! وصلت للنجمة'; });
          _save();
        } else {
          setState(() { running = false; msg = 'الروبوت وقف قبل النجمة، جرب تاني'; });
        }
        return;
      }
      final s = steps[i++];
      setState(() {
        if (s == 'L') { dir = _left[dir]!; }
        else if (s == 'R') { dir = _right[dir]!; }
        else {
          final d = _dirs[dir]!;
          final nx = x + d.dx.toInt(), ny = y + d.dy.toInt();
          if (_free(nx, ny)) { x = nx; y = ny; } else { t.cancel(); running = false; msg = '💥 الروبوت خبط في حاجز'; }
        }
      });
    });
  }

  Future<void> _save() async {
    if (widget.child == null) return;
    try {
      final p = await sb().rpc('complete_code_level', params: {'l': lv.id, 'pts': lv.pts, 'nblocks': countBlocks(prog)});
      try { await sb().rpc('complete_activity', params: {'a': 'code'}); } catch (_) {}
      if (mounted && p is int && p > 0) setState(() => msg = '🎉 برافو! وصلت للنجمة وكسبت $p نقطة');
    } catch (e) {
      if (mounted) toast(context, '$e');
    }
  }

  // palette
  Widget _chip(String t, {bool drag = true}) {
    final label = {'F': '⬆️ تقدّم', 'L': '↰ لف يسار', 'R': '↱ لف يمين', 'REP': '🔁 كرر'}[t]!;
    final color = {'F': Colors.blue, 'L': Colors.orange, 'R': Colors.purple, 'REP': Colors.teal}[t]!;
    final chip = Container(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10), decoration: BoxDecoration(color: color.shade100, border: Border.all(color: color), borderRadius: BorderRadius.circular(10)), child: Text(label, style: const TextStyle(fontSize: 16)));
    if (!drag) return chip;
    return Draggable<String>(data: t, feedback: Material(color: Colors.transparent, child: chip), childWhenDragging: Opacity(opacity: 0.4, child: chip), child: chip);
  }

  Widget _slot(List<Blk> list, {bool root = false}) => DragTarget<String>(
        onAcceptWithDetails: (d) => setState(() => list.add(Blk(d.data))),
        builder: (c, cand, rej) => Container(
          constraints: BoxConstraints(minHeight: root ? 90 : 44),
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(color: cand.isNotEmpty ? Colors.green.shade50 : Colors.grey.shade100, border: Border.all(color: cand.isNotEmpty ? Colors.green : Colors.grey.shade400), borderRadius: BorderRadius.circular(10)),
          child: list.isEmpty
              ? Text(root ? 'اسحب البلوكات هنا' : 'اسحب هنا', style: const TextStyle(color: Colors.grey))
              : Wrap(spacing: 6, runSpacing: 6, children: [
                  for (final b in List.of(list))
                    b.t == 'REP'
                        ? Container(
                            padding: const EdgeInsets.all(6),
                            decoration: BoxDecoration(color: Colors.teal.shade50, border: Border.all(color: Colors.teal), borderRadius: BorderRadius.circular(10)),
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Row(mainAxisSize: MainAxisSize.min, children: [
                                const Text('🔁 كرر '),
                                OutlinedButton(onPressed: () => setState(() => b.n = b.n >= 9 ? 2 : b.n + 1), child: Text('${b.n} مرات')),
                                IconButton(icon: const Icon(Icons.close, size: 18), onPressed: () => setState(() => list.remove(b))),
                              ]),
                              SizedBox(width: 220, child: _slot(b.body)),
                            ]))
                        : InkWell(onTap: () => setState(() => list.remove(b)), child: _chip(b.t, drag: false)),
                ]),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final cell = (MediaQuery.of(context).size.width - 40).clamp(200, 340) / w;
    return Scaffold(
      appBar: AppBar(title: Text(lv.title)),
      body: ListView(padding: const EdgeInsets.all(12), children: [
        Text('💡 ${lv.hint}'),
        const SizedBox(height: 8),
        Center(
            child: SizedBox(
                width: cell * w,
                height: cell * h,
                child: Stack(children: [
                  for (var r = 0; r < h; r++)
                    for (var c = 0; c < w; c++)
                      Positioned(
                          left: c * cell,
                          top: r * cell,
                          width: cell,
                          height: cell,
                          child: Container(
                              margin: const EdgeInsets.all(1),
                              decoration: BoxDecoration(color: lv.grid[r][c] == '#' ? Colors.brown.shade300 : Colors.green.shade100, borderRadius: BorderRadius.circular(6)),
                              child: Center(child: Text(lv.grid[r][c] == '#' ? '🪨' : (r == gy && c == gx ? '⭐' : ''), style: TextStyle(fontSize: cell * .5))))),
                  AnimatedPositioned(duration: const Duration(milliseconds: 300), left: x * cell, top: y * cell, width: cell, height: cell, child: Center(child: Text('🤖', style: TextStyle(fontSize: cell * .6)))),
                  AnimatedPositioned(duration: const Duration(milliseconds: 300), left: x * cell + cell * .62, top: y * cell - 2, child: Text(_arrow[dir]!, style: TextStyle(fontSize: cell * .28))),
                ]))),
        if (msg != null) Padding(padding: const EdgeInsets.all(8), child: Text(msg!, textAlign: TextAlign.center, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold))),
        const SizedBox(height: 8),
        const Text('البلوكات', style: TextStyle(fontWeight: FontWeight.bold)),
        Wrap(spacing: 8, runSpacing: 8, children: [for (final t in (lv.tier == 'beginner' ? const ['F', 'L', 'R'] : const ['F', 'L', 'R', 'REP'])) _chip(t)]),
        const SizedBox(height: 8),
        const Text('برنامجك', style: TextStyle(fontWeight: FontWeight.bold)),
        _slot(prog, root: true),
        const SizedBox(height: 8),
        Row(children: [
          Expanded(child: FilledButton.icon(onPressed: running ? null : _run, icon: const Icon(Icons.play_arrow), label: const Text('شغّل'))),
          const SizedBox(width: 8),
          OutlinedButton(onPressed: () => setState(() { prog.clear(); _reset(); }), child: const Text('مسح')),
          const SizedBox(width: 8),
          OutlinedButton(onPressed: () => setState(_reset), child: const Text('رجوع للبداية')),
        ]),
        Padding(padding: const EdgeInsets.only(top: 8), child: Text('عدد البلوكات: ${countBlocks(prog)}${lv.cap > 0 ? ' من ${lv.cap}' : ''}', style: const TextStyle(color: Colors.grey))),
      ]),
    );
  }
}
