import 'dart:async';
import 'dart:convert';

import 'package:fantastic_guacamole/core/debug/logger.dart';
import 'package:fantastic_guacamole/core/debug/runtime_diagnostics.dart';
import 'package:fantastic_guacamole/domain/entities/notification_entity.dart';
import 'package:fantastic_guacamole/domain/entities/habit_entity.dart';
import 'package:fantastic_guacamole/domain/ports/notification_scheduler_port.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;

class NotificationScheduler implements NotificationSchedulerPort {
  factory NotificationScheduler() => _instance;

  NotificationScheduler._() : _plugin = FlutterLocalNotificationsPlugin();

  static final NotificationScheduler _instance = NotificationScheduler._();

  final FlutterLocalNotificationsPlugin _plugin;
  bool _initialized = false;
  Completer<void> _initializedOnce = Completer<void>();
  bool _launchPayloadClaimed = false;

  /// When this process first asked for its launch payload (about when the
  /// app started); a held payload is measured from here.
  DateTime? _launchAskedAt;

  /// How late after launch a held cold-start tap is still honoured. Waiting
  /// for sign-in or a slow account restore fits well inside this; later, the
  /// person is already doing something else and must not be moved.
  static const Duration heldLaunchPayloadMaxAge = Duration(minutes: 2);

  /// The clock for [heldLaunchPayloadMaxAge].
  @visibleForTesting
  static DateTime Function() launchClock = DateTime.now;

  /// The claimed launch payload waiting until the app can route it (the
  /// account it belongs to is ready), or null. Held for the process and
  /// observable, so whichever shell is mounted when it arrives routes it,
  /// even when the shell that claimed it is gone.
  static final ValueNotifier<String?> heldLaunchPayloadListenable =
      _PayloadNotifier();

  /// Whether anything still listens for taps or held launches, so tests can
  /// check that a closed shell let go of both.
  @visibleForTesting
  static bool get debugHasPayloadListeners =>
      (tappedPayloadListenable as _PayloadNotifier).listening ||
      (heldLaunchPayloadListenable as _PayloadNotifier).listening;

  /// Test isolation only. Release builds cannot rearm a consumed launch.
  @visibleForTesting
  void resetLaunchConsumptionForTesting() {
    assert(() {
      _launchPayloadClaimed = false;
      _launchAskedAt = null;
      heldLaunchPayloadListenable.value = null;
      return true;
    }());
  }

  /// Test isolation only: as if [init] had not run yet in this process.
  @visibleForTesting
  void resetInitializationForTesting() {
    assert(() {
      _initialized = false;
      _initializedOnce = Completer<void>();
      return true;
    }());
  }

  void holdLaunchPayload(String payload) =>
      heldLaunchPayloadListenable.value = payload;

  bool get hasHeldLaunchPayload => heldLaunchPayloadListenable.value != null;

  /// The held launch payload, handed out once; null, and dropped, once
  /// [heldLaunchPayloadMaxAge] has passed since launch.
  String? takeHeldLaunchPayload() {
    final String? payload = heldLaunchPayloadListenable.value;
    if (payload == null) return null;
    heldLaunchPayloadListenable.value = null;
    final DateTime? askedAt = _launchAskedAt;
    if (askedAt != null &&
        launchClock().difference(askedAt) > heldLaunchPayloadMaxAge) {
      Logger.log('Notifications', 'Dropped a cold-start tap held too long.');
      return null;
    }
    return payload;
  }

  /// Whether [init] has set up the plugin in this process. Until then
  /// nothing can be registered, and the next full reconcile (which runs
  /// [init] itself) brings reminders in line.
  bool get isInitialized => _initialized;

  bool _permissionGranted = true;
  static final ValueNotifier<bool?> permissionGrantedListenable =
      ValueNotifier<bool?>(null);

  /// The payload of the most recently tapped notification.
  ///
  /// Set both for a tap while the app is running and for a cold launch from a
  /// notification (see [consumeLaunchPayload]). Previously no response handler
  /// was registered at all, so tapping a reminder did nothing beyond opening
  /// the app and a launch-from-notification was indistinguishable from a
  /// normal launch.
  static final ValueNotifier<String?> tappedPayloadListenable =
      _PayloadNotifier();

  ValueListenable<bool?> get permissionStatusListenable =>
      permissionGrantedListenable;

