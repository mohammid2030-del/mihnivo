import 'dart:convert';
import 'dart:math' as math;

import '../core/format.dart';
import '../data/models.dart';
import 'schedule.dart';

/// الحضور الذكي بالموقع: حدود موقع العمل، ونوافذ الدوام، ومحرك قرارات يحوّل أحداث الدخول والخروج إلى عمليات حضور.
/// كل شيء يُحسب على الجهاز. لا يُرسل الموقع لأي جهة.

class GeoPoint {
  final double lat, lng;
  const GeoPoint(this.lat, this.lng);
  List<double> toJson() => [lat, lng];
  factory GeoPoint.fromJson(List j) => GeoPoint((j[0] as num).toDouble(), (j[1] as num).toDouble());
  @override
  bool operator ==(Object o) => o is GeoPoint && o.lat == lat && o.lng == lng;
  @override
  int get hashCode => Object.hash(lat, lng);
}

/// المسافة بالأمتار (هافرساين).
double distanceM(GeoPoint a, GeoPoint b) {
  const r = 6371000.0;
  final dLat = (b.lat - a.lat) * math.pi / 180, dLng = (b.lng - a.lng) * math.pi / 180;
  final h = math.pow(math.sin(dLat / 2), 2) + math.cos(a.lat * math.pi / 180) * math.cos(b.lat * math.pi / 180) * math.pow(math.sin(dLng / 2), 2);
  return 2 * r * math.asin(math.sqrt(h));
}

/// هل النقطة داخل المضلع؟ (طريقة تقاطع الأشعة)
bool insidePolygon(GeoPoint p, List<GeoPoint> poly) {
  var inside = false;
  for (var i = 0, j = poly.length - 1; i < poly.length; j = i++) {
    final a = poly[i], b = poly[j];
    if ((a.lat > p.lat) != (b.lat > p.lat) && p.lng < (b.lng - a.lng) * (p.lat - a.lat) / (b.lat - a.lat) + a.lng) inside = !inside;
  }
  return inside;
}

/// أقصر مسافة من نقطة إلى حدود المضلع (تقريب مستوٍ، دقيق للمسافات الصغيرة).
double distanceToEdgeM(GeoPoint p, List<GeoPoint> poly) {
  final kx = 111320 * math.cos(p.lat * math.pi / 180), ky = 110540.0;
  var best = double.infinity;
  for (var i = 0, j = poly.length - 1; i < poly.length; j = i++) {
    final ax = (poly[j].lng - p.lng) * kx, ay = (poly[j].lat - p.lat) * ky;
    final bx = (poly[i].lng - p.lng) * kx, by = (poly[i].lat - p.lat) * ky;
    final dx = bx - ax, dy = by - ay;
    final len2 = dx * dx + dy * dy;
    final t = len2 == 0 ? 0.0 : (-(ax * dx + ay * dy) / len2).clamp(0.0, 1.0);
    final cx = ax + t * dx, cy = ay + t * dy;
    best = math.min(best, math.sqrt(cx * cx + cy * cy));
  }
  return best;
}

/// مساحة المضلع بالمتر المربع.
double areaM2(List<GeoPoint> poly) {
  if (poly.length < 3) return 0;
  final lat0 = poly.first.lat;
  final kx = 111320 * math.cos(lat0 * math.pi / 180), ky = 110540.0;
  var s = 0.0;
  for (var i = 0, j = poly.length - 1; i < poly.length; j = i++) {
    s += (poly[j].lng * kx) * (poly[i].lat * ky) - (poly[i].lng * kx) * (poly[j].lat * ky);
  }
  return s.abs() / 2;
}

class Workplace {
  final String name;
  final List<GeoPoint> polygon;
  const Workplace(this.name, this.polygon);

  bool get valid => polygon.length >= 3;

  GeoPoint get center {
    var la = 0.0, ln = 0.0;
    for (final p in polygon) {
      la += p.lat;
      ln += p.lng;
    }
    return GeoPoint(la / polygon.length, ln / polygon.length);
  }

  /// دائرة المراقبة لدى نظام الجهاز: تحيط بالمضلع + هامش، وبحد أدنى 120 م (دقة النظام).
  double get triggerRadiusM {
    final c = center;
    final far = polygon.fold<double>(0, (m, p) => math.max(m, distanceM(c, p)));
    return math.max(120, far + 40);
  }

