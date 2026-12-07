import 'dart:math';
import 'package:flutter/material.dart';
import 'main.dart';
import 'learn_data.dart';
import 'speak.dart';

/// Learning hub: English words and Arabic letters, with a short quiz that earns points once per topic.
class LearnHub extends StatelessWidget {
  final Map? child;
  const LearnHub({super.key, this.child});
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('ركن التعلّم')),
        body: ListView(padding: const EdgeInsets.all(12), children: [
          const Padding(padding: EdgeInsets.all(8), child: Text('🇬🇧 تعلّم الإنجليزي', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold))),
          for (final e in enTopics.entries)
            Card(child: ListTile(title: Text(e.value[0] as String), subtitle: Text('${(e.value[1] as List).length} كلمة'), trailing: const Icon(Icons.chevron_left), onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => _Topic(id: 'en_${e.key}', title: e.value[0] as String, cards: [for (final w in e.value[1] as List) _Card(w[0], w[1], w[2])], child: child))))),
          const Padding(padding: EdgeInsets.all(8), child: Text('🔤 تعلّم الحروف العربية', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold))),
          Card(child: ListTile(title: const Text('الحروف الهجائية'), subtitle: Text('${arLetters.length} حرف مع كلمة وصورة'), trailing: const Icon(Icons.chevron_left), onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => _Topic(id: 'ar_letters', title: 'الحروف الهجائية', cards: [for (final l in arLetters) _Card(l[2], '${l[0]}  ${l[1]}', 'حرف ${l[0]}')], child: child))))),
        ]),
      );
}

class _Card {
  final String emoji, front, back;
  _Card(this.emoji, this.front, this.back);
}

/// What to say for a card: English words in English, Arabic letters as the word that goes with them.
String _say(String id, _Card c) => id.startsWith('ar_') ? c.front.split(' ').last : c.front;
String _lang(String id) => id.startsWith('ar_') ? 'ar' : 'en-US';

class _Topic extends StatefulWidget {
  final String id, title;
  final List<_Card> cards;
  final Map? child;
  const _Topic({required this.id, required this.title, required this.cards, this.child});
  @override
  State<_Topic> createState() => _TopicState();
}

class _TopicState extends State<_Topic> {
  int i = 0;
  bool flip = false, quiz = false;
  int qi = 0, score = 0;
  late List<_Card> qs;
  List<_Card> opts = [];
  String? picked;
  final rnd = Random();

  Future<void> _say1(_Card c) async {
    final ok = await speak(_say(widget.id, c), _lang(widget.id));
    if (!ok && mounted) toast(context, 'مفيش صوت ${widget.id.startsWith('ar_') ? 'عربي' : 'إنجليزي'} متاح على الجهاز. ثبّت صوت من إعدادات تحويل النص إلى كلام.');
  }

  void _startQuiz() {
    qs = [...widget.cards]..shuffle(rnd);
    qs = qs.take(min(8, qs.length)).toList();
    qi = 0; score = 0; quiz = true;
    _mkOpts();
  }

  void _mkOpts() {
    final cur = qs[qi];
    final others = [...widget.cards]..remove(cur);
    others.shuffle(rnd);
    opts = [cur, ...others.take(3)]..shuffle(rnd);
    picked = null;
  }

  Future<void> _finish() async {
    final pts = (score * 10 / qs.length).round();
    String m = 'نتيجتك $score من ${qs.length}';
    if (score >= (qs.length * 0.7).ceil() && widget.child != null) {
      try { await sb().rpc('complete_activity', params: {'a': 'learn'}); } catch (_) {}
      try {
        final p = await sb().rpc('complete_code_level', params: {'l': 'learn_${widget.id}', 'pts': pts, 'nblocks': score});
        m += p == 0 ? ' (خدت نقاط الموضوع ده قبل كده)' : ' وكسبت $p نقطة 🎉';
      } catch (_) {}
    } else if (score < (qs.length * 0.7).ceil()) {
      m += ' - ذاكر تاني وجرب مرة كمان';
    }
    if (!mounted) return;
    setState(() => quiz = false);
    toast(context, m);
  }

  @override
  Widget build(BuildContext context) {
    if (quiz) {
      final cur = qs[qi];
      return Scaffold(
        appBar: AppBar(title: Text('اختبار: ${widget.title}')),
        body: Padding(padding: const EdgeInsets.all(16), child: Column(children: [
          Text('سؤال ${qi + 1} من ${qs.length}'),
          const SizedBox(height: 12),
          Text(cur.emoji, style: const TextStyle(fontSize: 90)),
          IconButton.filledTonal(tooltip: 'اسمع', icon: const Icon(Icons.volume_up), onPressed: () => _say1(cur)),
          const SizedBox(height: 8),
          Text(widget.id.startsWith('ar_') ? 'أي حرف أو كلمة دي؟' : 'إيه اسمها بالإنجليزي؟', style: const TextStyle(fontSize: 18)),
          const SizedBox(height: 12),
          for (final o in opts)
            Padding(padding: const EdgeInsets.symmetric(vertical: 4), child: SizedBox(width: double.infinity, child: FilledButton.tonal(
              style: picked == null ? null : FilledButton.styleFrom(backgroundColor: o == cur ? Colors.green.shade200 : (picked == o.front ? Colors.red.shade200 : null)),
              onPressed: picked != null ? null : () async {
                setState(() { picked = o.front; if (o == cur) score++; });
                await Future.delayed(const Duration(milliseconds: 900));
                if (!mounted) return;
                if (qi + 1 >= qs.length) { _finish(); } else { setState(() { qi++; _mkOpts(); }); }
              },
              child: Text(o.front, style: const TextStyle(fontSize: 22))))),
        ])),
      );
    }
    final c = widget.cards[i];
    return Scaffold(
      appBar: AppBar(title: Text(widget.title)),
      body: Padding(padding: const EdgeInsets.all(16), child: Column(children: [
        Text('${i + 1} / ${widget.cards.length}'),
        Expanded(child: GestureDetector(onTap: () { setState(() => flip = !flip); }, child: Card(elevation: 3, child: Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(c.emoji, style: const TextStyle(fontSize: 110)),
          const SizedBox(height: 12),
          Text(flip ? c.back : c.front, style: const TextStyle(fontSize: 34, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          IconButton.filledTonal(iconSize: 40, tooltip: 'اسمع', icon: const Icon(Icons.volume_up), onPressed: () => _say1(c)),
          const Text('اضغط على الكارت عشان تقلبه', style: TextStyle(color: Colors.grey)),
        ]))))),
        Row(children: [
          Expanded(child: OutlinedButton(onPressed: i == 0 ? null : () { setState(() { i--; flip = false; }); _say1(widget.cards[i]); }, child: const Text('السابق'))),
          const SizedBox(width: 8),
          Expanded(child: OutlinedButton(onPressed: i + 1 >= widget.cards.length ? null : () { setState(() { i++; flip = false; }); _say1(widget.cards[i]); }, child: const Text('التالي'))),
        ]),
        const SizedBox(height: 8),
        SizedBox(width: double.infinity, child: FilledButton.icon(icon: const Icon(Icons.quiz), onPressed: () => setState(_startQuiz), label: const Text('ابدأ الاختبار'))),
      ])),
    );
  }
}
