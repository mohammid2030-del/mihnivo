import 'dart:convert';

import '../core/format.dart';
import '../data/models.dart';
import 'schedule.dart';

/// المؤتمرات والمعارض والفعاليات في المملكة: تُقرأ من ملف JSON مرفق بالتطبيق،
/// ويمكن تحديثه اختياريًا من نسخة منشورة على الإنترنت. لا تُقبل فعالية دون مصدر.

enum EventKind {
  conference('مؤتمر'),
  exhibition('معرض'),
  forum('منتدى'),
  festival('مهرجان'),
  other('فعالية');

  final String label;
  const EventKind(this.label);
  static EventKind parse(String? s) => values.firstWhere((k) => k.name == s, orElse: () => other);
}

enum EventSector {
  careers('الموارد البشرية والقدرات', 0xFF2BB673),
  tech('التقنية', 0xFF5AB0FF),
  mining('الصناعة والتعدين', 0xFFE0A33B),
  construction('البناء والعقار', 0xFFE07B39),
  media('الإعلام', 0xFF8B7CF6),
  culture('الثقافة', 0xFFEC6A9C),
  health('الصحة', 0xFF14A06F),
  finance('المال والأعمال', 0xFFF2C14E),
  food('الأغذية', 0xFF7CC576),
  tourism('السياحة والترفيه', 0xFF4FC3D9),
  defense('الدفاع والأمن', 0xFF8C9BB0),
  other('عام', 0xFF9AA6B8);

  final String label;
  final int color;
  const EventSector(this.label, this.color);
  static EventSector parse(String? s) => values.firstWhere((k) => k.name == s, orElse: () => other);
}

enum EventStatus {
  scheduled('في موعدها'),
  rescheduled('تغيّر الموعد'),
  postponed('مؤجلة'),
  cancelled('أُلغيت');

  final String label;
  const EventStatus(this.label);
  static EventStatus parse(String? s) => values.firstWhere((k) => k.name == s, orElse: () => scheduled);
}

class EventSource {
  final String url, label;
  final bool official; // موقع الجهة المنظمة أو موقع حكومي، وإلا فهو خبر صحفي
  const EventSource(this.url, this.label, this.official);
}

/// فترة زمنية بالدقائق من بداية اليوم (الأوقات الرسمية للدخول).
class DayHours {
  final int from, to;
  const DayHours(this.from, this.to);
  String get label => '${minutesToLabel(from)} – ${minutesToLabel(to)}';
}

class SaEvent {
  final String id, title, city;
  final String? venue, organizer, note;
  final EventKind kind;
  final EventSector sector;
  final DateTime start, end; // تواريخ بلا وقت، والنهاية ضمنية
  final DayHours? hours;
  final EventStatus status;
  final DateTime? prevStart, prevEnd; // الموعد السابق عند التأجيل أو التغيير
  final EventSource source;
  final DateTime verifiedAt;

  const SaEvent({
    required this.id,
    required this.title,
    required this.city,
    required this.kind,
    required this.sector,
    required this.start,
    required this.end,
    required this.status,
    required this.source,
    required this.verifiedAt,
    this.venue,
    this.organizer,
    this.note,
    this.hours,
    this.prevStart,
    this.prevEnd,
  });

  int get days => daysBetween(start, end) + 1;

  /// هل الموعد الحالي معروف؟ (المؤجلة دون موعد جديد ليس لها موعد)
  bool get hasDate => status != EventStatus.postponed && status != EventStatus.cancelled;

  bool covers(DateTime d) {
    final x = dateOnly(d);
    return hasDate && !x.isBefore(start) && !x.isAfter(end);
  }

  String get dateRange => rangeLabel(start, end);
}

String rangeLabel(DateTime a, DateTime b) {
  if (a == b) return '${dayMonth(a)} ${a.year}';
  if (a.year == b.year && a.month == b.month) return '${a.day}–${b.day} ${arabicMonths[a.month - 1]} ${a.year}';
  if (a.year == b.year) return '${dayMonth(a)} – ${dayMonth(b)} ${a.year}';
  return '${dayMonth(a)} ${a.year} – ${dayMonth(b)} ${b.year}';
}

String monthsWord(int n) => n <= 1 ? 'شهر' : n == 2 ? 'شهرين' : n <= 10 ? '$n أشهر' : '$n شهرًا';

String daysWord(int n) => n == 1 ? 'يوم واحد' : n == 2 ? 'يومان' : n <= 10 ? '$n أيام' : '$n يومًا';

class EventsPack {
  final int version;
  final DateTime updatedAt;
  final List<SaEvent> events;
  final int rejected; // عدد الفعاليات المرفوضة لنقص بياناتها
  final String country;
  const EventsPack(this.version, this.updatedAt, this.events, {this.rejected = 0, this.country = 'SA'});

