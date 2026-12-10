import 'dart:convert';
import 'package:adhan/adhan.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;
import 'package:android_intent_plus/android_intent.dart';
import 'package:flutter/material.dart';
import 'prayer.dart';

/// Local (on-device) notifications for prayers and due tasks. Android only; the web build skips it.
final _np = FlutterLocalNotificationsPlugin();
bool _ready = false;
const _names = {'fajr': 'الفجر', 'dhuhr': 'الظهر', 'asr': 'العصر', 'maghrib': 'المغرب', 'isha': 'العشاء'};

Future<bool> initNotifications() => _init();

String lastInitError = '';

Future<bool> _init() async {
  if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return false;
  if (_ready) return true;
  try {
    tzdata.initializeTimeZones();
    tz.setLocalLocation(tz.UTC); // we schedule absolute instants, so UTC is enough
    await _np.initialize(const InitializationSettings(android: AndroidInitializationSettings('@mipmap/ic_launcher')));
    final a = _np.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    await a?.requestNotificationsPermission();
    for (final c in const [['prayer', 'مواعيد الصلاة'], ['tasks', 'المهام']]) {
      await a?.createNotificationChannel(AndroidNotificationChannel(c[0], c[1], importance: Importance.high));
    }
    _ready = true;
  } catch (e) {
    lastInitError = '$e';
    debugPrint('notify init failed: $e');
  }
  return _ready;
}

NotificationDetails _d(String ch, String name) => NotificationDetails(
    android: AndroidNotificationDetails(ch, name, importance: Importance.high, priority: Priority.high));

Future<bool> _at(int id, DateTime when, String title, String body, String ch, String chName) async {
  if (!when.isAfter(DateTime.now().add(const Duration(seconds: 5)))) return true;
  try {
    await _np.zonedSchedule(id, title, body, tz.TZDateTime.from(when, tz.UTC), _d(ch, chName),
        androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle, uiLocalNotificationDateInterpretation: UILocalNotificationDateInterpretation.absoluteTime);
  } catch (e) {
    try {
      await _np.zonedSchedule(id, title, body, tz.TZDateTime.from(when, tz.UTC), _d(ch, chName),
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle, uiLocalNotificationDateInterpretation: UILocalNotificationDateInterpretation.absoluteTime);
    } catch (e2) {
      debugPrint('schedule failed: $e2');
      return false;
    }
  }
  return true;
}

const _firstManagedReminderId = 1000;
Future<void> _scheduleQueue = Future.value();
String? _lastReminderPlan;

/// Refresh only app-managed reminders, leaving immediate and test alerts alone.
Future<void> scheduleAll({required String city, required List tasks}) {
  final next = _scheduleQueue.then((_) => _syncReminders(city, tasks));
  _scheduleQueue = next.catchError((Object error) {
    debugPrint('reminder refresh failed: $error');
  });
  return _scheduleQueue;
}

Future<void> _syncReminders(String city, List tasks) async {
  if (!await _init()) return;
  final now = DateTime.now();
  final reminders = [
    for (final task in tasks)
      if (task['status'] == 'todo' && task['starts_at'] is String)
        (task['starts_at'] as String, task['title'] as String),
  ];
  final android = _np.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
  final exact = await android?.canScheduleExactNotifications();
  final enabled = await android?.areNotificationsEnabled();
  if (enabled != true) { _lastReminderPlan = null; return; }
  final key = jsonEncode([city, now.year, now.month, now.day, now.timeZoneOffset.inMinutes, exact, for (final (startsAt, title) in reminders) [startsAt, title]]);
  if (_lastReminderPlan == key) return;
  _lastReminderPlan = null;
  final pending = await _np.pendingNotificationRequests();
  for (final notification in pending) {
    // IDs below 1000 are reserved for the diagnostics. Never call cancelAll.
    if (notification.id >= _firstManagedReminderId) await _np.cancel(notification.id);
  }
  var complete = true;
  final c = cities[city] ?? cities['jeddah']!;
  final params = city == 'cairo' ? CalculationMethod.egyptian.getParameters() : CalculationMethod.umm_al_qura.getParameters();
  for (var d = 0; d < 3; d++) {
    final day = DateTime(now.year, now.month, now.day + d);
    final pt = PrayerTimes(Coordinates(c[1] as double, c[2] as double), DateComponents(day.year, day.month, day.day), params);
    final m = {'fajr': pt.fajr, 'dhuhr': pt.dhuhr, 'asr': pt.asr, 'maghrib': pt.maghrib, 'isha': pt.isha};
    var i = 0;
    for (final e in m.entries) {
      final scheduled = await _at(_firstManagedReminderId + d * 10 + i++, e.value, 'حان وقت صلاة ${_names[e.key]}', 'قوم صلي وسجّلها في التطبيق', 'prayer', 'مواعيد الصلاة');
      if (!scheduled) complete = false;
    }
  }
  var n = 0;
  for (final (startsAt, title) in reminders) {
    final parsed = DateTime.tryParse(startsAt);
    if (parsed == null) continue;
    final scheduled = await _at(2000 + n++, parsed.toLocal(), 'حان وقت: $title', 'افتح التطبيق وابدأ المهمة', 'tasks', 'المهام');
    if (!scheduled) complete = false;
  }
  if (complete) _lastReminderPlan = key;
}

