import 'package:flutter/material.dart';
import 'main.dart';
import 'parent.dart';
import 'prayer.dart';
import 'theme.dart';

const kAvatars = ['🧒', '👦', '👧', '🧑‍🚀', '🦸', '🦁', '🐼', '🐯', '🦊', '🐬', '🚀', '⚽', '🏎️', '🦄'];
const kRelations = ['أب', 'أم', 'جد', 'جدة', 'عم', 'خال', 'عمة', 'خالة', 'أخ كبير', 'أخت كبيرة', 'مربية/مدرس', 'شخص آخر'];
const kAccess = {'view': 'مشاهدة فقط', 'add': 'يضيف مهام', 'full': 'تحكم كامل'};

Future<bool> _confirm(BuildContext c, String msg) async =>
    (await showDialog<bool>(context: c, builder: (d) => AlertDialog(content: Text(msg), actions: [TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('لا')), FilledButton(onPressed: () => Navigator.pop(d, true), child: const Text('نعم'))]))) == true;

Future<String?> _ask(BuildContext c, String title, String init, {bool number = false}) async {
  final t = TextEditingController(text: init);
  final r = await showDialog<bool>(context: c, builder: (d) => AlertDialog(title: Text(title), content: TextField(controller: t, autofocus: true, keyboardType: number ? TextInputType.number : null), actions: [TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('إلغاء')), FilledButton(onPressed: () => Navigator.pop(d, true), child: const Text('حفظ'))]));
  return r == true ? t.text.trim() : null;
}

Future<T?> _sheet<T>(BuildContext c, String title, List<Widget> items) => showModalBottomSheet<T>(
    context: c,
    isScrollControlled: true,
    builder: (d) => SafeArea(child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [Padding(padding: const EdgeInsets.all(14), child: Text(title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold))), ...items]))));

Future<void> _run(BuildContext c, Future<void> Function() f, VoidCallback done, [String? ok]) async {
  try {
    await f();
    if (ok != null && c.mounted) toast(c, ok);
  } catch (e) {
    if (c.mounted) toast(c, 'حصل خطأ: $e');
  }
  done();
}

/// Options menu for a child (long-press or the ⋮ button on the tile).
Future<void> showChildMenu(BuildContext context, Map ch, VoidCallback changed) async {
  final id = ch['id'] as String;
  Widget item(IconData i, String t, Future<void> Function() f, {Color? color}) => ListTile(leading: Icon(i, color: color), title: Text(t, style: TextStyle(color: color)), onTap: () async { Navigator.pop(context); await f(); });
  await _sheet(context, '${ch['avatar'] ?? '🧒'} ${ch['name']}', [
    item(Icons.edit, 'تعديل الاسم', () async {
      final n = await _ask(context, 'اسم الطفل', ch['name']);
      if (n != null && n.isNotEmpty) await _run(context, () => sb().from('children').update({'name': n}).eq('id', id), changed, 'اتغير الاسم');
    }),
    item(Icons.face, 'تغيير الصورة (الرمز)', () async {
      final a = await _sheet<String>(context, 'اختر رمز', [Padding(padding: const EdgeInsets.all(12), child: Builder(builder: (d) => Wrap(spacing: 12, runSpacing: 12, children: [for (final e in kAvatars) InkWell(onTap: () => Navigator.pop(d, e), child: Text(e, style: const TextStyle(fontSize: 38)))])))]);
      if (a != null) await _run(context, () => sb().from('children').update({'avatar': a}).eq('id', id), changed);
    }),
    item(Icons.cake, 'تعديل سنة الميلاد', () async {
      final y = await _ask(context, 'سنة الميلاد', '${ch['birth_year'] ?? ''}', number: true);
      if (y != null) await _run(context, () => sb().from('children').update({'birth_year': int.tryParse(y)}).eq('id', id), changed);
    }),
    item(Icons.location_city, 'مدينة مواقيت الصلاة', () async {
      final c = await _sheet<String>(context, 'المدينة', [Builder(builder: (d) => Column(children: [for (final e in cities.entries) ListTile(title: Text(e.value[0] as String), onTap: () => Navigator.pop(d, e.key))]))]);
      if (c != null) await _run(context, () => sb().from('children').update({'city': c}).eq('id', id), changed);
    }),
    item(Icons.palette, 'تغيير الثيم', () async {
      final t = await _sheet<String>(context, 'الثيم', [Builder(builder: (d) => Column(children: [for (final t in kThemes.values) ListTile(title: Text('${t.mascot} ${t.name}'), onTap: () => Navigator.pop(d, t.id))]))]);
      if (t != null) await _run(context, () => sb().from('children').update({'theme': t}).eq('id', id), changed, 'اتغير الثيم');
    }),
    item(Icons.supervisor_account, 'مين يدير الطفل (أولياء الأمور)', () => showGuardians(context, ch)),
    item(Icons.qr_code, 'كود دخول جديد للطفل', () async {
      try {
        final code = await sb().rpc('create_child_invite', params: {'cid': id});
        if (context.mounted) showDialog(context: context, builder: (d) => AlertDialog(title: const Text('كود الطفل'), content: Text('$code\nيصلح 24 ساعة ولمرة واحدة.', style: const TextStyle(fontSize: 20)), actions: [TextButton(onPressed: () => Navigator.pop(d), child: const Text('تم'))]));
      } catch (e) {
        if (context.mounted) toast(context, '$e');
      }
    }),
    item(Icons.phonelink_erase, 'فصل جهاز الطفل (تسجيل خروج من بعيد)', () async {
      if (await _confirm(context, 'يفصل موبايل ${ch['name']} الحالي. يحتاج كود جديد ليدخل.')) await _run(context, () => sb().rpc('reset_child_device', params: {'cid': id}), changed, 'اتفصل الجهاز');
    }),
    item(Icons.delete_forever, 'حذف الطفل وكل بياناته', () async {
      if (await _confirm(context, 'متأكد؟ هيتحذف ${ch['name']} بكل مهامه ونقاطه ومش هينفع تتراجع.')) await _run(context, () => sb().from('children').delete().eq('id', id), changed, 'اتحذف');
    }, color: Colors.red),
  ]);
}

