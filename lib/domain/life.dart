import '../core/format.dart';
import '../data/models.dart';
import 'schedule.dart';

/// حياتك خارج الدوام: مواعيد ومناسبات ومهام وعطلات، مدمجة مع جدول المناوبات.

enum EventKind {
  appointment('موعد', 0xFF3D8BFF),
  family('مناسبة عائلية', 0xFFEC6A9C),
  task('مهمة', 0xFF34D399),
  vacation('عطلة', 0xFFF5A623),
  free('وقت حر', 0xFF8B7CF6);

  final String label;
  final int color;
  const EventKind(this.label, this.color);
}

class PersonalEvent {
  final String id;
  final String title;
  final EventKind kind;
  final DateTime start;
  final DateTime end;
  final bool allDay;
  final bool done; // للمهام
  final int remindBefore; // دقائق قبل الموعد، 0 = بدون تذكير
  const PersonalEvent({
    required this.id,
    required this.title,
    required this.kind,
    required this.start,
    required this.end,
    this.allDay = false,
    this.done = false,
    this.remindBefore = 60,
  });

  PersonalEvent copyWith({String? title, EventKind? kind, DateTime? start, DateTime? end, bool? allDay, bool? done, int? remindBefore}) =>
      PersonalEvent(
        id: id,
        title: title ?? this.title,
        kind: kind ?? this.kind,
        start: start ?? this.start,
        end: end ?? this.end,
        allDay: allDay ?? this.allDay,
        done: done ?? this.done,
        remindBefore: remindBefore ?? this.remindBefore,
      );

  /// الفترة الفعلية: يوم كامل = من بداية أول يوم إلى نهاية آخر يوم.
  DateTime get spanStart => allDay ? dateOnly(start) : start;
  DateTime get spanEnd => allDay ? dateOnly(end).add(const Duration(days: 1)) : end;

  bool coversDay(DateTime day) {
    final d = dateOnly(day);
    return spanStart.isBefore(d.add(const Duration(days: 1))) && spanEnd.isAfter(d);
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        't': title,
        'k': kind.name,
        's': start.millisecondsSinceEpoch,
        'e': end.millisecondsSinceEpoch,
        'a': allDay,
        'd': done,
        'r': remindBefore,
      };
  factory PersonalEvent.fromJson(Map<String, dynamic> j) => PersonalEvent(
        id: j['id'] as String,
        title: j['t'] as String? ?? '',
        kind: EventKind.values.asNameMap()[j['k']] ?? EventKind.appointment,
        start: DateTime.fromMillisecondsSinceEpoch((j['s'] as num).toInt()),
        end: DateTime.fromMillisecondsSinceEpoch((j['e'] as num).toInt()),
        allDay: j['a'] as bool? ?? false,
        done: j['d'] as bool? ?? false,
        remindBefore: (j['r'] as num? ?? 60).toInt(),
      );
}

class LifeState {
  final List<PersonalEvent> events;
  const LifeState({this.events = const []});
  Map<String, dynamic> toJson() => {'e': events.map((e) => e.toJson()).toList()};
  factory LifeState.fromJson(Map<String, dynamic> j) =>
      LifeState(events: (j['e'] as List? ?? []).map((e) => PersonalEvent.fromJson(e as Map<String, dynamic>)).toList());
}

/// المناوبات التي تتقاطع مع فترة (تشمل مناوبة اليوم السابق الممتدة).
List<ShiftInstance> shiftsBetween(WorkPattern p, DateTime from, DateTime to) {
  final out = <ShiftInstance>[];
  for (var d = dateOnly(from).subtract(const Duration(days: 1)); d.isBefore(to); d = d.add(const Duration(days: 1))) {
    final s = instanceOn(p, d);
    if (s != null && s.start.isBefore(to) && s.end.isAfter(from)) out.add(s);
  }
  return out;
}

class EventConflict {
  final PersonalEvent event;
  final ShiftInstance shift;
  const EventConflict(this.event, this.shift);
}

/// تعارض موعد شخصي مع الدوام. العطلات والأيام الكاملة تتعارض مع أي مناوبة في أيامها،
/// والمهام المنجزة لا تُحسب. [isOff] يستثني الأيام التي عليها إجازة مسجلة.
List<EventConflict> conflicts(WorkPattern p, List<PersonalEvent> events, DateTime from,
    {int days = 30, bool Function(DateTime day)? isOff}) {
  final to = dateOnly(from).add(Duration(days: days));
  final out = <EventConflict>[];
  for (final e in events) {
    // المهام والوقت الحر ليست التزامًا بوقت محدد فلا تُعد تعارضًا
    if (e.done || e.kind == EventKind.free || e.kind == EventKind.task) continue;
    if (!e.spanEnd.isAfter(from) || !e.spanStart.isBefore(to)) continue;
    for (final s in shiftsBetween(p, e.spanStart, e.spanEnd)) {
      if (isOff?.call(s.day) ?? false) continue;
      out.add(EventConflict(e, s));
      break;
    }
  }
  out.sort((a, b) => a.event.spanStart.compareTo(b.event.spanStart));
  return out;
}

class FreeSlot {
  final DateTime start;
  final DateTime end;
  const FreeSlot(this.start, this.end);
  Duration get length => end.difference(start);
}

/// أوقات مقترحة للأنشطة الشخصية: داخل ساعات اليقظة، بعيدًا عن المناوبات بهامش [buffer]
/// (للاستعداد والطريق والراحة بعد الدوام)، وبدون تعارض مع المواعيد المسجلة.
List<FreeSlot> freeSlots(
  WorkPattern p,
  List<PersonalEvent> events,
  DateTime now, {
  int days = 7,
  Duration minLength = const Duration(hours: 2),
  Duration buffer = const Duration(hours: 1),
  int wakeHour = 9,
  int sleepHour = 22,
}) {
  final out = <FreeSlot>[];
  final today = dateOnly(now);
  for (var i = 0; i < days; i++) {
    final d = today.add(Duration(days: i));
    var start = d.add(Duration(hours: wakeHour));
    final end = d.add(Duration(hours: sleepHour));
    if (start.isBefore(now)) start = now;
    if (!start.isBefore(end)) continue;
    // الفترات المشغولة
    final busy = <(DateTime, DateTime)>[
      for (final s in shiftsBetween(p, d.subtract(const Duration(hours: 12)), end.add(const Duration(hours: 12))))
        (s.start.subtract(buffer), s.end.add(buffer)),
      for (final e in events)
        if (!e.done && e.kind != EventKind.free && e.spanStart.isBefore(end) && e.spanEnd.isAfter(start)) (e.spanStart, e.spanEnd),
    ]..sort((a, b) => a.$1.compareTo(b.$1));
    var cursor = start;
    for (final (bs, be) in busy) {
      if (be.isBefore(cursor) || be == cursor) continue;
      if (bs.isAfter(cursor)) {
        final slotEnd = bs.isBefore(end) ? bs : end;
        if (slotEnd.difference(cursor) >= minLength) out.add(FreeSlot(cursor, slotEnd));
      }
      if (be.isAfter(cursor)) cursor = be;
      if (!cursor.isBefore(end)) break;
    }
    if (cursor.isBefore(end) && end.difference(cursor) >= minLength) out.add(FreeSlot(cursor, end));
  }
  return out;
}
