import 'dart:math';
import 'package:flutter/material.dart';
import 'moves.dart';

Pose _lerp(Pose a, Pose b, double t) {
  double l(double x, double y) => x + (y - x) * t;
  return Pose(l(a.torso, b.torso), l(a.lua, b.lua), l(a.lfa, b.lfa), l(a.rua, b.rua), l(a.rfa, b.rfa), l(a.lul, b.lul), l(a.lll, b.lll), l(a.rul, b.rul), l(a.rll, b.rll), l(a.lift, b.lift), l(a.hx, b.hx),
      a.ball == null || b.ball == null ? a.ball : Offset.lerp(a.ball, b.ball, t));
}

Offset _dir(double deg) => Offset(sin(deg * pi / 180), cos(deg * pi / 180)); // from straight down, + = right

class _Painter extends CustomPainter {
  final Move m;
  final double t;
  _Painter(this.m, this.t);
  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 100;
    Offset T(Offset o) => o * s;
    final a = m.poses.first, b = m.poses.last;
    final p = _lerp(a, b, Curves.easeInOut.transform(t));
    const th = 19.0, sh = 19.0, ua = 12.0, fa = 12.0, tor = 24.0;
    List<Offset> leg(double u, double l, Offset hip) {
      final k = hip + _dir(u) * th;
      return [hip, k, k + _dir(l) * sh];
    }
    final hip0 = Offset.zero;
    final low = max(leg(p.lul, p.lll, hip0)[2].dy, leg(p.rul, p.rll, hip0)[2].dy);
    final hip = Offset(p.hx, 90 - low - p.lift);
    final td = Offset(sin(p.torso * pi / 180), -cos(p.torso * pi / 180));
    final neck = hip + td * tor, head = neck + td * 8;
    final ground = Paint()..color = Colors.grey..strokeWidth = 1.5 * s / 3;
    canvas.drawLine(T(const Offset(0, 90)), T(const Offset(100, 90)), ground);
    for (final c in m.cones) {
      final path = Path()..moveTo(T(Offset(c - 3, 90)).dx, T(const Offset(0, 90)).dy)..lineTo(T(Offset(c + 3, 90)).dx, T(const Offset(0, 90)).dy)..lineTo(T(Offset(c, 80)).dx, T(const Offset(0, 80)).dy)..close();
      canvas.drawPath(path, Paint()..color = Colors.orange);
    }
    Paint pen(Color c, double w) => Paint()..color = c..strokeWidth = w * s / 3..strokeCap = StrokeCap.round..style = PaintingStyle.stroke;
    void poly(List<Offset> pts, Paint pt) {
      final path = Path()..moveTo(T(pts[0]).dx, T(pts[0]).dy);
      for (final q in pts.skip(1)) { path.lineTo(T(q).dx, T(q).dy); }
      canvas.drawPath(path, pt);
    }
    final far = const Color(0xFF7FB3AC), near = const Color(0xFF0E5C52);
    final lleg = leg(p.lul, p.lll, hip), rleg = leg(p.rul, p.rll, hip);
    final le = neck + _dir(p.lua) * ua, re = neck + _dir(p.rua) * ua;
    poly(lleg, pen(far, 11));
    poly([neck, le, le + _dir(p.lfa) * fa], pen(far, 9));
    poly(rleg, pen(near, 11));
    poly([hip, neck], pen(near, 12));
    poly([neck, re, re + _dir(p.rfa) * fa], pen(near, 9));
    canvas.drawCircle(T(head), 6.5 * s, Paint()..color = const Color(0xFFFFD7A8));
    canvas.drawCircle(T(head), 6.5 * s, pen(near, 3));
    if (p.ball != null) {
      canvas.drawCircle(T(p.ball!), 4.5 * s, Paint()..color = Colors.white);
      canvas.drawCircle(T(p.ball!), 4.5 * s, pen(Colors.black87, 2));
    }
  }

  @override
  bool shouldRepaint(_Painter o) => o.t != t || o.m != m;
}

class MoveAnim extends StatefulWidget {
  final Move move;
  final double size;
  const MoveAnim(this.move, {super.key, this.size = 240});
  @override
  State<MoveAnim> createState() => _MoveAnimState();
}

class _MoveAnimState extends State<MoveAnim> with SingleTickerProviderStateMixin {
  late final AnimationController c = AnimationController(vsync: this, duration: const Duration(milliseconds: 900))..repeat(reverse: true);
  @override
  void dispose() {
    c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Container(
      width: widget.size,
      height: widget.size,
      decoration: BoxDecoration(color: const Color(0xFFEAF5F2), borderRadius: BorderRadius.circular(12)),
      child: AnimatedBuilder(animation: c, builder: (_, __) => CustomPaint(painter: _Painter(widget.move, c.value))));
}
