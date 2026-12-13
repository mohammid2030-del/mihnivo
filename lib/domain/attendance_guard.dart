import '../data/models.dart';
import 'geo.dart';

/// حماية الحضور والانصراف من الضغط بالخطأ، مثل أنظمة الحضور في الشركات.

/// مدة السماح قبل اعتبار الانصراف مبكرًا.
const earlyLeaveGrace = Duration(minutes: 15);

/// مدة زر «تراجع» بعد تسجيل الانصراف.
const undoWindow = Duration(minutes: 5);

/// أقصى فجوة بين انصراف وحضور جديد ليُعرض «إكمال نفس الدوام».
const resumeMaxGap = Duration(hours: 4);

/// كم يتبقى على نهاية الدوام إن كان الانصراف مبكرًا (null = ليس مبكرًا أو ليس دوامًا عاديًا).
Duration? earlyLeaveBy(AttendanceRecord open, List<ShiftWindow> windows, DateTime now) {
  if (open.extra) return null;
  final w = windowAt(windows, open.checkIn);
  if (w == null) return null;
  final left = w.end.difference(now);
  return left > earlyLeaveGrace ? left : null;
}

/// هل يمكن التراجع عن هذا الانصراف؟
bool canUndoCheckout(AttendanceRecord r, DateTime now) =>
    r.checkOut != null && !now.isBefore(r.checkOut!) && now.difference(r.checkOut!) <= undoWindow;

/// سجل منصرف منه في نفس الدوام يمكن استئنافه بدل فتح سجل جديد.
AttendanceRecord? resumableRecord(List<AttendanceRecord> records, List<ShiftWindow> windows, DateTime now) {
  if (records.any((r) => r.isOpen)) return null;
  final w = windowAt(windows, now);
  if (w == null) return null;
  AttendanceRecord? best;
  for (final r in records) {
    final out = r.checkOut;
    if (out == null || r.extra) continue;
    if (r.checkIn.isBefore(w.open) || !r.checkIn.isBefore(w.end)) continue;
    if (out.isAfter(now) || now.difference(out) > resumeMaxGap) continue;
    if (best == null || out.isAfter(best.checkOut!)) best = r;
  }
  return best;
}

/// سجل التعديلات على الحضور (للمراجعة والشفافية).
class AuditEntry {
  final DateTime at; // وقت التعديل
  final String action; // in | out | early | undo | resume | edit | add | delete | geo
  final String text;
  const AuditEntry(this.at, this.action, this.text);
  List<Object> toJson() => [at.millisecondsSinceEpoch, action, text];
  factory AuditEntry.fromJson(List<dynamic> j) =>
      AuditEntry(DateTime.fromMillisecondsSinceEpoch((j[0] as num).toInt()), j[1] as String, j[2] as String);
}

class AuditLog {
  static const max = 300;
  final List<AuditEntry> items; // الأحدث أولًا
  const AuditLog([this.items = const []]);
  AuditLog add(AuditEntry e) => AuditLog([e, ...items].take(max).toList());
  Map<String, dynamic> toJson() => {'i': [for (final e in items) e.toJson()]};
  factory AuditLog.fromJson(Map<String, dynamic> j) =>
      AuditLog([for (final e in (j['i'] as List? ?? const [])) AuditEntry.fromJson(e as List)]);
}