  /// داخل الحدود مع سماحية لدقة GPS.
  bool contains(GeoPoint p, {double toleranceM = 40}) => insidePolygon(p, polygon) || distanceToEdgeM(p, polygon) <= toleranceM;

  Map<String, dynamic> toJson() => {'n': name, 'p': polygon.map((e) => e.toJson()).toList()};
  factory Workplace.fromJson(Map<String, dynamic> j) =>
      Workplace(j['n'] as String? ?? 'موقع العمل', [for (final p in j['p'] as List) GeoPoint.fromJson(p as List)]);

  /// مربع حول نقطة بطول ضلع [sideM].
  factory Workplace.square(GeoPoint c, double sideM, {String name = 'موقع العمل'}) {
    final dLat = sideM / 2 / 110540, dLng = sideM / 2 / (111320 * math.cos(c.lat * math.pi / 180));
    return Workplace(name, [
      GeoPoint(c.lat + dLat, c.lng - dLng),
      GeoPoint(c.lat + dLat, c.lng + dLng),
      GeoPoint(c.lat - dLat, c.lng + dLng),
      GeoPoint(c.lat - dLat, c.lng - dLng),
    ]);
  }
}

class GeoSettings {
  final bool enabled;
  final Workplace? place;
  final int graceMinutes; // مهلة الخروج المؤقت (قهوة، بقالة، مشوار عمل)
  final int dwellMinutes; // مدة البقاء داخل الموقع قبل اعتبار الوصول (يمنع المرور العابر)
  final int earlyMinutes; // أقصى مبكر للحضور قبل بداية المناوبة
  const GeoSettings({this.enabled = false, this.place, this.graceMinutes = 45, this.dwellMinutes = 2, this.earlyMinutes = 120});

  GeoSettings copyWith({bool? enabled, Workplace? place, int? graceMinutes, int? dwellMinutes, int? earlyMinutes}) => GeoSettings(
        enabled: enabled ?? this.enabled,
        place: place ?? this.place,
        graceMinutes: graceMinutes ?? this.graceMinutes,
        dwellMinutes: dwellMinutes ?? this.dwellMinutes,
        earlyMinutes: earlyMinutes ?? this.earlyMinutes,
      );

  Map<String, dynamic> toJson() => {'e': enabled, if (place != null) 'p': place!.toJson(), 'g': graceMinutes, 'd': dwellMinutes, 'x': earlyMinutes};
  factory GeoSettings.fromJson(Map<String, dynamic> j) => GeoSettings(
        enabled: j['e'] as bool? ?? false,
        place: j['p'] == null ? null : Workplace.fromJson(j['p'] as Map<String, dynamic>),
        graceMinutes: (j['g'] as num? ?? 45).toInt(),
        dwellMinutes: (j['d'] as num? ?? 2).toInt(),
        earlyMinutes: (j['x'] as num? ?? 120).toInt(),
      );
}

// ======================= نوافذ الدوام =======================

/// النافذة التي يُقبل فيها الحضور العادي: من [early] قبل بداية المناوبة حتى نهايتها.
class ShiftWindow {
  final DateTime open, start, end;
  const ShiftWindow(this.open, this.start, this.end);
  bool contains(DateTime t) => !t.isBefore(open) && t.isBefore(end);
  List<int> toJson() => [open.millisecondsSinceEpoch, start.millisecondsSinceEpoch, end.millisecondsSinceEpoch];
}

List<ShiftWindow> shiftWindows(WorkPattern p, DateTime from, DateTime to, {Duration early = const Duration(hours: 2), bool Function(DateTime)? isOff}) {
  final out = <ShiftWindow>[];
  for (var d = dateOnly(from).subtract(const Duration(days: 1)); d.isBefore(to); d = d.add(const Duration(days: 1))) {
    if (isOff?.call(d) ?? false) continue;
    final s = instanceOn(p, d);
    if (s == null) continue;
    out.add(ShiftWindow(s.start.subtract(early), s.start, s.end));
  }
  return out;
}

ShiftWindow? windowAt(List<ShiftWindow> ws, DateTime t) {
  for (final w in ws) {
    if (w.contains(t)) return w;
  }
  return null;
}

// ======================= محرك القرارات =======================

enum GeoEventType { enter, exit, undoIn, otYes, otNo, left, onBreak, undoOut, tick }

class GeoEvent {
  final GeoEventType type;
  final DateTime at; // وقت الحدث الفعلي (من الجهاز)
  final DateTime? ref; // وقت الحدث الذي يشير إليه الإجراء (لأزرار الإشعار)
  const GeoEvent(this.type, this.at, {this.ref});