  @override
  void clearTappedPayload() {
    tappedPayloadListenable.value = null;
  }

  /// Read actual registered reminders for this account, without rescheduling.
  Future<
    List<
      ({
        String id,
        String title,
        String body,
        int? hour,
        int? minute,
        HabitCadence? cadence,
        DateTime? firstScheduledLocal,
        bool cadenceMetadataMalformed,
      })
    >
  >
  pendingForAccount(String accountScope) async {
    if (!await init(requestPermissions: false)) return const [];
    final pending = await _plugin.pendingNotificationRequests();
    final result =
        <
          ({
            String id,
            String title,
            String body,
            int? hour,
            int? minute,
            HabitCadence? cadence,
            DateTime? firstScheduledLocal,
            bool cadenceMetadataMalformed,
          })
        >[];
    for (final request in pending) {
      final payload = request.payload ?? '';
      final scoped = parseAccountPayload(payload);
      if (scoped == null || scoped.accountScope != accountScope) continue;
      final metadata = jsonDecode(payload) as Map;
      final hour = metadata['dailyHour'];
      final minute = metadata['dailyMinute'];
      final hasTime =
          hour is int &&
          minute is int &&
          hour >= 0 &&
          hour <= 23 &&
          minute >= 0 &&
          minute <= 59;
      final cadenceRaw = metadata['cadence'];
      final cadence = HabitCadence.values
          .where((value) => value.name == cadenceRaw)
          .firstOrNull;
      final firstRaw = metadata['firstScheduledLocal'];
      final first = firstRaw is String ? DateTime.tryParse(firstRaw) : null;
      final validCadence =
          cadence != null &&
          hasTime &&
          first != null &&
          !first.isUtc &&
          first.toIso8601String() == firstRaw &&
          first.hour == hour &&
          first.minute == minute &&
          first.second == 0 &&
          first.millisecond == 0 &&
          first.microsecond == 0;
      result.add((
        id: scoped.notificationId,
        title: request.title ?? '',
        body: request.body ?? '',
        hour: hasTime ? hour : null,
        minute: hasTime ? minute : null,
        cadence: validCadence ? cadence : null,
        firstScheduledLocal: validCadence ? first : null,
        cadenceMetadataMalformed:
            (metadata.containsKey('cadence') ||
                metadata.containsKey('firstScheduledLocal')) &&
            !validCadence,
      ));
    }
    return result;
  }

  /// Payload the app was launched with, if it was launched by a notification
  /// tap. Queries the retained native launch intent at most once per process,
  /// including ordinary launches and failed reads, so remounts cannot replay it.
  /// Foreground notification callbacks remain independent.
  ///
  /// Startup does not wait for [init], so a shell can ask first: the read then
  /// waits for [init] instead of dropping a cold-start tap.
  Future<String?> consumeLaunchPayload() async {
    _launchAskedAt ??= launchClock();
    if (_launchPayloadClaimed) return null;
    if (!_initialized) {
      await _initializedOnce.future;
      if (_launchPayloadClaimed) return null;
    }
    // Android retains the Activity intent. Claim before awaiting so concurrent
    // shell mounts cannot replay it. Real foreground taps use the listener.
    _launchPayloadClaimed = true;
    try {
      final NotificationAppLaunchDetails? details = await _plugin
          .getNotificationAppLaunchDetails();
      if (details == null || !details.didNotificationLaunchApp) {
        return null;
      }
      final String? payload = details.notificationResponse?.payload;
      if (payload == null || payload.isEmpty) {
        return null;
      }
      return payload;
    } on Object catch (error) {
      Logger.warn('Failed to read notification launch details: $error');
      return null;
    }
  }

  static void _handleNotificationResponse(NotificationResponse response) {
    final String? payload = response.payload;
    Logger.log(
      'Notifications',
      payload == null || payload.isEmpty
          ? 'Notification tapped without a route payload.'
          : 'Notification tapped; route payload withheld from diagnostics.',
    );
    RuntimeDiagnostics.record('Notification tapped.');
    if (payload != null && payload.isNotEmpty) {
      tappedPayloadListenable.value = payload;
    }
  }

  static const _channel = AndroidNotificationChannel(
    'chronospark_channel',
    'Axiomara',
    description: 'Axiomara reminders and alerts',
    importance: Importance.high,
  );

