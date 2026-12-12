import 'dart:convert';
import 'dart:math' as math;

import '../data/cities.dart';

/// حساب أوقات الصلاة محليًا (طريقة أم القرى): الفجر 18.5°، العشاء بعد المغرب بـ 90 دقيقة،
/// العصر على المذهب الشافعي/الحنبلي (ظل المثل). بدون أي خدمة خارجية.
enum Prayer { fajr, dhuhr, asr, maghrib, isha }

extension PrayerX on Prayer {
  String get label => switch (this) {
        Prayer.fajr => 'الفجر',
        Prayer.dhuhr => 'الظهر',
        Prayer.asr => 'العصر',
        Prayer.maghrib => 'المغرب',
        Prayer.isha => 'العشاء',
      };
}

class PrayerTime {
  final Prayer prayer;
  final DateTime time;
  const PrayerTime(this.prayer, this.time);
}

class DayPrayers {
  final DateTime sunrise;
  final List<PrayerTime> prayers;
  final bool official; // من جدول رسمي منشور (لا حساب)
  const DayPrayers(this.sunrise, this.prayers, {this.official = false});
  bool get available => prayers.isNotEmpty;
}

/// جدول مواقيت رسمي منشور (الإمارات: الهيئة العامة للشؤون الإسلامية والأوقاف والزكاة).
/// يُعرض كما هو دون أي حساب، ولا يُعرض أي وقت لتاريخ خارج الجدول.
class OfficialTimetable {
  final String source;
  final String url;
  final DateTime fetchedAt;
  final Map<String, ({DateTime start, int days, String t, String area})> cities;
  const OfficialTimetable(this.source, this.url, this.fetchedAt, this.cities);

  /// الجداول الرسمية المحمّلة لكل دولة (تُحمّل عند تشغيل التطبيق).
  static final Map<String, OfficialTimetable> loaded = {};

  /// الدول التي لا نعرض فيها إلا الجدول الرسمي.
  static const officialOnly = {'AE', 'QA', 'BH'};

  static OfficialTimetable? of(String country) => loaded[country];

  static OfficialTimetable? get ae => loaded['AE'];
  static set ae(OfficialTimetable? v) => v == null ? loaded.remove('AE') : loaded['AE'] = v;
  static OfficialTimetable? get bh => loaded['BH'];
  static set bh(OfficialTimetable? v) => v == null ? loaded.remove('BH') : loaded['BH'] = v;
  static OfficialTimetable? get qa => loaded['QA'];
  static set qa(OfficialTimetable? v) => v == null ? loaded.remove('QA') : loaded['QA'] = v;

  factory OfficialTimetable.parse(String raw) {
    final j = jsonDecode(raw) as Map<String, dynamic>;
    final out = <String, ({DateTime start, int days, String t, String area})>{};
    for (final e in (j['cities'] as Map<String, dynamic>).entries) {
      final v = e.value as Map<String, dynamic>;
      final days = (v['days'] as num).toInt();
      final t = v['t'] as String;
      if (t.length != days * 24 || !RegExp(r'^\d+$').hasMatch(t)) throw const FormatException('جدول غير صالح');
      final d = DateTime.parse(v['start'] as String);
      out[e.key] = (start: DateTime(d.year, d.month, d.day), days: days, t: t, area: v['area'] as String? ?? e.key);
    }
    return OfficialTimetable(j['source'] as String, j['url'] as String, DateTime.parse(j['fetchedAt'] as String), out);
  }

  bool covers(City c) => cities.containsKey(c.name);

  DateTime? lastDay(City c) {
    final x = cities[c.name];
    return x == null ? null : x.start.add(Duration(days: x.days - 1));
  }

  DayPrayers? dayFor(DateTime day, City c) {
    final x = cities[c.name];
    if (x == null) return null;
    final base = DateTime(day.year, day.month, day.day);
    final i = DateTime.utc(base.year, base.month, base.day).difference(DateTime.utc(x.start.year, x.start.month, x.start.day)).inDays;
    if (i < 0 || i >= x.days) return null;
    DateTime at(int k) {
      final s = x.t.substring(i * 24 + k * 4, i * 24 + k * 4 + 4);
      return base.add(Duration(hours: int.parse(s.substring(0, 2)), minutes: int.parse(s.substring(2))));
    }

    return DayPrayers(at(1), [
      PrayerTime(Prayer.fajr, at(0)),
      PrayerTime(Prayer.dhuhr, at(2)),
      PrayerTime(Prayer.asr, at(3)),
      PrayerTime(Prayer.maghrib, at(4)),
      PrayerTime(Prayer.isha, at(5)),
    ], official: true);
  }
}

double _d2r(double d) => d * math.pi / 180;
double _r2d(double r) => r * 180 / math.pi;
double _sin(double d) => math.sin(_d2r(d));
double _cos(double d) => math.cos(_d2r(d));
double _tan(double d) => math.tan(_d2r(d));
double _asin(double x) => _r2d(math.asin(x));
double _acos(double x) => _r2d(math.acos(x.clamp(-1.0, 1.0)));
double _atan2(double y, double x) => _r2d(math.atan2(y, x));
double _acot(double x) => _r2d(math.atan(1 / x));
double _fixAngle(double a) => a - 360 * (a / 360).floorToDouble();
double _fixHour(double h) => h - 24 * (h / 24).floorToDouble();