  static GeoEvent? fromJson(Map<String, dynamic> j) {
    final t = GeoEventType.values.asNameMap()[j['t']];
    if (t == null) return null;
    return GeoEvent(t, DateTime.fromMillisecondsSinceEpoch((j['at'] as num).toInt()),
        ref: j['ref'] == null ? null : DateTime.fromMillisecondsSinceEpoch((j['ref'] as num).toInt()));
  }
}

/// حالة المحرك المحفوظة بين الأحداث.
class GeoState {
  final DateTime? pendingExit; // خرج أثناء الدوام وينتظر العودة أو انتهاء المهلة
  final bool breakConfirmed; // أكّد أنها استراحة: المهلة تمتد حتى نهاية الدوام
  final DateTime? pendingAsk; // وصل خارج وقت الدوام وننتظر: هل كُلّفت بعمل إضافي؟
  final int? lastOutId; // آخر انصراف سجّله الموقع (للتراجع أو العودة في نفس الدوام)
  final DateTime? lastOutAt;
  final DateTime? quietUntil; // لا حضور تلقائي حتى هذا الوقت (بعد «تراجع: زيارة فقط» أو «لا» للإضافي)
  const GeoState({this.pendingExit, this.breakConfirmed = false, this.pendingAsk, this.lastOutId, this.lastOutAt, this.quietUntil});

  GeoState copyWith({
    DateTime? pendingExit,
    bool clearExit = false,
    bool? breakConfirmed,
    DateTime? pendingAsk,
    bool clearAsk = false,
    int? lastOutId,
    DateTime? lastOutAt,
    bool clearOut = false,
    DateTime? quietUntil,
  }) =>
      GeoState(
        pendingExit: clearExit ? null : (pendingExit ?? this.pendingExit),
        breakConfirmed: clearExit ? false : (breakConfirmed ?? this.breakConfirmed),
        pendingAsk: clearAsk ? null : (pendingAsk ?? this.pendingAsk),
        lastOutId: clearOut ? null : (lastOutId ?? this.lastOutId),
        lastOutAt: clearOut ? null : (lastOutAt ?? this.lastOutAt),
        quietUntil: quietUntil ?? this.quietUntil,
      );

  Map<String, dynamic> toJson() => {
        if (pendingExit != null) 'pe': pendingExit!.millisecondsSinceEpoch,
        'bc': breakConfirmed,
        if (pendingAsk != null) 'pa': pendingAsk!.millisecondsSinceEpoch,
        if (lastOutId != null) 'oi': lastOutId,
        if (lastOutAt != null) 'oa': lastOutAt!.millisecondsSinceEpoch,
        if (quietUntil != null) 'q': quietUntil!.millisecondsSinceEpoch,
      };
  factory GeoState.fromJson(Map<String, dynamic> j) {
    DateTime? t(String k) => j[k] == null ? null : DateTime.fromMillisecondsSinceEpoch((j[k] as num).toInt());
    return GeoState(
        pendingExit: t('pe'), breakConfirmed: j['bc'] as bool? ?? false, pendingAsk: t('pa'), lastOutId: (j['oi'] as num?)?.toInt(), lastOutAt: t('oa'), quietUntil: t('q'));
  }

  static GeoState decode(String? s) => s == null ? const GeoState() : GeoState.fromJson(jsonDecode(s) as Map<String, dynamic>);
}

sealed class GeoOp {
  const GeoOp();
}

class OpCheckIn extends GeoOp {
  final DateTime at;
  final bool extra; // عمل إضافي مكلّف به: كل وقته إضافي
  const OpCheckIn(this.at, {this.extra = false});
  @override
  String toString() => 'in(${at.toIso8601String()}${extra ? ',extra' : ''})';
}

class OpCheckOut extends GeoOp {
  final int id;
  final DateTime at;
  const OpCheckOut(this.id, this.at);
  @override
  String toString() => 'out($id,${at.toIso8601String()})';
}

class OpBreak extends GeoOp {
  final int id;
  final DateTime from, to;
  const OpBreak(this.id, this.from, this.to);
  @override
  String toString() => 'break($id,${from.toIso8601String()},${to.toIso8601String()})';
}