  /// يقرأ الملف ويرفض أي فعالية بلا مصدر https أو بتواريخ غير صالحة، ولا يقبل ملفًا بلا فعاليات صالحة.
  factory EventsPack.parse(String raw) {
    final j = jsonDecode(raw);
    if (j is! Map<String, dynamic> || j['events'] is! List) throw const FormatException('ملف الفعاليات غير صالح');
    final updated = _date(j['updatedAt']);
    if (updated == null) throw const FormatException('تاريخ التحديث مفقود');
    final out = <SaEvent>[];
    var bad = 0;
    final seen = <String>{};
    for (final e in j['events'] as List) {
      final ev = _event(e);
      if (ev == null || !seen.add(ev.id)) {
        bad++;
        continue;
      }
      out.add(ev);
    }
    if (out.isEmpty) throw const FormatException('لا توجد فعاليات صالحة');
    out.sort((a, b) => a.start.compareTo(b.start));
    return EventsPack((j['version'] as num?)?.toInt() ?? 1, updated, out, rejected: bad, country: j['country'] as String? ?? 'SA');
  }

  SaEvent? byId(String id) {
    for (final e in events) {
      if (e.id == id) return e;
    }
    return null;
  }
}

DateTime? _date(Object? v) {
  if (v is! String) return null;
  final d = DateTime.tryParse(v);
  return d == null ? null : DateTime(d.year, d.month, d.day);
}

int? _hm(Object? v) {
  if (v is! String) return null;
  final m = RegExp(r'^(\d{1,2}):(\d{2})$').firstMatch(v);
  if (m == null) return null;
  final h = int.parse(m.group(1)!), mi = int.parse(m.group(2)!);
  if (h > 24 || mi > 59) return null;
  return h * 60 + mi;
}

SaEvent? _event(Object? raw) {
  if (raw is! Map<String, dynamic>) return null;
  final id = raw['id'], title = raw['title'], city = raw['city'];
  if (id is! String || id.isEmpty || title is! String || title.isEmpty || city is! String) return null;
  final src = raw['source'];
  if (src is! Map<String, dynamic>) return null;
  final url = src['url'];
  if (url is! String) return null;
  final uri = Uri.tryParse(url);
  if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) return null;
  final status = EventStatus.parse(raw['status'] as String?);
  final start = _date(raw['start']), end = _date(raw['end']);
  if (start == null || end == null || end.isBefore(start)) return null;
  if (daysBetween(start, end) > 180) return null;
  final verified = _date(raw['verifiedAt']);
  if (verified == null) return null;
  DayHours? hours;
  final h = raw['hours'];
  if (h is Map<String, dynamic>) {
    final f = _hm(h['from']), t = _hm(h['to']);
    if (f != null && t != null) hours = DayHours(f, t);
  }
  DateTime? ps, pe;
  final prev = raw['previous'];
  if (prev is Map<String, dynamic>) {
    ps = _date(prev['start']);
    pe = _date(prev['end']) ?? ps;
  }
  // التغيير يحتاج موعدًا سابقًا ليعرضه
  if (status == EventStatus.rescheduled && ps == null) return null;
  return SaEvent(
    id: id,
    title: title.trim(),
    city: city.trim(),
    kind: EventKind.parse(raw['kind'] as String?),
    sector: EventSector.parse(raw['sector'] as String?),
    start: start,
    end: end,
    status: status,
    source: EventSource(url, (src['label'] as String?)?.trim() ?? uri.host, src['kind'] == 'official'),
    verifiedAt: verified,
    venue: (raw['venue'] as String?)?.trim(),
    organizer: (raw['organizer'] as String?)?.trim(),
    note: (raw['note'] as String?)?.trim(),
    hours: hours,
    prevStart: ps,
    prevEnd: pe,
  );
}

// ---------------- الحالة بالنسبة لليوم ----------------

enum EventPhase { upcoming, ongoing, ended, postponed, cancelled }

class EventTiming {
  final EventPhase phase;
  final int daysLeft; // للقادمة
  final int dayIndex; // للجارية: رقم اليوم من 1
  const EventTiming(this.phase, {this.daysLeft = 0, this.dayIndex = 0});

  String label(SaEvent e) => switch (phase) {
        EventPhase.cancelled => 'أُلغيت',
        EventPhase.postponed => 'مؤجلة، والموعد الجديد لم يُعلن',
        EventPhase.ended => 'انتهت',
        EventPhase.ongoing => e.days == 1 ? 'قائمة اليوم' : 'قائمة الآن · اليوم $dayIndex من ${e.days}',
        EventPhase.upcoming => daysLeft == 1 ? 'تبدأ غدًا' : daysLeft <= 30 ? 'بعد ${daysWord(daysLeft)}' : 'بعد ${monthsWord((daysLeft / 30).round())} تقريبًا',
      };
}

