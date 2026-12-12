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
  const DayPrayers(this.sunrise, this.prayers);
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

  // الإمارات: الفجر والعشاء بزاوية 18.2° والمغرب بعد الغروب بـ 3 دقائق (تقريب لتقويم الهيئة، قد يختلف دقائق).
  // غيرها: أم القرى (الفجر 18.5° والعشاء بعد المغرب بـ 90 دقيقة).
  final uae = city.country == 'AE';
  var fajr = 5.0, sunrise = 6.0, dhuhr = 12.0, asr = 13.0, maghrib = 18.0, isha = 19.5;
  for (var it = 0; it < 2; it++) {
    final f = fajr / 24, s = sunrise / 24, d = dhuhr / 24, a = asr / 24, m = maghrib / 24, i = isha / 24;
    fajr = angleTime(uae ? 18.2 : 18.5, f, beforeNoon: true);
    if (uae) isha = angleTime(18.2, i, beforeNoon: false);
    sunrise = angleTime(0.833, s, beforeNoon: true);
    dhuhr = midDay(d);
    asr = asrTime(1, a);
    maghrib = angleTime(0.833, m, beforeNoon: false);
  }

  final shift = city.tz - city.lng / 15;
  final base = DateTime(day.year, day.month, day.day);
  DateTime at(double h) => base.add(Duration(minutes: ((h + shift) * 60).round()));

  final mg = uae ? at(maghrib).add(const Duration(minutes: 3)) : at(maghrib);
  return DayPrayers(at(sunrise), [
    PrayerTime(Prayer.fajr, at(fajr)),
    PrayerTime(Prayer.dhuhr, at(dhuhr)),
    PrayerTime(Prayer.asr, at(asr)),
    PrayerTime(Prayer.maghrib, mg),
    PrayerTime(Prayer.isha, uae ? at(isha) : mg.add(const Duration(minutes: 90))),
  ]);
}

/// الصلاة القادمة بعد الآن (اليوم أو غدًا).
PrayerTime nextPrayer(DateTime now, City city) {
  final today = DateTime(now.year, now.month, now.day);
  for (final p in prayersFor(today, city).prayers) {
    if (p.time.isAfter(now)) return p;
  }
  return prayersFor(today.add(const Duration(days: 1)), city).prayers.first;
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
