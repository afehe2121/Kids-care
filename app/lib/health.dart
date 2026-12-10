import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'main.dart';
import 'theme.dart';

String habitDay(DateTime d) =>
    DateUtils.dateOnly(d).toIso8601String().substring(0, 10);

typedef HabitRow = Map<String, dynamic>;
typedef HabitWeek = Map<String, HabitRow>;

class HealthPage extends StatefulWidget {
  final String childId;
  final KT childTheme;
  final bool readOnly;
  // Optional data callbacks let the page be checked without a live account.
  final Future<HabitWeek> Function(DateTime)? load;
  final Future<void> Function(HabitRow)? save;
  const HealthPage(
      {super.key,
      required this.childId,
      required this.childTheme,
      this.readOnly = false,
      this.load,
      this.save});

  @override
  State<HealthPage> createState() => _HealthPageState();
}

class _HealthPageState extends State<HealthPage> with WidgetsBindingObserver {
  late DateTime _today = DateUtils.dateOnly(DateTime.now());
  late String _selected = habitDay(_today);
  late Future<HabitWeek> _week = _load();
  bool _saving = false;
  bool _saveError = false;
  List<DateTime> get _days => [
        for (int i = 6; i >= 0; i--)
          DateTime(_today.year, _today.month, _today.day - i)
      ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && !_saving) _refresh();
  }

  void _refresh() {
    setState(() {
      final now = DateUtils.dateOnly(DateTime.now());
      if (_today != now) _selected = habitDay(now);
      _today = now;
      _week = _load();
    });
  }

  Future<HabitWeek> _load() async {
    final callback = widget.load;
    if (callback != null) return callback(_today);
    final rows = await sb()
        .from('health_habits')
        .select('day,water,produce,screen_limit,moved')
        .eq('child_id', widget.childId)
        .gte('day', habitDay(_days.first))
        .lte('day', habitDay(_today));
    return {for (final row in rows) row['day'] as String: row};
  }

  Future<void> _change(HabitRow row, String field, Object value) async {
    if (_saving || widget.readOnly) return;
    final now = habitDay(DateTime.now());
    if (_selected != now) {
      _refresh();
      return;
    }
    final next = <String, dynamic>{
      'child_id': widget.childId,
      'day': now,
      'water': row['water'] ?? 0,
      'produce': row['produce'] ?? false,
      'screen_limit': row['screen_limit'] ?? false,
      'moved': row['moved'] ?? false,
      field: value,
    };
    setState(() {
      _saving = true;
      _saveError = false;
    });
    try {
      final callback = widget.save;
      if (callback == null) {
        await sb()
            .from('health_habits')
            .upsert(next, onConflict: 'child_id,day');
      } else {
        await callback(next);
      }
      final rows = await _week;
      if (mounted) setState(() => _week = Future.value({...rows, now: next}));
    } catch (_) {
      if (mounted) setState(() => _saveError = true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => Theme(
        data: themeFor(widget.childTheme.id),
        child: Scaffold(
          appBar: AppBar(title: const Text('مستكشف الصحة'), actions: [
            IconButton(
                tooltip: 'تحديث',
                onPressed: _saving ? null : _refresh,
                icon: const Icon(Icons.refresh)),
          ]),
          body: FutureBuilder<HabitWeek>(
            future: _week,
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return Center(
                    child: FilledButton.icon(
                        onPressed: _refresh,
                        icon: const Icon(Icons.refresh),
                        label: const Text('محاولة تحميل السجل تاني')));
              }
              if (!snapshot.hasData)
                return const Center(
                    child: CircularProgressIndicator(
                        semanticsLabel: 'بنحمّل سجل العادات'));
              final rows = snapshot.data!;
              final row = rows[_selected] ?? {};
              final water = (row['water'] as int?) ?? 0;
              final editable = !widget.readOnly &&
                  _selected == habitDay(_today) &&
                  !_saving &&
                  snapshot.connectionState == ConnectionState.done;
              final theme = Theme.of(context);
              return ListView(padding: const EdgeInsets.all(16), children: [
                Text('عادات آخر ٧ أيام', style: theme.textTheme.headlineSmall),
                const SizedBox(height: 4),
                Text(widget.readOnly
                    ? 'اختار يوم عشان تشوف اللي طفلك سجّله.'
                    : 'اختار يوم عشان تشوف سجلك. تقدر تسجّل عادات النهاردة بس.'),
                const SizedBox(height: 12),
                Wrap(spacing: 8, runSpacing: 6, children: [
                  for (final day in _days)
                    ChoiceChip(
                      label: Text(day == _today
                          ? 'النهاردة'
                          : DateFormat('EEE d', 'ar').format(day)),
                      selected: habitDay(day) == _selected,
                      onSelected: _saving
                          ? null
                          : (_) => setState(() {
                                _selected = habitDay(day);
                                _saveError = false;
                              }),
                    ),
                ]),
                if (_saving)
                  const LinearProgressIndicator(
                      semanticsLabel: 'بنسجّل العادة'),
                if (_saveError)
                  const Padding(
                      padding: EdgeInsets.symmetric(vertical: 8),
                      child: Text(
                          'مقدرناش نتأكد إن التغيير اتحفظ. اضغط تحديث وشوف السجل.')),
                const SizedBox(height: 8),
                if (row.isEmpty && !editable && !_saving)
                  const Card(
                      child: ListTile(
                          leading: Icon(Icons.event_note),
                          title: Text('مفيش عادات متسجلة لليوم ده')))
                else ...[
                  Card(
                      child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('شربت ماية',
                                    style: theme.textTheme.titleMedium),
                                Text('$water كوباية'),
                                const SizedBox(height: 8),
                                ExcludeSemantics(
                                    child: Wrap(
                                        spacing: 6,
                                        runSpacing: 4,
                                        children: [
                                      for (int i = 0; i < 5; i++)
                                        Icon(
                                            i < water
                                                ? Icons.water_drop
                                                : Icons.water_drop_outlined,
                                            color: theme.colorScheme.primary),
                                    ])),
                                if (!widget.readOnly &&
                                    _selected == habitDay(_today))
                                  Wrap(spacing: 8, children: [
                                    OutlinedButton.icon(
                                        onPressed: editable && water > 0
                                            ? () =>
                                                _change(row, 'water', water - 1)
                                            : null,
                                        icon: const Icon(Icons.remove),
                                        label: const Text('نقص كوباية')),
                                    FilledButton.tonalIcon(
                                        onPressed: editable && water < 20
                                            ? () =>
                                                _change(row, 'water', water + 1)
                                            : null,
                                        icon: const Icon(Icons.add),
                                        label: const Text('زود كوباية')),
                                  ]),
                              ]))),
                  for (final (key, label, icon) in const [
                    ('produce', 'أكلت فاكهة أو خضار', Icons.eco_outlined),
                    (
                      'screen_limit',
                      'التزمت بوقت الشاشة المتفق عليه',
                      Icons.phone_android
                    ),
                    ('moved', 'اتحركت أو لعبت رياضة', Icons.directions_run),
                  ])
                    Card(
                        child: CheckboxListTile(
                      title: Text(label),
                      secondary: Icon(icon),
                      value: row[key] == true,
                      onChanged: editable
                          ? (value) => _change(row, key, value ?? false)
                          : null,
                    )),
                ],
              ]);
            },
          ),
        ),
      );
}
