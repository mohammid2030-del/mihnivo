import 'package:flutter/material.dart';

import '../core/theme.dart';

enum ShiftKind { morning, evening, night, off, work }

extension ShiftKindX on ShiftKind {
  String get label => switch (this) {
        ShiftKind.morning => 'صباحية',
        ShiftKind.evening => 'مسائية',
        ShiftKind.night => 'ليلية',
        ShiftKind.off => 'راحة',
        ShiftKind.work => 'دوام',
      };

  Color get color => switch (this) {
        ShiftKind.morning => AppColors.blue,
        ShiftKind.evening => AppColors.amber,
        ShiftKind.night => AppColors.violet,
        ShiftKind.off => AppColors.offDay,
        ShiftKind.work => AppColors.blue,
      };

  bool get isWork => this != ShiftKind.off;
}

/// وقت بداية ونهاية بالدقائق منذ منتصف الليل.
/// إذا كانت النهاية أصغر من أو تساوي البداية فالمناوبة تتجاوز منتصف الليل.
class ShiftTimes {
  final int start;
  final int end;
  const ShiftTimes(this.start, this.end);

  bool get crossesMidnight => end <= start;
  int get lengthMinutes => crossesMidnight ? (24 * 60 - start) + end : end - start;

  Map<String, dynamic> toJson() => {'s': start, 'e': end};
  factory ShiftTimes.fromJson(Map<String, dynamic> j) =>
      ShiftTimes(j['s'] as int, j['e'] as int);
}

enum PatternType { fixed, rotating }

/// نمط الدوام: ثابت (أيام محددة في الأسبوع) أو مناوبات بدورة متكررة.
class WorkPattern {
  final PatternType type;

  /// للدوام الثابت: أيام العمل بترقيم DateTime.weekday (1 = الإثنين ... 7 = الأحد).
  final Set<int> workdays;

  /// للمناوبات: ترتيب الدورة، وتاريخ أول يوم فيها.
  final List<ShiftKind> cycle;
  final DateTime anchor;

  /// أوقات كل نوع مناوبة.
  final Map<ShiftKind, ShiftTimes> times;

  const WorkPattern({
    required this.type,
    required this.workdays,
    required this.cycle,
    required this.anchor,
    required this.times,
  });

  String get summary {
    if (type == PatternType.fixed) {
      final t = times[ShiftKind.work]!;
      return 'دوام ثابت · ${workdays.length} أيام أسبوعيًا · ${t.lengthMinutes ~/ 60} ساعات';
    }
    final work = cycle.where((k) => k.isWork).length;
    return 'مناوبات · دورة ${cycle.length} أيام ($work عمل)';
  }

  // ---------- قوالب جاهزة ----------

  static WorkPattern fixedDefault() => WorkPattern(
        type: PatternType.fixed,
        workdays: {7, 1, 2, 3, 4}, // الأحد إلى الخميس
        cycle: const [],
        anchor: DateTime(2026, 1, 1),
        times: const {ShiftKind.work: ShiftTimes(8 * 60, 16 * 60)},
      );

  /// صباح 2، مساء 2، ليل 2، راحة 2 (8 ساعات).
  static WorkPattern rotating8h(DateTime anchor) => WorkPattern(
        type: PatternType.rotating,
        workdays: const {},
        cycle: const [
          ShiftKind.morning, ShiftKind.morning,
          ShiftKind.evening, ShiftKind.evening,
          ShiftKind.night, ShiftKind.night,
          ShiftKind.off, ShiftKind.off,
        ],
        anchor: anchor,
        times: const {
          ShiftKind.morning: ShiftTimes(7 * 60, 15 * 60),
          ShiftKind.evening: ShiftTimes(15 * 60, 23 * 60),
          ShiftKind.night: ShiftTimes(23 * 60, 7 * 60),
        },
      );

  /// نهار 2، ليل 2، راحة 4 (12 ساعة).
  static WorkPattern rotating12h(DateTime anchor) => WorkPattern(
        type: PatternType.rotating,
        workdays: const {},
        cycle: const [
          ShiftKind.morning, ShiftKind.morning,
          ShiftKind.night, ShiftKind.night,
          ShiftKind.off, ShiftKind.off, ShiftKind.off, ShiftKind.off,
        ],
        anchor: anchor,
        times: const {
          ShiftKind.morning: ShiftTimes(7 * 60, 19 * 60),
          ShiftKind.night: ShiftTimes(19 * 60, 7 * 60),
        },
      );

