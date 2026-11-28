import 'dart:convert';

import 'package:fantastic_guacamole/domain/entities/habit_entity.dart';
import 'package:fantastic_guacamole/domain/ports/notification_scheduler_port.dart';
import 'package:fantastic_guacamole/system/notifications/notification_scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  AndroidFlutterLocalNotificationsPlugin.registerWith();
  const channel = MethodChannel('dexterous.com/flutter/local_notifications');
  final calls = <MethodCall>[];
  var permission = true;
  var exactAccess = false;
  var pending = <Map<String, Object>>[];
  setUp(() async {
    tzdata.initializeTimeZones();
    tz.setLocalLocation(tz.getLocation('America/Chicago'));
    permission = true;
    exactAccess = false;
    pending = [];
    calls.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          calls.add(call);
          if (call.method == 'canScheduleExactNotifications') {
            return exactAccess;
          }
          if (call.method == 'pendingNotificationRequests') return pending;
          if (call.method == 'initialize' ||
              call.method == 'areNotificationsEnabled') {
            return permission;
          }
          return null;
        });
    await NotificationScheduler().init(requestPermissions: false);
    calls.clear();
  });
  test('cadence uses exact alarms only when Android allows them', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    final scheduler = NotificationScheduler();
    for (final allowed in [false, true]) {
      exactAccess = allowed;
      await scheduler.init();
      calls.clear();
      final result = await scheduler.scheduleCadenceAt(
        id: 'habit-test',
        title: 'Test habit',
        body: 'Habit reminder',
        cadence: HabitCadence.daily,
        firstAt: DateTime(2099, 6, 1, 20),
        accountScope: 'owner-a',
      );
      expect(result, NotificationScheduleResult.scheduled);
      final call = calls.singleWhere((call) => call.method == 'zonedSchedule');
      final args = call.arguments as Map<Object?, Object?>;
      final platform = args['platformSpecifics'] as Map<Object?, Object?>;
      expect(
        platform['scheduleMode'],
        allowed ? 'exactAllowWhileIdle' : 'inexactAllowWhileIdle',
      );
    }
  });

  test(
    'pending cadence metadata requires known cadence and a consistent local boundary',
    () async {
      String payload(
        Object? cadence,
        Object? first, {
        String owner = 'owner-a',
      }) => jsonEncode({
        'v': 1,
        'accountScope': owner,
        'notificationId': 'habit_reminder_daily',
        'dailyHour': 20,
        'dailyMinute': 0,
        'cadence': cadence,
        'firstScheduledLocal': first,
      });
      final values = [
        payload('daily', '2026-10-13T20:00:00.000'),
        payload('weekly', '2026-10-12T20:00:00.000'),
        payload('monthly', '2026-11-01T20:00:00.000'),
        payload('unknown', '2026-10-13T20:00:00.000'),
        payload('weekly', '2026-10-13T20:00:30.000'),
        payload('monthly', '2026-11-02T20:05:00.000'),
        payload('daily', '2026-10-13T20:00:00.000Z'),
        payload('daily', '2026-02-31T20:00:00.000'),
        payload('daily', '2026-10-13T19:00:00.000'),
        jsonEncode({
          'v': 1,
          'accountScope': 'owner-a',
          'notificationId': 'habit_reminder_daily',
          'dailyHour': 20,
          'dailyMinute': 0,
          'cadence': 'daily',
        }),
        jsonEncode({
          'v': 1,
          'accountScope': 'owner-a',
          'notificationId': 'habit_reminder_daily',
          'dailyHour': 20,
          'dailyMinute': 0,
          'firstScheduledLocal': '2026-10-13T20:00:00.000',
        }),
        NotificationScheduler.accountPayload(
          'owner-a',
          'daily_planning_reminder',
          dailyHour: 20,
          dailyMinute: 0,
        ),
        payload('daily', '2026-10-13T20:00:00.000', owner: 'owner-b'),
      ];
      pending = [
        for (var i = 0; i < values.length; i++)
          {
            'id': i,
            'title': 'Reminder',
            'body': 'Rhythm',
            'payload': values[i],
          },
      ];
      final rows = await NotificationScheduler().pendingForAccount('owner-a');
      expect(rows, hasLength(12));
      expect(rows.take(3).map((row) => row.cadence), HabitCadence.values);
      expect(
        rows.take(3).every((row) => row.firstScheduledLocal != null),
        isTrue,
      );
      expect(
        rows
            .skip(3)
            .every(
              (row) => row.cadence == null && row.firstScheduledLocal == null,
            ),
        isTrue,
      );
      expect(rows.every((row) => row.hour == 20 && row.minute == 0), isTrue);
      expect(
        rows.take(3).every((row) => !row.cadenceMetadataMalformed),
        isTrue,
      );
      expect(
        rows.skip(3).take(8).every((row) => row.cadenceMetadataMalformed),
        isTrue,
      );
      expect(rows.last.cadenceMetadataMalformed, isFalse);
      expect(calls.any((call) => call.method == 'zonedSchedule'), isFalse);
    },
  );
  test(
    'pending weekly and monthly cadences keep their chosen weekday and day',
    () async {
      String payload(String cadence, String first) => jsonEncode({
        'v': 1,
        'accountScope': 'owner-a',
        'notificationId': 'habit_reminder_habit-1',
        'dailyHour': 7,
        'dailyMinute': 0,
        'cadence': cadence,
        'firstScheduledLocal': first,
      });
      final values = [
        // A Wednesday.
        payload('weekly', '2026-10-14T07:00:00.000'),
        // The 15th.
        payload('monthly', '2026-11-15T07:00:00.000'),
        // "Last day" in a 30-day month and in a 31-day month.
        payload('monthly', '2026-11-30T07:00:00.000'),
        payload('monthly', '2026-12-31T07:00:00.000'),
      ];
      pending = [
        for (var i = 0; i < values.length; i++)
          {
            'id': i,
            'title': 'Reminder',
            'body': 'Rhythm',
            'payload': values[i],
          },
      ];
      final rows = await NotificationScheduler().pendingForAccount('owner-a');
      expect(rows, hasLength(4));
      expect(rows.every((row) => !row.cadenceMetadataMalformed), isTrue);
      expect(rows.map((row) => row.cadence), [
        HabitCadence.weekly,
        HabitCadence.monthly,
        HabitCadence.monthly,
        HabitCadence.monthly,
      ]);
      expect(rows.map((row) => row.firstScheduledLocal), [
        DateTime(2026, 10, 14, 7),
        DateTime(2026, 11, 15, 7),
        DateTime(2026, 11, 30, 7),
        DateTime(2026, 12, 31, 7),
      ]);
    },
  );
  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });
  test(
    'unsupported platform rejects cadence without a daily fallback',
    () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      expect(
        await NotificationScheduler().scheduleCadenceAt(
          id: 'habit',
          title: 'Habit',
          body: 'Rhythm',
          cadence: HabitCadence.daily,
          firstAt: DateTime(2099),
          accountScope: 'owner-a',
        ),
        NotificationScheduleResult.unsupported,
      );
      expect(calls, isEmpty);
    },
  );
  for (final cadence in HabitCadence.values) {
    test(
      '$cadence sends explicit first date, local zone and native calendar match',
      () async {
        final firstAt = DateTime(2099, 6, 1, 20);
        expect(
          await NotificationScheduler().scheduleCadenceAt(
            id: 'habit_reminder_daily',
            title: 'Habit Reminder',
            body: 'First rhythm',
            cadence: cadence,
            firstAt: firstAt,
            accountScope: 'owner-a',
          ),
          NotificationScheduleResult.scheduled,
        );
        final args = calls.single.arguments as Map;
        expect(calls.single.method, 'zonedSchedule');
        expect(args['timeZoneName'], 'America/Chicago');
        expect(args['scheduledDateTime'], startsWith('2099-06-01T20:00:00'));
        final component = switch (cadence) {
          HabitCadence.daily => DateTimeComponents.time,
          HabitCadence.weekly => DateTimeComponents.dayOfWeekAndTime,
          HabitCadence.monthly => DateTimeComponents.dayOfMonthAndTime,
        };
        expect(args['matchDateTimeComponents'], component.index);
        final metadata = jsonDecode(args['payload'] as String) as Map;
        expect(metadata['accountScope'], 'owner-a');
        expect(metadata['notificationId'], 'habit_reminder_daily');
        expect(metadata['cadence'], cadence.name);
        expect(metadata['firstScheduledLocal'], '2099-06-01T20:00:00.000');
        expect(metadata['dailyHour'], 20);
        expect(metadata['dailyMinute'], 0);
      },
    );
  }
  test(
    'cadence replacement keeps ID stable within owner and separates other owner',
    () async {
      final scheduler = NotificationScheduler();
      Future<void> schedule(HabitCadence cadence, String scope) async {
        await scheduler.scheduleCadenceAt(
          id: 'habit_reminder_daily',
          title: 'Habit Reminder',
          body: 'Rhythm',
          cadence: cadence,
          firstAt: DateTime(2099, 6, 1, 20),
          accountScope: scope,
        );
      }

      await schedule(HabitCadence.daily, 'owner-a');
      await schedule(HabitCadence.monthly, 'owner-a');
      await schedule(HabitCadence.weekly, 'owner-b');
      final ids = calls.map((call) => (call.arguments as Map)['id']).toList();
      expect(ids[1], ids[0]);
      expect(ids[2], isNot(ids[0]));
    },
  );
  test(
    'permission denied and past first date never reach native registration',
    () async {
      final scheduler = NotificationScheduler();
      expect(
        await scheduler.scheduleCadenceAt(
          id: 'habit',
          title: 'Habit',
          body: 'Rhythm',
          cadence: HabitCadence.daily,
          firstAt: DateTime(2000),
          accountScope: 'owner-a',
        ),
        NotificationScheduleResult.failed,
      );
      expect(calls, isEmpty);
      permission = false;
      await scheduler.init(requestPermissions: false);
      calls.clear();
      expect(
        await scheduler.scheduleCadenceAt(
          id: 'habit',
          title: 'Habit',
          body: 'Rhythm',
          cadence: HabitCadence.monthly,
          firstAt: DateTime(2099),
          accountScope: 'owner-a',
        ),
        NotificationScheduleResult.permissionDenied,
      );
      expect(calls, isEmpty);
    },
  );
}