  static const _notifDetails = NotificationDetails(
    android: AndroidNotificationDetails(
      'chronospark_channel',
      'Axiomara',
      channelDescription: 'Axiomara reminders and alerts',
      importance: Importance.high,
      priority: Priority.high,
      icon: '@mipmap/ic_launcher',
      visibility: NotificationVisibility.private,
    ),
  );

  // Null until Android reports its special-access status (or off Android).
  static final ValueNotifier<bool?> exactHabitAlarmAccess =
      ValueNotifier<bool?>(null);

  static Future<void> requestExactHabitAlarmAccess() async {
    final android = _instance._plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    if (android == null) return;
    await android.requestExactAlarmsPermission();
    exactHabitAlarmAccess.value = await android.canScheduleExactNotifications();
  }

  Future<bool> init({bool requestPermissions = false}) async {
    const android = AndroidInitializationSettings('@mipmap/ic_launcher');
    const darwin = DarwinInitializationSettings(
      requestAlertPermission: false,
      requestBadgePermission: false,
      requestSoundPermission: false,
    );
    const settings = InitializationSettings(
      android: android,
      iOS: darwin,
      macOS: darwin,
    );
    await _plugin.initialize(
      settings: settings,
      onDidReceiveNotificationResponse: _handleNotificationResponse,
    );
    _initialized = true;
    if (!_initializedOnce.isCompleted) _initializedOnce.complete();

    final AndroidFlutterLocalNotificationsPlugin? androidPlugin = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    final IOSFlutterLocalNotificationsPlugin? iosPlugin = _plugin
        .resolvePlatformSpecificImplementation<
          IOSFlutterLocalNotificationsPlugin
        >();
    final MacOSFlutterLocalNotificationsPlugin? macosPlugin = _plugin
        .resolvePlatformSpecificImplementation<
          MacOSFlutterLocalNotificationsPlugin
        >();

    await androidPlugin?.createNotificationChannel(_channel);
    exactHabitAlarmAccess.value = await androidPlugin
        ?.canScheduleExactNotifications();

    if (!requestPermissions) {
      // Query the platform we are actually on. This previously read
      // `androidPlugin?.areNotificationsEnabled() ?? false`, so on iOS/macOS —
      // where androidPlugin is null — it always resolved to false and every
      // later schedule() call silently skipped. Goal, habit and daily-planning
      // reminders never scheduled on iOS as a result.
      if (androidPlugin != null) {
        _permissionGranted =
            await androidPlugin.areNotificationsEnabled() ?? false;
      } else if (iosPlugin != null) {
        _permissionGranted =
            (await iosPlugin.checkPermissions())?.isAlertEnabled ?? false;
      } else if (macosPlugin != null) {
        _permissionGranted =
            (await macosPlugin.checkPermissions())?.isAlertEnabled ?? false;
      } else {
        // No supported local-notification implementation on this platform
        // (desktop/web). Nothing to schedule against.
        _permissionGranted = false;
      }
      permissionGrantedListenable.value = _permissionGranted;
      return _permissionGranted;
    }

    bool granted = true;
    final bool? androidGranted = await androidPlugin
        ?.requestNotificationsPermission();
    if (androidGranted != null) {
      granted = granted && androidGranted;
    }

    final bool? iosGranted = await iosPlugin?.requestPermissions(
      alert: true,
      badge: true,
      sound: true,
    );
    if (iosGranted != null) {
      granted = granted && iosGranted;
    }

    final bool? macosGranted = await macosPlugin?.requestPermissions(
      alert: true,
      badge: true,
      sound: true,
    );
    if (macosGranted != null) {
      granted = granted && macosGranted;
    }

    _permissionGranted = granted;
    permissionGrantedListenable.value = _permissionGranted;
    if (_permissionGranted) {
      Logger.log('Notifications', 'Notification permission granted.');
      RuntimeDiagnostics.record('Notification permission granted.');
    } else {
      Logger.warn('Notification permission denied; schedules will be skipped.');
      RuntimeDiagnostics.record(
        'Notification permission denied; schedules will be skipped.',
      );
    }
    return _permissionGranted;
  }

  @override
  Future<bool> requestPermissions() => init(requestPermissions: true);

  @override
  Future<List<String>> pendingIdsForAccount(String accountScope) async {
    final pending = await pendingForAccount(accountScope);
    return pending.map((item) => item.id).toList(growable: false);
  }