  WorkPattern copyWith({
    Set<int>? workdays,
    DateTime? anchor,
    Map<ShiftKind, ShiftTimes>? times,
  }) =>
      WorkPattern(
        type: type,
        workdays: workdays ?? this.workdays,
        cycle: cycle,
        anchor: anchor ?? this.anchor,
        times: times ?? this.times,
      );

  // ---------- حفظ واسترجاع ----------

  Map<String, dynamic> toJson() => {
        'type': type.name,
        'workdays': workdays.toList(),
        'cycle': cycle.map((k) => k.name).toList(),
        'anchor': anchor.toIso8601String(),
        'times': times.map((k, v) => MapEntry(k.name, v.toJson())),
      };

  factory WorkPattern.fromJson(Map<String, dynamic> j) => WorkPattern(
        type: PatternType.values.byName(j['type'] as String),
        workdays: (j['workdays'] as List).map((e) => e as int).toSet(),
        cycle: (j['cycle'] as List)
            .map((e) => ShiftKind.values.byName(e as String))
            .toList(),
        anchor: DateTime.parse(j['anchor'] as String),
        times: (j['times'] as Map<String, dynamic>).map(
          (k, v) => MapEntry(
            ShiftKind.values.byName(k),
            ShiftTimes.fromJson(v as Map<String, dynamic>),
          ),
        ),
      );
}

/// مناوبة محددة بتاريخ ووقت فعلي.
class ShiftInstance {
  final DateTime day;
  final DateTime start;
  final DateTime end;
  final ShiftKind kind;
  const ShiftInstance(this.day, this.start, this.end, this.kind);

  Duration get length => end.difference(start);
}

/// سجل حضور وانصراف مع الاستراحات.
class AttendanceRecord {
  final int id;
  final DateTime checkIn;
  final DateTime? checkOut;
  final Duration breaks; // مجموع الاستراحات المنتهية
  final DateTime? openBreak; // بداية استراحة جارية
  final bool extra; // عمل إضافي مكلّف به: كل وقته يُحسب إضافيًا
  final String source; // manual | geo
  const AttendanceRecord({
    required this.id,
    required this.checkIn,
    this.checkOut,
    this.breaks = Duration.zero,
    this.openBreak,
    this.extra = false,
    this.source = 'manual',
  });

  bool get isOpen => checkOut == null;
  bool get onBreak => openBreak != null && checkOut == null;

  /// وقت الاستراحات حتى لحظة معيّنة.
  Duration breaksUntil(DateTime now) => breaks + (onBreak && now.isAfter(openBreak!) ? now.difference(openBreak!) : Duration.zero);

  /// إجمالي الحضور (من الدخول للخروج) بدون خصم الاستراحات.
  Duration spanUntil(DateTime now) {
    final d = (checkOut ?? now).difference(checkIn);
    return d.isNegative ? Duration.zero : d;
  }

  /// ساعات العمل الفعلية = الحضور − الاستراحات (الاستراحة لا تُحسب من ساعات العمل).
  Duration workedUntil(DateTime now) {
    final d = spanUntil(now) - breaksUntil(checkOut ?? now);
    return d.isNegative ? Duration.zero : d;
  }

  factory AttendanceRecord.fromRow(Map<String, Object?> r) => AttendanceRecord(
        id: r['id'] as int,
        checkIn: DateTime.fromMillisecondsSinceEpoch(r['check_in'] as int),
        checkOut: r['check_out'] == null ? null : DateTime.fromMillisecondsSinceEpoch(r['check_out'] as int),
        breaks: Duration(milliseconds: (r['brk'] as num?)?.toInt() ?? 0),
        openBreak: r['open_brk'] == null ? null : DateTime.fromMillisecondsSinceEpoch((r['open_brk'] as num).toInt()),
        extra: ((r['extra'] as num?) ?? 0) != 0,
        source: r['source'] as String? ?? 'manual',
      );
}

/// فترة نوم يسجلها المستخدم.
class SleepRecord {
  final int id;
  final DateTime start;
  final DateTime end;
  const SleepRecord({required this.id, required this.start, required this.end});

  Duration get length => end.difference(start);

  factory SleepRecord.fromRow(Map<String, Object?> r) => SleepRecord(
        id: r['id'] as int,
        start: DateTime.fromMillisecondsSinceEpoch(r['start_at'] as int),
        end: DateTime.fromMillisecondsSinceEpoch(r['end_at'] as int),
      );
}

class Profile {
  final String name;
  final WorkPattern? pattern;
  const Profile({required this.name, this.pattern});
}
