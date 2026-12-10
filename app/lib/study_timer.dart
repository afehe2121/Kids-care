import 'dart:async';
import 'package:flutter/material.dart';

class StudyStep {
  final String title;
  final int minutes;
  final IconData icon;
  const StudyStep(this.title, this.minutes, this.icon);
}

List<StudyStep> studySteps(int focusMinutes) {
  final first = (focusMinutes + 1) ~/ 2;
  final review = focusMinutes < 15 ? 2 : 3;
  return [
    const StudyStep('جهّز مكان المذاكرة', 2, Icons.desk_outlined),
    StudyStep('ذاكر المادة الأولى', first, Icons.looks_one_outlined),
    const StudyStep('خد استراحة حركة', 3, Icons.directions_walk),
    StudyStep('كمّل مع المادة التانية', focusMinutes - first - review,
        Icons.looks_two_outlined),
    StudyStep('راجع اللي ذاكرته', review, Icons.task_alt),
  ];
}

/// Hosts regular focus and guided study in one place, so only one can run.
class StudyTimer extends StatefulWidget {
  final int minutes;
  final Future<String> Function(int) finish;
  final DateTime Function() now;
  const StudyTimer(
      {super.key,
      required this.minutes,
      required this.finish,
      this.now = DateTime.now});

  @override
  State<StudyTimer> createState() => _StudyTimerState();
}

class _StudyTimerState extends State<StudyTimer>
    with WidgetsBindingObserver, AutomaticKeepAliveClientMixin<StudyTimer> {
  @override
  bool get wantKeepAlive => true;
  List<StudyStep> _steps = const [];
  int _step = 0, _credit = 0, _left = 0;
  Timer? _timer;
  DateTime? _endsAt;
  bool _saving = false, _failed = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    _timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _tick();
  }

  void _start(bool guided) {
    _credit = widget.minutes;
    setState(() {
      _steps = guided
          ? studySteps(_credit)
          : [StudyStep('وقت التركيز', _credit, Icons.timer_outlined)];
      _step = 0;
      _failed = false;
    });
    _runStep();
  }

  void _runStep() {
    _timer?.cancel();
    final seconds = _steps[_step].minutes * 60;
    _endsAt = widget.now().add(Duration(seconds: seconds));
    setState(() => _left = seconds);
    _timer = Timer.periodic(const Duration(milliseconds: 250), (_) => _tick());
  }

  void _tick() {
    final end = _endsAt;
    if (end == null || !mounted) return;
    final left = (end.difference(widget.now()).inMilliseconds / 1000).ceil();
    if (left > 0) {
      if (_left != left) setState(() => _left = left);
      return;
    }
    _timer?.cancel();
    _endsAt = null;
    setState(() => _left = 0);
    if (_step == _steps.length - 1) unawaited(_save());
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      final message = await widget.finish(_credit);
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
      setState(() => _steps = const []);
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _stop() {
    _timer?.cancel();
    _endsAt = null;
    setState(() {
      _steps = const [];
      _left = 0;
    });
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final style = Theme.of(context).textTheme;
    final active = _steps.isNotEmpty;
    final guided = _steps.length > 1;
    final current = active ? _steps[_step] : null;
    final clock =
        '${(_left ~/ 60).toString().padLeft(2, '0')}:${(_left % 60).toString().padLeft(2, '0')}';
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('المذاكرة والتركيز', style: style.titleLarge),
            const SizedBox(height: 6),
            if (!active) ...[
              Text(
                  'اختار جلسة تركيز ${widget.minutes} دقيقة، أو قسّمها لخطوات مع استراحة قصيرة.'),
              const SizedBox(height: 10),
              Wrap(runSpacing: 8, spacing: 8, children: [
                FilledButton.icon(
                    onPressed: () => _start(true),
                    icon: const Icon(Icons.menu_book),
                    label: const Text('خطوات المذاكرة')),
                OutlinedButton.icon(
                    onPressed: () => _start(false),
                    icon: const Icon(Icons.timer_outlined),
                    label: const Text('تركيز فقط')),
              ]),
            ] else if (_saving) ...[
              const Text('بنسجّل الجلسة...'),
              const SizedBox(height: 8),
              const LinearProgressIndicator(),
            ] else if (_failed) ...[
              const Text(
                  'مقدرناش نتأكد إن الجلسة اتسجّلت. راجع نقاطك بعد ما الاتصال يرجع.'),
              TextButton(onPressed: _stop, child: const Text('تمام')),
            ] else ...[
              if (guided)
                Text('خطوة ${_step + 1} من ${_steps.length}',
                    style: style.labelLarge),
              const SizedBox(height: 8),
              Row(children: [
                Icon(current!.icon),
                const SizedBox(width: 8),
                Expanded(child: Text(current.title, style: style.titleMedium))
              ]),
              if (_left > 0) ...[
                const SizedBox(height: 12),
                Text(clock,
                    textDirection: TextDirection.ltr,
                    style: style.headlineMedium),
                const SizedBox(height: 8),
                LinearProgressIndicator(
                    value: 1 - _left / (current.minutes * 60)),
              ] else ...[
                const SizedBox(height: 8),
                const Text(
                    'أحسنت! الخطوة خلصت. ابدأ اللي بعدها لما تكون جاهز.'),
              ],
              const SizedBox(height: 8),
              Wrap(runSpacing: 8, spacing: 8, children: [
                if (_left == 0 && _step + 1 < _steps.length)
                  FilledButton.icon(
                      onPressed: () {
                        setState(() => _step++);
                        _runStep();
                      },
                      icon: const Icon(Icons.play_arrow),
                      label: const Text('الخطوة التالية')),
                TextButton(onPressed: _stop, child: const Text('إيقاف الجلسة')),
              ]),
            ],
          ],
        ),
      ),
    );
  }
}
