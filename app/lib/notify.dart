import 'package:adhan/adhan.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;
import 'prayer.dart';

/// Local (on-device) notifications for prayers and due tasks. Android only; the web build skips it.
final _np = FlutterLocalNotificationsPlugin();
bool _ready = false;
const _names = {'fajr': 'الفجر', 'dhuhr': 'الظهر', 'asr': 'العصر', 'maghrib': 'المغرب', 'isha': 'العشاء'};

Future<bool> _init() async {
  if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return false;
  if (_ready) return true;
  try {
    tzdata.initializeTimeZones();
    tz.setLocalLocation(tz.UTC); // we schedule absolute instants, so UTC is enough
    await _np.initialize(const InitializationSettings(android: AndroidInitializationSettings('@mipmap/ic_launcher')));
    final a = _np.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    await a?.requestNotificationsPermission();
    _ready = true;
  } catch (e) {
    debugPrint('notify init failed: $e');
  }
  return _ready;
}

NotificationDetails _d(String ch, String name) => NotificationDetails(
    android: AndroidNotificationDetails(ch, name, importance: Importance.high, priority: Priority.high));

Future<void> _at(int id, DateTime when, String title, String body, String ch, String chName) async {
  if (!when.isAfter(DateTime.now().add(const Duration(seconds: 5)))) return;
  try {
    await _np.zonedSchedule(id, title, body, tz.TZDateTime.from(when, tz.UTC), _d(ch, chName),
        androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle, uiLocalNotificationDateInterpretation: UILocalNotificationDateInterpretation.absoluteTime);
  } catch (e) {
    try {
      await _np.zonedSchedule(id, title, body, tz.TZDateTime.from(when, tz.UTC), _d(ch, chName),
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle, uiLocalNotificationDateInterpretation: UILocalNotificationDateInterpretation.absoluteTime);
    } catch (e2) {
      debugPrint('schedule failed: $e2');
    }
  }
}

/// Reschedules prayer reminders (next 3 days) and today's timed tasks. Safe to call often.
Future<void> scheduleAll({required String city, required List tasks}) async {
  if (!await _init()) return;
  await _np.cancelAll();
  final c = cities[city] ?? cities['jeddah']!;
  final params = city == 'cairo' ? CalculationMethod.egyptian.getParameters() : CalculationMethod.umm_al_qura.getParameters();
  final now = DateTime.now();
  for (var d = 0; d < 3; d++) {
    final day = DateTime(now.year, now.month, now.day + d);
    final pt = PrayerTimes(Coordinates(c[1] as double, c[2] as double), DateComponents(day.year, day.month, day.day), params);
    final m = {'fajr': pt.fajr, 'dhuhr': pt.dhuhr, 'asr': pt.asr, 'maghrib': pt.maghrib, 'isha': pt.isha};
    var i = 0;
    for (final e in m.entries) {
      await _at(1000 + d * 10 + i++, e.value, 'حان وقت صلاة ${_names[e.key]}', 'قوم صلي وسجّلها في التطبيق', 'prayer', 'مواعيد الصلاة');
    }
  }
  var n = 0;
  for (final t in tasks) {
    if (t['status'] == 'done' || t['starts_at'] == null) continue;
    await _at(2000 + n++, DateTime.parse(t['starts_at']).toLocal(), 'حان وقت: ${t['title']}', 'افتح التطبيق وابدأ المهمة', 'tasks', 'المهام');
  }
}

/// Fires one notification now and one in 60 seconds, and returns a plain-Arabic status for the user.
Future<String> testNotifications() async {
  if (kIsWeb) return 'الإشعارات المجدولة شغالة في تطبيق الأندرويد بس، مش في نسخة الويب.';
  if (!await _init()) return 'مقدرتش أشغّل الإشعارات على الجهاز ده.';
  final a = _np.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
  final enabled = await a?.areNotificationsEnabled();
  if (enabled == false) {
    await a?.requestNotificationsPermission();
    return 'الإشعارات مقفولة للتطبيق. افتح إعدادات الموبايل > التطبيقات > إدارة الأولاد > الإشعارات وشغّلها، وبعدين جرب تاني.';
  }
  await _np.show(1, 'تجربة الإشعارات ✅', 'لو شفت الرسالة دي يبقى الإشعارات شغالة', _d('tasks', 'المهام'));
  await _at(3, DateTime.now().add(const Duration(seconds: 60)), 'تجربة مجدولة ⏰', 'الإشعار ده كان مجدول من دقيقة', 'tasks', 'المهام');
  final exact = await a?.canScheduleExactNotifications();
  final pending = (await _np.pendingNotificationRequests()).length;
  return 'اتبعتلك إشعار دلوقتي وإشعار تاني بعد دقيقة (اقفل الشاشة وانتظر). مجدول عندي $pending إشعار. ${exact == false ? 'تنبيه: المنبّهات الدقيقة مقفولة، فالمواعيد ممكن تتأخر شوية.' : ''}\nلو موبايلك شاومي/هواوي: فعّل "التشغيل التلقائي" وشيل التطبيق من توفير البطارية.';
}