Future<void> showGuardians(BuildContext context, Map ch) async {
  final id = ch['id'] as String;
  await showDialog(
      context: context,
      builder: (d) => StatefulBuilder(builder: (d, set) {
            return AlertDialog(
              title: Text('مين يدير ${ch['name']}'),
              content: SizedBox(
                  width: 360,
                  child: FutureBuilder<List<dynamic>>(
                      future: sb().from('guardian_children').select('access,member_id,family_members(id,relation)').eq('child_id', id),
                      builder: (c, s) {
                        if (s.hasError) return Text('${s.error}');
                        if (!s.hasData) return const SizedBox(height: 60, child: Center(child: CircularProgressIndicator()));
                        return Column(mainAxisSize: MainAxisSize.min, children: [
                          const ListTile(leading: Icon(Icons.verified_user), title: Text('أنت (المالك)'), subtitle: Text('تحكم كامل')),
                          for (final g in s.data!)
                            ListTile(
                              leading: const Icon(Icons.person),
                              title: Text('${g['family_members']?['relation'] ?? 'ولي أمر'}'),
                              subtitle: DropdownButton<String>(value: g['access'], isDense: true, items: [for (final e in kAccess.entries) DropdownMenuItem(value: e.key, child: Text(e.value))], onChanged: (v) async { await sb().from('guardian_children').update({'access': v}).eq('child_id', id).eq('member_id', g['member_id']); set(() {}); }),
                              trailing: IconButton(icon: const Icon(Icons.person_remove), onPressed: () async { await sb().from('guardian_children').delete().eq('child_id', id).eq('member_id', g['member_id']); set(() {}); }),
                            ),
                          if (s.data!.isEmpty) const Padding(padding: EdgeInsets.all(8), child: Text('مفيش حد تاني بيدير الطفل ده.')),
                        ]);
                      })),
              actions: [
                TextButton(
                    onPressed: () async {
                      await inviteGuardian(context, id);
                      set(() {});
                    },
                    child: const Text('دعوة شخص')),
                TextButton(onPressed: () => Navigator.pop(d), child: const Text('تم')),
              ],
            );
          }));
}

Future<void> inviteGuardian(BuildContext context, String cid) async {
  String rel = kRelations.first, acc = 'add';
  final ok = await showDialog<bool>(
      context: context,
      builder: (d) => StatefulBuilder(builder: (d, set) => AlertDialog(
            title: const Text('دعوة ولي أمر أو شخص'),
            content: Column(mainAxisSize: MainAxisSize.min, children: [
              DropdownButton<String>(value: rel, isExpanded: true, items: [for (final r in kRelations) DropdownMenuItem(value: r, child: Text(r))], onChanged: (v) => set(() => rel = v!)),
              DropdownButton<String>(value: acc, isExpanded: true, items: [for (final e in kAccess.entries) DropdownMenuItem(value: e.key, child: Text(e.value))], onChanged: (v) => set(() => acc = v!)),
            ]),
            actions: [TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('إلغاء')), FilledButton(onPressed: () => Navigator.pop(d, true), child: const Text('اعمل كود'))],
          )));
  if (ok != true) return;
  try {
    final code = await sb().rpc('create_guardian_invite', params: {'cids': [cid], 'acc': acc, 'rel': rel});
    if (context.mounted) await showDialog(context: context, builder: (d) => AlertDialog(title: const Text('كود الدعوة'), content: Text('$code\nيصلح 24 ساعة ولمرة واحدة.\nالشخص يفتح التطبيق، يعمل حساب بالإيميل، وبعدين يختار «عندي كود دعوة».', style: const TextStyle(fontSize: 16)), actions: [TextButton(onPressed: () => Navigator.pop(d), child: const Text('تم'))]));
  } catch (e) {
    if (context.mounted) toast(context, '$e');
  }
}