EventTiming timingOf(SaEvent e, DateTime now) {
  if (e.status == EventStatus.cancelled) return const EventTiming(EventPhase.cancelled);
  if (e.status == EventStatus.postponed) return const EventTiming(EventPhase.postponed);
  final today = dateOnly(now);
  if (today.isAfter(e.end)) return const EventTiming(EventPhase.ended);
  if (!today.isBefore(e.start)) return EventTiming(EventPhase.ongoing, dayIndex: daysBetween(e.start, today) + 1);
  return EventTiming(EventPhase.upcoming, daysLeft: daysBetween(today, e.start));
}

/// الفعاليات التي تقع (ولو جزئيًا) في فترة [from, to).
List<SaEvent> eventsBetween(List<SaEvent> all, DateTime from, DateTime to) {
  final f = dateOnly(from), t = dateOnly(to);
  return all.where((e) => e.hasDate && !e.end.isBefore(f) && e.start.isBefore(t)).toList();
}

List<SaEvent> eventsOn(List<SaEvent> all, DateTime day) => all.where((e) => e.covers(day)).toList();

// ---------------- التعارض مع الدوام ----------------

class EventConflict {
  final DateTime day;
  final ShiftInstance shift;
  final bool overlapsHours; // يتقاطع مع الأوقات الرسمية المعلنة (إن وجدت)
  const EventConflict(this.day, this.shift, this.overlapsHours);
}

/// أيام الفعالية التي فيها مناوبة (عدا أيام الإجازة). إذا أُعلنت الأوقات، يُحدد هل تتقاطع معها.
List<EventConflict> conflictsWith(SaEvent e, WorkPattern pattern, {bool Function(DateTime day)? onLeave}) {
  if (!e.hasDate) return const [];
  final out = <EventConflict>[];
  for (var i = 0; i < e.days; i++) {
    final d = DateTime(e.start.year, e.start.month, e.start.day + i);
    if (onLeave?.call(d) ?? false) continue;
    // المناوبة الليلية من اليوم السابق قد تمتد إلى صباح يوم الفعالية
    for (final s in [instanceOn(pattern, d.subtract(const Duration(days: 1))), instanceOn(pattern, d)]) {
      if (s == null) continue;
      final windowStart = e.hours == null ? d : d.add(Duration(minutes: e.hours!.from));
      final windowEnd = e.hours == null ? d.add(const Duration(days: 1)) : d.add(Duration(minutes: e.hours!.to));
      final overlaps = s.start.isBefore(windowEnd) && s.end.isAfter(windowStart);
      if (s.day == d || (overlaps && e.hours != null)) {
        out.add(EventConflict(d, s, e.hours != null && overlaps));
        break;
      }
    }
  }
  return out;
}

/// أيام الفعالية الخالية من الدوام (للحضور دون إجازة).
int freeDays(SaEvent e, List<EventConflict> c) => e.hasDate ? e.days - c.length : 0;

// ---------------- اكتشاف التغيير بين نسختين ----------------

enum ChangeType { added, dates, status, removed }

class EventChange {
  final String id, title;
  final ChangeType type;
  final String detail;
  const EventChange(this.id, this.title, this.type, this.detail);

  Map<String, dynamic> toJson() => {'id': id, 't': title, 'k': type.name, 'd': detail};
  factory EventChange.fromJson(Map<String, dynamic> j) =>
      EventChange(j['id'] as String, j['t'] as String, ChangeType.values.firstWhere((t) => t.name == j['k'], orElse: () => ChangeType.dates), j['d'] as String);
}

List<EventChange> diffPacks(EventsPack old, EventsPack fresh) {
  final out = <EventChange>[];
  for (final e in fresh.events) {
    final o = old.byId(e.id);
    if (o == null) {
      out.add(EventChange(e.id, e.title, ChangeType.added, e.hasDate ? e.dateRange : e.status.label));
      continue;
    }
    if (o.status != e.status) {
      final detail = switch (e.status) {
        EventStatus.cancelled => 'أُلغيت الفعالية',
        EventStatus.postponed => 'أُجّلت، والموعد الجديد لم يُعلن',
        _ => o.start != e.start || o.end != e.end ? 'الموعد الجديد: ${e.dateRange} (كان ${o.dateRange})' : 'الحالة: ${e.status.label}',
      };
      out.add(EventChange(e.id, e.title, ChangeType.status, detail));
    } else if (o.start != e.start || o.end != e.end) {
      out.add(EventChange(e.id, e.title, ChangeType.dates, 'الموعد الجديد: ${e.dateRange} (كان ${o.dateRange})'));
    }
  }
  for (final o in old.events) {
    if (fresh.byId(o.id) == null) out.add(EventChange(o.id, o.title, ChangeType.removed, 'حُذفت من القائمة'));
  }
  return out;
}
