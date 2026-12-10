import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kids_mission/notify.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('refresh leaves the one-minute test alone and skips an unchanged plan',
      () async {
    final calls = <MethodCall>[];
    const channel = MethodChannel('dexterous.com/flutter/local_notifications');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    AndroidFlutterLocalNotificationsPlugin.registerWith();
    addTearDown(() {
      messenger.setMockMethodCallHandler(channel, null);
      debugDefaultTargetPlatformOverride = null;
    });
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      switch (call.method) {
        case 'initialize':
        case 'requestNotificationsPermission':
        case 'areNotificationsEnabled':
        case 'canScheduleExactNotifications':
          return true;
        case 'pendingNotificationRequests':
          return [
            {'id': 3, 'title': 'Test'},
            {'id': 1000, 'title': 'Prayer'},
            {'id': 2000, 'title': 'Task'},
          ];
        default:
          return null;
      }
    });
    await scheduleAll(city: 'jeddah', tasks: []);
    expect(
        calls
            .where((call) => call.method == 'cancel')
            .map((call) => call.arguments['id']),
        [1000, 2000]);
    expect(calls.where((call) => call.method == 'cancelAll'), isEmpty);
    expect(calls.where((call) => call.method == 'zonedSchedule'), isNotEmpty);
    calls.clear();
    await scheduleAll(city: 'jeddah', tasks: []);
    expect(
        calls.where((call) =>
            call.method == 'cancel' || call.method == 'zonedSchedule'),
        isEmpty);
  });
}