/// Options for a single task (tap or long-press). [others] = the family's other children for "move".
Future<void> showTaskMenu(BuildContext context, Map t, {required String childId, required VoidCallback changed}) async {
  final id = t['id'] as String;
  Widget item(IconData i, String s, Future<void> Function() f, {Color? color}) => ListTile(leading: Icon(i, color: color), title: Text(s, style: TextStyle(color: color)), onTap: () async { Navigator.pop(context); await f(); });
  await _sheet(context, '${t['title']}', [
    item(Icons.edit, 'تعديل العنوان والنقاط والمدة', () => editTask(context, t, changed)),
    item(Icons.schedule, 'تغيير الوقت / اليوم', () async {
      final base = t['starts_at'] != null ? DateTime.parse(t['starts_at']).toLocal() : DateTime.now();
      final d = await showDatePicker(context: context, initialDate: base, firstDate: DateTime.now().subtract(const Duration(days: 30)), lastDate: DateTime.now().add(const Duration(days: 365)));
      if (d == null || !context.mounted) return;
      final tm = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(base));
      if (tm == null) return;
      final dt = DateTime(d.year, d.month, d.day, tm.hour, tm.minute);
      await _run(context, () => sb().from('tasks').update({'starts_at': dt.toUtc().toIso8601String()}).eq('id', id), changed, 'اتغير الوقت');
    }),
    if (t['starts_at'] != null) item(Icons.alarm_off, 'شيل الوقت (بدون موعد)', () => _run(context, () => sb().from('tasks').update({'starts_at': null}).eq('id', id), changed)),
    item(Icons.copy, 'نسخ المهمة', () => _run(context, () => sb().from('tasks').insert({'child_id': childId, 'title': t['title'], 'kind': t['kind'], 'minutes': t['minutes'], 'points': t['points'], 'activity': t['activity'], 'created_by': sb().auth.currentUser!.id}), changed, 'اتنسخت')),
    item(Icons.undo, t['status'] == 'done' ? 'رجّعها غير مكتملة' : 'علّمها مكتملة', () => _run(context, () => sb().from('tasks').update({'status': t['status'] == 'done' ? 'todo' : 'done'}).eq('id', id), changed)),
    item(Icons.swap_horiz, 'نقل لطفل تاني', () => _move(context, 'tasks', id, childId, changed)),
    item(Icons.delete_outline, 'حذف', () async { if (await _confirm(context, 'حذف المهمة؟')) await _run(context, () => sb().from('tasks').delete().eq('id', id), changed); }, color: Colors.red),
  ]);
}

Future<void> _move(BuildContext context, String table, String id, String childId, VoidCallback changed) async {
  try {
    final kids = (await sb().from('children').select('id,name').neq('id', childId)) as List;
    if (kids.isEmpty) { if (context.mounted) toast(context, 'مفيش طفل تاني'); return; }
    if (!context.mounted) return;
    final to = await _sheet<String>(context, 'انقل إلى', [Builder(builder: (d) => Column(children: [for (final k in kids) ListTile(title: Text(k['name']), onTap: () => Navigator.pop(d, k['id']))]))]);
    if (to != null && context.mounted) await _run(context, () => sb().from(table).update({'child_id': to}).eq('id', id), changed, 'اتنقلت');
  } catch (e) {
    if (context.mounted) toast(context, '$e');
  }
}

Future<void> editTask(BuildContext context, Map t, VoidCallback changed) async {
  final title = TextEditingController(text: t['title']), pts = TextEditingController(text: '${t['points']}'), mins = TextEditingController(text: '${t['minutes'] ?? ''}');
  String kind = t['kind'];
  final ok = await showDialog<bool>(
      context: context,
      builder: (d) => StatefulBuilder(builder: (d, set) => AlertDialog(
            title: const Text('تعديل المهمة'),
            content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
              TextField(controller: title, decoration: const InputDecoration(labelText: 'العنوان')),
              DropdownButton<String>(value: kind, isExpanded: true, items: [for (final e in kinds.entries) DropdownMenuItem(value: e.key, child: Text(e.value))], onChanged: (v) => set(() => kind = v!)),
              TextField(controller: mins, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'المدة بالدقائق')),
              TextField(controller: pts, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'النقاط')),
            ])),
            actions: [TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('إلغاء')), FilledButton(onPressed: () => Navigator.pop(d, true), child: const Text('حفظ'))],
          )));
  if (ok != true || title.text.trim().isEmpty) return;
  if (!context.mounted) return;
  await _run(context, () => sb().from('tasks').update({'title': title.text.trim(), 'kind': kind, 'minutes': int.tryParse(mins.text), 'points': int.tryParse(pts.text) ?? t['points']}).eq('id', t['id']), changed, 'اتحفظ');
}

