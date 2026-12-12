import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../core/format.dart';
import '../data/models.dart';
import '../domain/prayer.dart';
import '../domain/schedule.dart';
import '../state/providers.dart';

/// إشعارات محلية بالكامل: تُجدول على الجهاز بدون أي خادم.
class NotificationService {
  NotificationService._();
  static final instance = NotificationService._();

  final _plugin = FlutterLocalNotificationsPlugin();
  bool _ready = false;

  Future<void> init() async {
    if (_ready) return;
    tzdata.initializeTimeZones();
    try {
      final name = await FlutterTimezone.getLocalTimezone();
      tz.setLocalLocation(tz.getLocation(name));
    } catch (_) {
      tz.setLocalLocation(tz.getLocation('Asia/Riyadh'));
    }
    const settings = InitializationSettings(
      android: AndroidInitializationSettings('@mipmap/ic_launcher'),
      iOS: DarwinInitializationSettings(
        requestAlertPermission: false,
        requestBadgePermission: false,
        requestSoundPermission: false,
      ),
    );
    await _plugin.initialize(settings);
    _ready = true;
  }

  Future<void> requestPermission() async {
    await _plugin
        .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
        ?.requestNotificationsPermission();
    await _plugin
        .resolvePlatformSpecificImplementation<IOSFlutterLocalNotificationsPlugin>()
        ?.requestPermissions(alert: true, sound: true);
  }

  static const _details = NotificationDetails(
    android: AndroidNotificationDetails(
      'mihnivo_work',
      'تذكيرات الدوام والصلاة',
      channelDescription: 'تذكير قبل الدوام وبعده وقبل الصلاة أثناء الدوام',
      importance: Importance.high,
      priority: Priority.high,
    ),
    iOS: DarwinNotificationDetails(),
  );

  Future<void> _at(int id, DateTime when, String title, String body) async {
    if (!when.isAfter(DateTime.now())) return;
    await _plugin.zonedSchedule(
      id,
      title,
      body,
      tz.TZDateTime.from(when, tz.local),
      _details,
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      uiLocalNotificationDateInterpretation: UILocalNotificationDateInterpretation.absoluteTime,
    );
  }

  /// يعيد جدولة إشعارات 7 أيام قادمة.
  Future<int> reschedule(WorkPattern pattern, Prefs prefs) async {
    await init();
    await _plugin.cancelAll();
    if (!prefs.notifyShift && !prefs.notifyPrayer) return 0;
    await requestPermission();

    final now = DateTime.now();
    var id = 1;
    var count = 0;
    for (var i = 0; i < 7; i++) {
      final s = instanceOn(pattern, dateOnly(now).add(Duration(days: i)));
      if (s == null) continue;
      if (prefs.notifyShift) {
        await _at(id++, s.start.subtract(Duration(minutes: prefs.shiftLeadMinutes)),
            'دوامك يبدأ بعد ${prefs.shiftLeadMinutes} دقيقة',
            'مناوبة ${s.kind.label} · ${timeLabel(s.start)} – ${timeLabel(s.end)}');
        await _at(id++, s.end, 'انتهى دوامك', 'لا تنسَ تسجيل الانصراف في مهنيفو');
        count += 2;
      }
      if (prefs.notifyPrayer) {
        for (final p in prayersBetween(s.start, s.end, prefs.city)) {
          await _at(id++, p.time.subtract(const Duration(minutes: 10)),
              'صلاة ${p.prayer.label} بعد 10 دقائق', 'أثناء دوامك · ${timeLabel(p.time)}');
          count++;
        }
      }
    }
    return count;
  }
}

/// يعيد الجدولة تلقائيًا كلما تغيّر نمط الدوام أو التفضيلات.
final notificationSyncProvider = FutureProvider<int>((ref) async {
  final profile = await ref.watch(profileProvider.future);
  final prefs = await ref.watch(prefsProvider.future);
  final pattern = profile.pattern;
  if (pattern == null) return 0;
  return NotificationService.instance.reschedule(pattern, prefs);
});