  @override
  Future<NotificationScheduleResult> schedule(
    NotificationEntity notification, {
    String? accountScope,
  }) async {
    if (!notification.isEnabled) {
      // In-app-only entries (task completion/skip feedback and similar
      // transient toasts) are persisted for the in-app notification list but
      // must never reach the OS. Without this guard every task interaction
      // posted a real system notification one second later.
      return NotificationScheduleResult.unsupported;
    }
    if (!_initialized) {
      Logger.warn(
        'Skipped schedule because notification scheduler is not initialized.',
      );
      RuntimeDiagnostics.record(
        'Skipped notification schedule because scheduler is not initialized.',
      );
      return NotificationScheduleResult.unsupported;
    }
    if (!_permissionGranted) {
      Logger.log(
        'Notifications',
        'Skipped schedule because permission is not granted.',
      );
      RuntimeDiagnostics.record(
        'Skipped notification schedule because permission is not granted.',
      );
      return NotificationScheduleResult.permissionDenied;
    }
    final scheduledTz = tz.TZDateTime.from(notification.scheduledAt, tz.local);
    if (scheduledTz.isBefore(tz.TZDateTime.now(tz.local))) {
      Logger.log('Notifications', 'Skipped schedule for past time.');
      RuntimeDiagnostics.record('Skipped notification schedule for past time.');
      return NotificationScheduleResult.failed;
    }
    await _plugin.zonedSchedule(
      id: _notificationId(_platformKey(notification.id, accountScope)),
      title: notification.title,
      body: notification.message,
      scheduledDate: scheduledTz,
      notificationDetails: _notifDetails,
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      // Carry the domain id so a tap can be routed back to what it refers to.
      payload: accountScope == null
          ? notification.id
          : accountPayload(accountScope, notification.id),
    );
    return NotificationScheduleResult.scheduled;
  }

  /// The actual first-date calculation used by daily reminder registration.
  @visibleForTesting
  static tz.TZDateTime nextDailyScheduledTime({
    required tz.TZDateTime now,
    required tz.Location location,
    required int hour,
    required int minute,
  }) {
    final localNow = tz.TZDateTime.from(now, location);
    var scheduled = tz.TZDateTime(
      location,
      localNow.year,
      localNow.month,
      localNow.day,
      hour,
      minute,
    );
    if (scheduled.isBefore(now)) {
      scheduled = tz.TZDateTime(
        location,
        localNow.year,
        localNow.month,
        localNow.day + 1,
        hour,
        minute,
      );
    }
    return scheduled;
  }

  @override
  Future<NotificationScheduleResult> scheduleDailyAt({
    required String id,
    required String title,
    required String body,
    required int hour,
    required int minute,
    String? accountScope,
  }) async {
    if (!_initialized) {
      Logger.warn(
        'Skipped daily schedule "$id" because the scheduler is not '
        'initialized.',
      );
      RuntimeDiagnostics.record(
        'Skipped daily notification schedule: scheduler not initialized.',
      );
      return NotificationScheduleResult.unsupported;
    }
    if (!_permissionGranted) {
      Logger.log(
        'Notifications',
        'Skipped daily schedule "$id" because permission is not granted.',
      );
      RuntimeDiagnostics.record(
        'Skipped daily notification schedule: permission not granted.',
      );
      return NotificationScheduleResult.permissionDenied;
    }
    final scheduled = nextDailyScheduledTime(
      now: tz.TZDateTime.now(tz.local),
      location: tz.local,
      hour: hour,
      minute: minute,
    );
    await _plugin.zonedSchedule(
      id: _notificationId(_platformKey(id, accountScope)),
      title: title,
      body: body,
      scheduledDate: scheduled,
      notificationDetails: _notifDetails,
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      matchDateTimeComponents: DateTimeComponents.time,
      payload: accountScope == null
          ? id
          : accountPayload(
              accountScope,
              id,
              dailyHour: hour,
              dailyMinute: minute,
            ),
    );
    return NotificationScheduleResult.scheduled;
  }