/// Step-by-step notification self-test. Returns a plain-Arabic report of every step, including errors.
Future<String> testNotifications() async {
  if (kIsWeb) return 'الإشعارات المجدولة شغالة في تطبيق الأندرويد بس، مش في نسخة الويب.';
  final out = <String>[];
  try {
    final ok = await _init();
    out.add(ok ? '١) تجهيز الإشعارات: تمام' : '١) تجهيز الإشعارات: فشل ${lastInitError.isEmpty ? '' : '($lastInitError)'}');
    if (!ok) return out.join('\n');
    final a = _np.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    var enabled = await a?.areNotificationsEnabled();
    if (enabled != true) {
      final granted = await a?.requestNotificationsPermission();
      enabled = await a?.areNotificationsEnabled();
      out.add('٢) إذن الإشعارات: ${enabled == true ? 'اتمنح دلوقتي' : 'مرفوض (رد الطلب: $granted)'}');
    } else {
      out.add('٢) إذن الإشعارات: ممنوح');
    }
    if (enabled != true) {
      out.add('افتح إعدادات الموبايل > التطبيقات > إدارة الأولاد > الإشعارات وشغّلها، وبعدين جرب تاني.');
      return out.join('\n');
    }
    try {
      await _np.show(1, 'تجربة الإشعارات ✅', 'لو شفت الرسالة دي يبقى الإشعارات شغالة', _d('tasks', 'المهام'));
      out.add('٣) إشعار فوري: اتبعت. شوفه في شريط الإشعارات.');
    } catch (e) {
      out.add('٣) إشعار فوري: فشل ($e)');
    }
    try {
      final when = DateTime.now().add(const Duration(seconds: 60));
      final exact = await a?.canScheduleExactNotifications();
      await _np.zonedSchedule(3, 'تجربة مجدولة ⏰', 'الإشعار ده كان مجدول من دقيقة', tz.TZDateTime.from(when, tz.UTC), _d('tasks', 'المهام'),
          androidScheduleMode: exact == true ? AndroidScheduleMode.exactAllowWhileIdle : AndroidScheduleMode.inexactAllowWhileIdle, uiLocalNotificationDateInterpretation: UILocalNotificationDateInterpretation.absoluteTime);
      final pending = (await _np.pendingNotificationRequests()).length;
      out.add('٤) إشعار مجدول بعد دقيقة: اتجدول (${exact == true ? 'دقيق' : 'تقريبي، ممكن يتأخر'}). عدد المجدول عندي: $pending');
    } catch (e) {
      out.add('٤) الإشعار المجدول: فشل ($e)');
    }
    out.add('لو الفوري ظهر والمجدول لا: شيل التطبيق من توفير البطارية وفعّل التشغيل التلقائي (شاومي/هواوي).');
  } catch (e) {
    out.add('حصل خطأ: $e');
  }
  return out.join('\n');
}

Future<void> _intent(String action, {String? pkg, String? component, String? data}) async {
  try {
    await AndroidIntent(action: action, package: pkg, componentName: component, data: data).launch();
  } catch (_) {}
}

/// Runs the self-test and shows a dialog with one-tap fixes for scheduled reminders.
Future<void> showNotifTest(BuildContext context) async {
  final r = await testNotifications();
  if (!context.mounted) return;
  final android = !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
  await showDialog(
      context: context,
      builder: (d) => AlertDialog(
            title: const Text('الإشعارات'),
            content: SingleChildScrollView(
                child: Text('$r\n\n'
                    'لو الإشعار المجدول مجاش، اعمل الخطوات دي بالترتيب (مهم في شاومي وهواوي وسامسونج):\n'
                    '١) اضغط «السماح بالمنبهات الدقيقة» وفعّلها.\n'
                    '٢) اضغط «استثناء من البطارية» واختار «بدون قيود».\n'
                    '٣) في شاومي: اضغط «التشغيل التلقائي» وفعّل التطبيق، وفي أحدث المهام اقفل التطبيق بقفل 🔒.\n'
                    '٤) جرب الجرس تاني وانتظر دقيقة والتطبيق مقفول.')),
            actions: [
              if (android) ...[
                TextButton(
                    onPressed: () async {
                      final a = _np.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
                      await a?.requestExactAlarmsPermission();
                    },
                    child: const Text('السماح بالمنبهات الدقيقة')),
                TextButton(
                    onPressed: () async {
                      await _intent('android.settings.REQUEST_IGNORE_BATTERY_OPTIMIZATIONS', data: 'package:com.ahmed.kids_mission');
                      await _intent('android.settings.IGNORE_BATTERY_OPTIMIZATION_SETTINGS');
                    },
                    child: const Text('استثناء من البطارية')),
                TextButton(
                    onPressed: () async {
                      await _intent('miui.intent.action.OP_AUTO_START', );
                      await _intent('android.settings.APPLICATION_DETAILS_SETTINGS', data: 'package:com.ahmed.kids_mission');
                    },
                    child: const Text('التشغيل التلقائي / إعدادات التطبيق')),
              ],
              TextButton(onPressed: () => Navigator.pop(d), child: const Text('تمام')),
            ],
          ));
}

/// Immediate local notification (used for pairing / exit codes shown to the parent).
Future<void> notifyNow(String title, String body) async {
  if (!await _init()) return;
  try {
    await _np.show(DateTime.now().millisecondsSinceEpoch % 100000 + 5000, title, body, _d('tasks', 'المهام'));
  } catch (_) {}
}