/// إلغاء الانصراف (والعودة للعمل)، مع تسجيل فترة الغياب استراحة إن وُجدت.
class OpReopen extends GeoOp {
  final int id;
  final DateTime? breakFrom, breakTo;
  const OpReopen(this.id, {this.breakFrom, this.breakTo});
  @override
  String toString() => 'reopen($id${breakFrom == null ? '' : ',break'})';
}

class OpDelete extends GeoOp {
  final int id;
  const OpDelete(this.id);
  @override
  String toString() => 'delete($id)';
}

class GeoDecision {
  final List<GeoOp> ops;
  final GeoState state;
  final String? message; // ملخص لما حدث (يظهر للمستخدم)
  const GeoDecision(this.ops, this.state, [this.message]);
}

/// القرار لحدث واحد. [open] السجل المفتوح الآن (إن وجد)، و[windows] نوافذ الدوام حول الحدث.
GeoDecision decideGeo({
  required GeoEvent e,
  required GeoState st,
  required AttendanceRecord? open,
  required List<ShiftWindow> windows,
  required Duration grace,
}) {
  final at = e.at;
  // نافذة السجل المفتوح (بحسب وقت حضوره)
  final openWin = open == null ? null : windowAt(windows, open.checkIn);

  switch (e.type) {
    case GeoEventType.enter:
      if (open != null) {
        if (st.pendingExit != null) {
          // عاد خلال المهلة: فترة الغياب استراحة
          return GeoDecision([OpBreak(open.id, st.pendingExit!, at)], st.copyWith(clearExit: true),
              'عدت لموقع العمل — سُجّلت فترة غيابك (${hoursLabel(at.difference(st.pendingExit!))}) استراحة');
        }
        return GeoDecision(const [], st);
      }
      // عاد بعد انصراف سجله الموقع وما زال ضمن نفس الدوام → نكمل نفس السجل
      if (st.lastOutId != null && st.lastOutAt != null) {
        final w = windowAt(windows, st.lastOutAt!) ?? windowAt(windows, st.lastOutAt!.subtract(const Duration(minutes: 1)));
        if (w != null && at.isBefore(w.end)) {
          return GeoDecision([OpReopen(st.lastOutId!, breakFrom: st.lastOutAt, breakTo: at)], st.copyWith(clearOut: true),
              'عدت في نفس الدوام — أكملنا سجلك، وفترة غيابك استراحة');
        }
      }
      if (windowAt(windows, at) != null) {
        return GeoDecision([OpCheckIn(at)], st.copyWith(clearAsk: true, clearOut: true), 'سجّلنا حضورك ${timeLabel(at)}');
      }
      // خارج وقت الدوام: لا حضور تلقائي، نسأل عن التكليف بعمل إضافي
      return GeoDecision(const [], st.copyWith(pendingAsk: at), 'وصلت خارج وقت دوامك — هل تم تكليفك بعمل إضافي؟');

    case GeoEventType.otYes:
      if (open != null) return GeoDecision(const [], st.copyWith(clearAsk: true));
      final from = st.pendingAsk ?? e.ref ?? at;
      return GeoDecision([OpCheckIn(from, extra: true)], st.copyWith(clearAsk: true, clearOut: true),
          'بدأ احتساب العمل الإضافي من ${timeLabel(from)}');

    case GeoEventType.otNo:
      return GeoDecision(const [], st.copyWith(clearAsk: true, quietUntil: at.add(const Duration(hours: 3))));

    case GeoEventType.undoIn:
      if (open != null && st.pendingExit == null && (e.ref == null || open.checkIn.difference(e.ref!).inSeconds.abs() < 120)) {
        final until = openWin?.end ?? at.add(const Duration(hours: 3));
        return GeoDecision([OpDelete(open.id)], st.copyWith(quietUntil: until), 'ألغينا تسجيل الحضور (زيارة فقط)');
      }
      return GeoDecision(const [], st);

    case GeoEventType.exit:
      if (open == null) return GeoDecision(const [], st.copyWith(clearAsk: true));
      // نهاية الدوام (أو قبلها بنصف ساعة) أو عمل إضافي أو بلا مناوبة → انصراف فوري
      final ending = openWin == null || !at.isBefore(openWin.end.subtract(const Duration(minutes: 30)));
      if (open.extra || ending) {
        return GeoDecision([OpCheckOut(open.id, at)], st.copyWith(clearExit: true, lastOutId: open.id, lastOutAt: at),
            'سجّلنا انصرافك ${timeLabel(at)}');
      }
      return GeoDecision(const [], st.copyWith(pendingExit: at, breakConfirmed: false),
          'غادرت موقع العمل ${timeLabel(at)} — إن لم تعد خلال ${grace.inMinutes} د يُسجّل انصرافك ${timeLabel(at)}');

    case GeoEventType.left:
      if (open != null && st.pendingExit != null) {
        return GeoDecision([OpCheckOut(open.id, st.pendingExit!)], st.copyWith(clearExit: true, lastOutId: open.id, lastOutAt: st.pendingExit),
            'سجّلنا انصرافك ${timeLabel(st.pendingExit!)}');
      }
      return GeoDecision(const [], st);

    case GeoEventType.onBreak:
      if (st.pendingExit != null) return GeoDecision(const [], st.copyWith(breakConfirmed: true), 'استراحة — بانتظار عودتك');
      return GeoDecision(const [], st);

    case GeoEventType.undoOut:
      if (open == null && st.lastOutId != null) {
        return GeoDecision([OpReopen(st.lastOutId!)], st.copyWith(clearOut: true), 'ألغينا تسجيل الانصراف');
      }
      return GeoDecision(const [], st);

    case GeoEventType.tick:
      if (open != null && st.pendingExit != null) {
        final end = openWin?.end;
        final deadline = st.breakConfirmed && end != null ? end : st.pendingExit!.add(grace);
        if (at.isAfter(deadline) || (end != null && at.isAfter(end))) {
          return GeoDecision([OpCheckOut(open.id, st.pendingExit!)], st.copyWith(clearExit: true, lastOutId: open.id, lastOutAt: st.pendingExit),
              'لم تعد لموقع العمل — سجّلنا انصرافك ${timeLabel(st.pendingExit!)}');
        }
      }
      // سؤال الإضافي ينتهي بعد 3 ساعات بلا رد
      if (st.pendingAsk != null && at.difference(st.pendingAsk!) > const Duration(hours: 3)) {
        return GeoDecision(const [], st.copyWith(clearAsk: true));
      }
      return GeoDecision(const [], st);
  }
}