  @override
  Future<NotificationScheduleResult> scheduleCadenceAt({
    required String id,
    required String title,
    required String body,
    required HabitCadence cadence,
    required DateTime firstAt,
    String? accountScope,
  }) async {
    // The bundled Android adapter preserves the explicit first-date lower
    // bound. Other adapters' repeating calendar triggers drop it, so they
    // cannot safely suppress a completed current period.
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
      Logger.warn('Rhythm cadence reminders are unsupported on this platform.');
      return NotificationScheduleResult.unsupported;
    }
    if (!_initialized) return NotificationScheduleResult.unsupported;
    if (!_permissionGranted) return NotificationScheduleResult.permissionDenied;
    final local = firstAt.toLocal();
    final scheduled = tz.TZDateTime(
      tz.local,
      local.year,
      local.month,
      local.day,
      local.hour,
      local.minute,
    );
    if (!scheduled.isAfter(tz.TZDateTime.now(tz.local))) {
      return NotificationScheduleResult.failed;
    }
    final match = switch (cadence) {
      HabitCadence.daily => DateTimeComponents.time,
      HabitCadence.weekly => DateTimeComponents.dayOfWeekAndTime,
      HabitCadence.monthly => DateTimeComponents.dayOfMonthAndTime,
    };
    final payload = accountScope == null
        ? id
        : jsonEncode(<String, dynamic>{
            ...jsonDecode(
                  accountPayload(
                    accountScope,
                    id,
                    dailyHour: local.hour,
                    dailyMinute: local.minute,
                  ),
                )
                as Map<String, dynamic>,
            'cadence': cadence.name,
            'firstScheduledLocal': local.toIso8601String(),
          });
    Future<void> scheduleWithMode(AndroidScheduleMode mode) =>
        _plugin.zonedSchedule(
          id: _notificationId(_platformKey(id, accountScope)),
          title: title,
          body: body,
          scheduledDate: scheduled,
          notificationDetails: _notifDetails,
          androidScheduleMode: mode,
          matchDateTimeComponents: match,
          payload: payload,
        );

    if (exactHabitAlarmAccess.value == true) {
      try {
        await scheduleWithMode(AndroidScheduleMode.exactAllowWhileIdle);
        return NotificationScheduleResult.scheduled;
      } on PlatformException catch (error) {
        if (error.code != 'exact_alarms_not_permitted') rethrow;
        exactHabitAlarmAccess.value = false;
      }
    }
    await scheduleWithMode(AndroidScheduleMode.inexactAllowWhileIdle);
    return NotificationScheduleResult.scheduled;
  }

  @override
  Future<bool> cancel(String id, {String? accountScope}) async {
    // OS reminders survive process restarts. Cancellation must also work when
    // optional notification startup was skipped or failed, and needs neither
    // notification permission nor scheduling initialization.
    await _plugin.cancel(id: _notificationId(_platformKey(id, accountScope)));
    return true;
  }

  @override
  Future<bool> cancelAll() async {
    await _plugin.cancelAll();
    return true;
  }

  static int _notificationId(String value) {
    int hash = 0x811c9dc5;
    for (final int codeUnit in value.codeUnits) {
      hash ^= codeUnit;
      hash = (hash * 0x01000193) & 0x7fffffff;
    }
    return hash;
  }

  static String _platformKey(String id, String? accountScope) {
    return accountScope == null ? id : '$accountScope:$id';
  }

  static String accountPayload(
    String accountScope,
    String notificationId, {
    int? dailyHour,
    int? dailyMinute,
  }) {
    return jsonEncode(<String, Object>{
      'v': 1,
      'accountScope': accountScope,
      'notificationId': notificationId,
      if (dailyHour != null && dailyMinute != null) 'dailyHour': dailyHour,
      if (dailyHour != null && dailyMinute != null) 'dailyMinute': dailyMinute,
    });
  }

  static ({String accountScope, String notificationId})? parseAccountPayload(
    String payload,
  ) {
    try {
      final Object? decoded = jsonDecode(payload);
      if (decoded is! Map) return null;
      if (decoded['v'] != 1) return null;
      final String accountScope = decoded['accountScope']?.toString() ?? '';
      final String notificationId = decoded['notificationId']?.toString() ?? '';
      if (accountScope.isEmpty || notificationId.isEmpty) return null;
      return (accountScope: accountScope, notificationId: notificationId);
    } on FormatException {
      return null;
    }
  }
}

/// A payload notifier that can say whether anything still listens.
class _PayloadNotifier extends ValueNotifier<String?> {
  _PayloadNotifier() : super(null);

  bool get listening => hasListeners;
}
