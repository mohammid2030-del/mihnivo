import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../core/format.dart';
import '../data/models.dart';
import '../domain/prayer.dart';
import '../domain/live.dart';
import '../domain/goals.dart';
import '../domain/life.dart';
import '../domain/ready.dart';
import '../domain/schedule.dart';
import '../state/providers.dart';
import 'events_service.dart';

/// إشعارات محلية بالكامل: تُجدول على الجهاز بدون أي خادم.
class NotificationService {
  NotificationService._();
  static final instance = NotificationService._();

  final _plugin = FlutterLocalNotificationsPlugin();
  bool _ready = false;

  Future<void> init() async {
    if (_ready) return;
    tzdata.initializeTimeZones();
    // نجدول بلحظات زمنية مطلقة، فالمنطقة الزمنية هنا لا تغيّر وقت الإشعار.
    tz.setLocalLocation(tz.UTC);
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

  static const liveId = 9000;

  /// إشعار فوري (مثل تغيّر موعد فعالية تتابعها). المعرّفات 9100 فما فوق.
  Future<void> showNow(int id, String title, String body) async {
    await init();
    await _plugin.show(id, title, body, _details);
  }

  /// إشعار مستمر في أندرويد أثناء الدوام، بعدّاد تنازلي يحدّثه النظام بنفسه (بدون استهلاك بطارية من التطبيق).
  Future<void> showLive({required DateTime end, required String title, required String body}) async {
    await init();
    await _plugin.show(
      liveId,
      title,
      body,
      NotificationDetails(
        android: AndroidNotificationDetails(
          'mihnivo_live',
          'الدوام المباشر',
          channelDescription: 'عدّاد الدوام أثناء العمل',
          importance: Importance.low,
          priority: Priority.low,
          ongoing: true,
          autoCancel: false,
          onlyAlertOnce: true,
          showWhen: true,
          usesChronometer: true,
          chronometerCountDown: true,
          when: end.millisecondsSinceEpoch,
          category: AndroidNotificationCategory.status,
        ),
        iOS: const DarwinNotificationDetails(presentAlert: false, presentSound: false),
      ),
    );
  }

  Future<void> cancelAll() async {
    await init();
    await _plugin.cancelAll();
  }

  Future<void> cancelLive() async {
    await init();
    await _plugin.cancel(liveId);
  }

  /// يعيد جدولة إشعارات 7 أيام قادمة (لا يمس إشعار الدوام المباشر).
  Future<int> reschedule(WorkPattern pattern, Prefs prefs, ReadyConfig ready,
      {List<(DateTime, String, String)> extras = const []}) async {
    await init();
    for (final p in await _plugin.pendingNotificationRequests()) {
      if (p.id < liveId) await _plugin.cancel(p.id);
    }
    if (!prefs.notifyShift && !prefs.notifyPrayer && !ready.notify && extras.isEmpty) return 0;
    await requestPermission();

    final now = DateTime.now();
    var id = 1;
    var count = 0;
    // تذكيرات المواعيد الشخصية والأهداف (معرّفات 5000–8999)
    var xid = 5000;
    for (final (at, title, body) in extras) {
      if (xid >= liveId) break;
      await _at(xid++, at, title, body);
      count++;
    }
    if (ready.notify) {
      for (var i = 0; i < 7; i++) {
        final s = instanceOn(pattern, dateOnly(now).add(Duration(days: i)));
        if (s == null) continue;
        final plan = readyPlan(s, ready, previous: previousShift(pattern, s));
        final t = plan.times;
        await _at(id++, t[ReadyStep.sleep]!.subtract(const Duration(minutes: 30)), 'موعد نومك بعد 30 دقيقة',
            'لتنام ${hoursLabel(Duration(minutes: ready.sleep))} ساعات قبل مناوبة ${s.kind.label}');
        await _at(id++, t[ReadyStep.wake]!, 'وقت الاستيقاظ', 'دوامك ${timeLabel(s.start)} · اخرج الساعة ${timeLabel(t[ReadyStep.leave]!)}');
        await _at(id++, t[ReadyStep.leave]!, 'وقت الخروج للدوام', 'الوصول المتوقع ${timeLabel(t[ReadyStep.arrive]!)}');
        count += 3;
      }
    }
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
  final ready = await ref.watch(readyProvider.future);
  final life = await ref.watch(lifeProvider.future);
  final goals = await ref.watch(goalsProvider.future);
  EventsView? events;
  try {
    events = await ref.watch(eventsProvider.future);
  } catch (_) {}
  final pattern = profile.pattern;
  if (pattern == null) return 0;
  final now = DateTime.now();
  final extras = [...personalReminders(life, goals, now), if (events != null) ...eventReminders(events, now)]
    ..sort((a, b) => a.$1.compareTo(b.$1));
  return NotificationService.instance.reschedule(pattern, prefs, ready, extras: extras);
});

/// يُظهر الإشعار المستمر عند وجود حضور مفتوح ويُخفيه عند الانصراف (ويستعيده بعد إعادة فتح التطبيق).
final liveNotificationProvider = FutureProvider<void>((ref) async {
  final records = await ref.watch(attendanceProvider.future);
  final profile = await ref.watch(profileProvider.future);
  final salary = (await ref.watch(salaryProvider.future)).config;
  final pattern = profile.pattern;
  AttendanceRecord? open;
  for (final r in records) {
    if (r.isOpen) open = r;
  }
  if (open == null || pattern == null) {
    await NotificationService.instance.cancelLive();
    return;
  }
  final s = liveState(open, pattern, salary, DateTime.now(), records: records);
  await NotificationService.instance.showLive(
    end: s.expectedEnd.add(s.breaks),
    title: open.onBreak ? 'في استراحة · مهنيفو' : 'في الدوام · مهنيفو',
    body: s.shift == null ? 'دوام خارج الجدول' : 'مناوبة ${s.shift!.kind.label} · تنتهي ${timeLabel(s.expectedEnd.add(s.breaks))}',
  );
});

/// تذكيرات المواعيد الشخصية خلال 14 يومًا، وتذكير الأهداف قبل موعدها بأسبوع وفي يومها.
List<(DateTime, String, String)> personalReminders(LifeState life, GoalsState goals, DateTime now) {
  final out = <(DateTime, String, String)>[];
  final limit = now.add(const Duration(days: 14));
  for (final e in life.events) {
    if (e.done || e.remindBefore <= 0) continue;
    final at = e.allDay ? dateOnly(e.start).subtract(const Duration(hours: 3)) : e.start.subtract(Duration(minutes: e.remindBefore));
    if (at.isAfter(now) && at.isBefore(limit)) {
      out.add((at, e.title, e.allDay ? '${e.kind.label} غدًا · ${dayMonth(e.start)}' : '${e.kind.label} الساعة ${timeLabel(e.start)}'));
    }
  }
  for (final g in goals.goals) {
    if (g.achieved || !g.remind || g.target == null) continue;
    final day = dateOnly(g.target!);
    for (final (at, body) in [
      (day.subtract(const Duration(days: 7)).add(const Duration(hours: 10)), 'باقي أسبوع على موعد هدفك'),
      (day.add(const Duration(hours: 10)), 'اليوم موعد هدفك'),
    ]) {
      if (at.isAfter(now) && at.isBefore(now.add(const Duration(days: 60)))) out.add((at, g.title, body));
    }
  }
  out.sort((a, b) => a.$1.compareTo(b.$1));
  return out.take(60).toList();
}
