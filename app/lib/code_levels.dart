// Coding lab levels (all verified solvable by a solver). grid: S start, G goal, # rock, . free
class CodeLevel {
  final String id, tier, title, hint, dir;
  final List<String> grid;
  final int pts;
  const CodeLevel(this.id, this.tier, this.title, this.hint, this.grid, this.dir, this.pts);
}

const codeLevels = <CodeLevel>[
  CodeLevel('b1', 'beginner', 'أول خطوات', 'اسحب "تقدّم" ٣ مرات للوصول للنجمة', ['.....', '.....', 'S..G.', '.....', '.....'], 'E', 5),
  CodeLevel('b2', 'beginner', 'لفّة يمين', 'تقدّم، لف يمين، تقدّم', ['S....', '.....', '..G..', '.....', '.....'], 'E', 5),
  CodeLevel('b3', 'beginner', 'لفّة يسار', 'استخدم لف يسار', ['.....', '...G.', '.....', '.....', 'S....'], 'E', 5),
  CodeLevel('b4', 'beginner', 'حائط في الطريق', 'لف حوالين الحائط', ['S.#..', '..#..', '..#G.', '.....', '.....'], 'E', 5),
  CodeLevel('b7', 'beginner', 'حول الصخور', 'الصخور حواجز', ['S.#..', '.##..', '...#G', '.#...', '.....'], 'E', 6),
  CodeLevel('b8', 'beginner', 'التحدي الأخير', 'أطول طريق في المرحلة', ['S.#..', '.##.#', '....#', '###.#', 'G....'], 'E', 8),
];