double _julian(int y, int m, int d) {
  if (m <= 2) {
    y -= 1;
    m += 12;
  }
  final a = (y / 100).floor();
  final b = 2 - a + (a / 4).floor();
  return (365.25 * (y + 4716)).floorToDouble() + (30.6001 * (m + 1)).floorToDouble() + d + b - 1524.5;
}

/// يعيد (الميل، معادلة الزمن).
(double, double) _sunPosition(double jd) {
  final dd = jd - 2451545.0;
  final g = _fixAngle(357.529 + 0.98560028 * dd);
  final q = _fixAngle(280.459 + 0.98564736 * dd);
  final l = _fixAngle(q + 1.915 * _sin(g) + 0.020 * _sin(2 * g));
  final e = 23.439 - 0.00000036 * dd;
  final ra = _fixHour(_atan2(_cos(e) * _sin(l), _cos(l)) / 15);
  return (_asin(_sin(e) * _sin(l)), q / 15 - ra);
}

DayPrayers prayersFor(DateTime day, City city) {
  // الإمارات: الجدول الرسمي فقط. خارج الجدول لا نعرض أوقاتًا محسوبة.
  if (OfficialTimetable.officialOnly.contains(city.country)) {
    return OfficialTimetable.of(city.country)?.dayFor(day, city) ??
        DayPrayers(DateTime(day.year, day.month, day.day), const [], official: true);
  }
  final jd = _julian(day.year, day.month, day.day) - city.lng / (15 * 24);
  final lat = city.lat;

  double midDay(double t) => _fixHour(12 - _sunPosition(jd + t).$2);

  double angleTime(double angle, double t, {required bool beforeNoon}) {
    final decl = _sunPosition(jd + t).$1;
    final noon = midDay(t);
    final v = _acos((-_sin(angle) - _sin(decl) * _sin(lat)) / (_cos(decl) * _cos(lat))) / 15;
    return beforeNoon ? noon - v : noon + v;
  }

  double asrTime(double factor, double t) {
    final decl = _sunPosition(jd + t).$1;
    final angle = -_acot(factor + _tan((lat - decl).abs()));
    return angleTime(angle, t, beforeNoon: false);
  }

  var fajr = 5.0, sunrise = 6.0, dhuhr = 12.0, asr = 13.0, maghrib = 18.0;
  for (var it = 0; it < 2; it++) {
    final f = fajr / 24, s = sunrise / 24, d = dhuhr / 24, a = asr / 24, m = maghrib / 24;
    fajr = angleTime(18.5, f, beforeNoon: true);
    sunrise = angleTime(0.833, s, beforeNoon: true);
    dhuhr = midDay(d);
    asr = asrTime(1, a);
    maghrib = angleTime(0.833, m, beforeNoon: false);
  }

  final shift = city.tz - city.lng / 15;
  final base = DateTime(day.year, day.month, day.day);
  DateTime at(double h) => base.add(Duration(minutes: ((h + shift) * 60).round()));

  final mg = at(maghrib);
  return DayPrayers(at(sunrise), [
    PrayerTime(Prayer.fajr, at(fajr)),
    PrayerTime(Prayer.dhuhr, at(dhuhr)),
    PrayerTime(Prayer.asr, at(asr)),
    PrayerTime(Prayer.maghrib, mg),
    PrayerTime(Prayer.isha, mg.add(const Duration(minutes: 90))),
  ]);
}

/// الصلاة القادمة بعد الآن (اليوم أو غدًا).
/// تعيد null إذا لم يتوفر جدول رسمي لهذين اليومين.
PrayerTime? nextPrayer(DateTime now, City city) {
  final today = DateTime(now.year, now.month, now.day);
  for (final p in prayersFor(today, city).prayers) {
    if (p.time.isAfter(now)) return p;
  }
  final t = prayersFor(today.add(const Duration(days: 1)), city).prayers;
  return t.isEmpty ? null : t.first;
}

/// وصف مصدر المواقيت للمدينة.
String prayerSourceLabel(City city) {
  if (!OfficialTimetable.officialOnly.contains(city.country)) return 'تقويم أم القرى · يُحسب على جهازك';
  final tt = OfficialTimetable.of(city.country);
  if (tt == null || !tt.covers(city)) return 'لا يتوفر جدول رسمي';
  return 'الجدول الرسمي: ${tt.source}';
}

/// الصلوات التي تقع بين وقتين (للمناوبات).
List<PrayerTime> prayersBetween(DateTime from, DateTime to, City city) {
  final out = <PrayerTime>[];
  var d = DateTime(from.year, from.month, from.day);
  while (!d.isAfter(to)) {
    for (final p in prayersFor(d, city).prayers) {
      if (!p.time.isBefore(from) && !p.time.isAfter(to)) out.add(p);
    }
    d = d.add(const Duration(days: 1));
  }
  return out;
}
