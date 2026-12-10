import 'package:flutter/material.dart';

/// Visual themes for the child side. The parent picks one per child; the child can switch too.
class KT {
  final String id, name, mascot, bgHint;
  final Color seed, c1, c2, soft;
  final List<String> deco;
  final Map<String, String> words;
  const KT(this.id, this.name, this.mascot, this.seed, this.c1, this.c2, this.soft, this.deco, this.words, this.bgHint);
}

const kThemes = <String, KT>{
  'space': KT('space', 'فضاء 🚀', '🧑‍🚀', Color(0xFF5B3FD0), Color(0xFF2B1B7A), Color(0xFF7B4DFF), Color(0xFFF1EDFF), ['⭐', '🪐', '🚀', '🌙', '✨', '☄️'], {'task': 'مهمة', 'points': 'وقود الصاروخ', 'hero': 'قائد الفضاء'}, 'مهمات الفضاء'),
  'cars': KT('cars', 'سيارات 🏎️', '🏎️', Color(0xFFD9381E), Color(0xFFB71C1C), Color(0xFFFF7043), Color(0xFFFFF0EA), ['🏁', '🚗', '🛞', '🚦', '⛽', '🏎️'], {'task': 'لفة', 'points': 'بنزين', 'hero': 'بطل السباق'}, 'لفات السباق'),
  'animals': KT('animals', 'حيوانات 🦁', '🦁', Color(0xFF2E8B3E), Color(0xFF1B6B2A), Color(0xFF8BC34A), Color(0xFFEFF9E8), ['🌿', '🐒', '🍌', '🦋', '🐘', '🌳'], {'task': 'مغامرة', 'points': 'موز', 'hero': 'ملك الغابة'}, 'مغامرات الغابة'),
  'cartoon': KT('cartoon', 'كرتون 🌈', '🦄', Color(0xFFE91E8C), Color(0xFFD81B8A), Color(0xFFFFB74D), Color(0xFFFFEFF8), ['🌈', '⭐', '🎈', '🍭', '💖', '🦄'], {'task': 'تحدي', 'points': 'نجوم', 'hero': 'بطل الأسبوع'}, 'تحديات المرح'),
};

const kDefault = KT('default', 'افتراضي', '🌟', Color(0xFF1F7A6D), Color(0xFF1F7A6D), Color(0xFF4DB6AC), Color(0xFFEAF6F4), ['⭐', '✨', '🌟'], {'task': 'مهمة', 'points': 'نقاط', 'hero': 'بطل الأسبوع'}, 'مهام اليوم');

KT kt(String? id) => kThemes[id] ?? kDefault;

/// Current theme id (child's theme while a child is signed in, 'default' otherwise).
final themeId = ValueNotifier<String>('default');

ThemeData themeFor(String id) {
  final t = kt(id);
  final cs = ColorScheme.fromSeed(seedColor: t.seed);
  return ThemeData(
    colorScheme: cs,
    fontFamily: 'NotoSansArabic',
    useMaterial3: true,
    scaffoldBackgroundColor: t.soft,
    appBarTheme: AppBarTheme(backgroundColor: t.c1, foregroundColor: Colors.white, elevation: 0, centerTitle: true),
    cardTheme: CardThemeData(elevation: 1.5, margin: const EdgeInsets.symmetric(vertical: 6), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20))),
    filledButtonTheme: FilledButtonThemeData(style: FilledButton.styleFrom(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)), padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12))),
    floatingActionButtonTheme: FloatingActionButtonThemeData(backgroundColor: t.c2, foregroundColor: Colors.white),
    chipTheme: ChipThemeData(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
  );
}

/// Soft emoji decorations scattered behind the page.
class Backdrop extends StatelessWidget {
  final KT t;
  final Widget child;
  const Backdrop({super.key, required this.t, required this.child});
  @override
  Widget build(BuildContext context) => Stack(children: [
        Positioned.fill(child: LayoutBuilder(builder: (c, box) {
          final pos = [[.08, .30], [.80, .22], [.15, .62], [.85, .55], [.45, .82], [.70, .90], [.30, .45], [.55, .12]];
          return Stack(children: [
            for (var i = 0; i < pos.length; i++)
              Positioned(left: box.maxWidth * pos[i][0], top: box.maxHeight * pos[i][1], child: Opacity(opacity: .13, child: Text(t.deco[i % t.deco.length], style: TextStyle(fontSize: 38 + (i % 3) * 10)))),
          ]);
        })),
        child,
      ]);
}

/// Big colourful greeting card with the mascot, the points word and the day's progress.
class HeroCard extends StatelessWidget {
  final KT t;
  final String name;
  final int points, done, total;
  const HeroCard({super.key, required this.t, required this.name, required this.points, required this.done, required this.total});
  @override
  Widget build(BuildContext context) {
    final ratio = total == 0 ? 0.0 : done / total;
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 6),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(gradient: LinearGradient(colors: [t.c1, t.c2], begin: Alignment.topRight, end: Alignment.bottomLeft), borderRadius: BorderRadius.circular(26), boxShadow: [BoxShadow(color: t.c1.withOpacity(.35), blurRadius: 14, offset: const Offset(0, 6))]),
      child: Column(children: [
        Row(children: [
          Container(width: 74, height: 74, alignment: Alignment.center, decoration: BoxDecoration(color: Colors.white.withOpacity(.2), shape: BoxShape.circle), child: Text(t.mascot, style: const TextStyle(fontSize: 44))),
          const SizedBox(width: 14),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('أهلاً يا $name', style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.bold)),
            Text(t.bgHint, style: TextStyle(color: Colors.white.withOpacity(.85))),
          ])),
        ]),
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(color: Colors.white.withOpacity(.18), borderRadius: BorderRadius.circular(18)),
          child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            Text('${t.words['points']}', style: const TextStyle(color: Colors.white, fontSize: 16)),
            Text('$points ⭐', style: const TextStyle(color: Colors.white, fontSize: 28, fontWeight: FontWeight.bold)),
          ]),
        ),
        const SizedBox(height: 12),
        ClipRRect(borderRadius: BorderRadius.circular(10), child: LinearProgressIndicator(value: ratio, minHeight: 12, backgroundColor: Colors.white24, valueColor: const AlwaysStoppedAnimation(Colors.amber))),
        const SizedBox(height: 6),
        Text('خلصت $done من $total النهاردة', style: const TextStyle(color: Colors.white)),
      ]),
    );
  }
}

Future<String?> pickTheme(BuildContext context, String current) => showDialog<String>(
    context: context,
    builder: (c) => AlertDialog(
          title: const Text('اختار الثيم'),
          content: Wrap(spacing: 10, runSpacing: 10, children: [
            for (final t in kThemes.values)
              GestureDetector(
                onTap: () => Navigator.pop(c, t.id),
                child: Container(
                  width: 120, padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(gradient: LinearGradient(colors: [t.c1, t.c2]), borderRadius: BorderRadius.circular(18), border: Border.all(color: t.id == current ? Colors.amber : Colors.transparent, width: 4)),
                  child: Column(children: [Text(t.mascot, style: const TextStyle(fontSize: 40)), Text(t.name, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold))]),
                ),
              ),
          ]),
        ));