// ======================= الفحص المباشر للموقع =======================

/// يحوّل موقعك الحالي (عند فتح التطبيق، ودوريًا في الخلفية) إلى حدث دخول أو خروج عند الحاجة.
/// يكمّل مراقبة النظام التي لا تُبلغ أحيانًا إن كنت داخل الحدود أصلًا لحظة التفعيل.
GeoEvent? probeEvent({
  required Workplace place,
  required GeoPoint pos,
  required double accuracyM,
  required DateTime now,
  required GeoState st,
  required AttendanceRecord? open,
  required List<AttendanceRecord> records,
  required List<ShiftWindow> windows,
}) {
  if (accuracyM > 300) return null; // قراءة غير موثوقة
  final tol = math.max(40.0, math.min(accuracyM, 150.0));
  if (place.contains(pos, toleranceM: tol)) {
    if (open != null) return st.pendingExit != null ? GeoEvent(GeoEventType.enter, now) : null;
    if (st.quietUntil != null && now.isBefore(st.quietUntil!)) return null;
    if (st.pendingAsk != null) return null;
    final w = windowAt(windows, now);
    if (w != null && st.lastOutId == null) {
      // سجّلت حضورًا في هذا الدوام وأغلقته بنفسك: لا نفتحه من جديد
      final had = records.any((r) => !r.checkIn.isBefore(w.open) && r.checkIn.isBefore(w.end));
      if (had) return null;
    }
    return GeoEvent(GeoEventType.enter, now);
  }
  if (open != null && open.source == 'geo' && st.pendingExit == null) return GeoEvent(GeoEventType.exit, now);
  return null;
}

/// حتى متى يتجاهل الفحص الدوري في الخلفية الوصول (يُرسل لجزء أندرويد).
DateTime? probeSkipUntil({required DateTime now, required GeoState st, required AttendanceRecord? open, required List<AttendanceRecord> records, required List<ShiftWindow> windows}) {
  DateTime? until = st.quietUntil != null && st.quietUntil!.isAfter(now) ? st.quietUntil : null;
  if (open == null && st.lastOutId == null) {
    final w = windowAt(windows, now);
    if (w != null && records.any((r) => !r.checkIn.isBefore(w.open) && r.checkIn.isBefore(w.end))) {
      if (until == null || w.end.isAfter(until)) until = w.end;
    }
  }
  return until;
}