/// Options for a repeating-task template.
Future<void> showTemplateMenu(BuildContext context, Map t, {required String childId, required VoidCallback changed}) async {
  final id = t['id'] as String;
  Widget item(IconData i, String s, Future<void> Function() f, {Color? color}) => ListTile(leading: Icon(i, color: color), title: Text(s, style: TextStyle(color: color)), onTap: () async { Navigator.pop(context); await f(); });
  final active = t['active'] == true;
  await _sheet(context, '🔁 ${t['title']}', [
    item(Icons.edit, 'تعديل العنوان والنقاط والتكرار', () => editTemplate(context, t, changed)),
    item(active ? Icons.pause_circle : Icons.play_circle, active ? 'إيقاف مؤقت' : 'تشغيل', () => _run(context, () => sb().from('task_templates').update({'active': !active}).eq('id', id), changed)),
    item(Icons.copy, 'نسخ', () async {
      final c = Map<String, dynamic>.from(t)..remove('id')..remove('created_at')..['created_by'] = sb().auth.currentUser!.id;
      await _run(context, () => sb().from('task_templates').insert(c), changed, 'اتنسخت');
    }),
    item(Icons.swap_horiz, 'نقل لطفل تاني', () => _move(context, 'task_templates', id, childId, changed)),
    item(Icons.delete_outline, 'حذف التكرار', () async { if (await _confirm(context, 'حذف المهمة المتكررة؟')) await _run(context, () => sb().from('task_templates').delete().eq('id', id), changed); }, color: Colors.red),
  ]);
}

Future<void> editTemplate(BuildContext context, Map t, VoidCallback changed) async {
  final title = TextEditingController(text: t['title']), pts = TextEditingController(text: '${t['points']}'), mins = TextEditingController(text: '${t['minutes'] ?? ''}'), n = TextEditingController(text: '${t['every_n']}'), per = TextEditingController(text: '${t['times_per_day']}');
  TimeOfDay p(String s) => TimeOfDay(hour: int.parse(s.substring(0, 2)), minute: int.parse(s.substring(3, 5)));
  String f(TimeOfDay x) => '${x.hour.toString().padLeft(2, '0')}:${x.minute.toString().padLeft(2, '0')}:00';
  var from = p(t['window_start']), to = p(t['window_end']);
  final unit = t['unit'] as String;
  final ok = await showDialog<bool>(
      context: context,
      builder: (d) => StatefulBuilder(builder: (d, set) => AlertDialog(
            title: const Text('تعديل المهمة المتكررة'),
            content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
              TextField(controller: title, decoration: const InputDecoration(labelText: 'العنوان')),
              TextField(controller: n, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: unit == 'day' ? 'كل كام يوم' : unit == 'hour' ? 'كل كام ساعة' : 'كل كام دقيقة')),
              if (unit == 'day') TextField(controller: per, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'كام مرة في اليوم')),
              Row(children: [
                Expanded(child: TextButton(onPressed: () async { final x = await showTimePicker(context: d, initialTime: from); if (x != null) set(() => from = x); }, child: Text('من ${from.format(d)}'))),
                Expanded(child: TextButton(onPressed: () async { final x = await showTimePicker(context: d, initialTime: to); if (x != null) set(() => to = x); }, child: Text('إلى ${to.format(d)}'))),
              ]),
              TextField(controller: mins, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'المدة بالدقائق')),
              TextField(controller: pts, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'النقاط لكل مرة (حتى ٥٠)')),
            ])),
            actions: [TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('إلغاء')), FilledButton(onPressed: () => Navigator.pop(d, true), child: const Text('حفظ'))],
          )));
  if (ok != true || title.text.trim().isEmpty || !context.mounted) return;
  final nn = (int.tryParse(n.text) ?? 1).clamp(unit == 'minute' ? 5 : 1, 365);
  await _run(context, () async {
    await sb().from('task_templates').update({'title': title.text.trim(), 'every_n': nn, 'times_per_day': (int.tryParse(per.text) ?? 1).clamp(1, 24), 'window_start': f(from), 'window_end': f(to), 'minutes': int.tryParse(mins.text), 'points': (int.tryParse(pts.text) ?? 2).clamp(0, 50)}).eq('id', t['id']);
    await sb().rpc('materialize_tasks', params: {'cid': t['child_id']});
  }, changed, 'اتحفظ (المهام الجديدة بالإعدادات الجديدة)');
}
