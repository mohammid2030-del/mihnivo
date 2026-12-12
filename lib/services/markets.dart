import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import '../core/country.dart';
import '../state/providers.dart';

/// سوق مالي وأوقاته بتوقيته المحلي.
class Market {
  final String code;
  final String name;
  final bool gulf;
  final Set<int> days; // DateTime.weekday
  final int open; // دقائق بالتوقيت المحلي للسوق
  final int close;
  final double tz; // فرق توقيت السوق عن غرينتش
  final String site; // الموقع الرسمي للسوق (لعرض المؤشر من مصدره)
  final String indexName;
  const Market(this.code, this.name, this.gulf, this.days, this.open, this.close, this.tz, this.site, this.indexName);
}

const _sunThu = {7, 1, 2, 3, 4};
const _monFri = {1, 2, 3, 4, 5};

const markets = <Market>[
  Market('TASI', 'السوق السعودي', true, _sunThu, 10 * 60, 15 * 60, 3, 'https://www.saudiexchange.sa', 'تاسي'),
  Market('DFM', 'سوق دبي المالي', true, _monFri, 10 * 60, 14 * 60 + 45, 4, 'https://www.dfm.ae', 'مؤشر دبي'),
  Market('ADX', 'سوق أبوظبي', true, _monFri, 10 * 60, 14 * 60 + 45, 4, 'https://www.adx.ae', 'مؤشر أبوظبي'),
  Market('QSE', 'بورصة قطر', true, _sunThu, 9 * 60 + 30, 13 * 60, 3, 'https://www.qe.com.qa', 'مؤشر قطر'),
  Market('NYSE', 'السوق الأمريكي', false, _monFri, 9 * 60 + 30, 16 * 60, -5, 'https://www.nyse.com', 'S&P 500'),
];

/// توقيت نيويورك الصيفي (من ثاني أحد في مارس إلى أول أحد في نوفمبر).
double _nyOffset(DateTime utc) {
  DateTime nthSunday(int y, int m, int n) {
    var d = DateTime.utc(y, m, 1);
    while (d.weekday != DateTime.sunday) {
      d = d.add(const Duration(days: 1));
    }
    return d.add(Duration(days: 7 * (n - 1)));
  }

  final start = nthSunday(utc.year, 3, 2).add(const Duration(hours: 7));
  final end = nthSunday(utc.year, 11, 1).add(const Duration(hours: 6));
  return utc.isAfter(start) && utc.isBefore(end) ? -4 : -5;
}

class MarketStatus {
  final bool open;
  final DateTime nextChange; // بتوقيت الجهاز
  final String hoursLocal; // الأوقات بتوقيت الرياض
  const MarketStatus(this.open, this.nextChange, this.hoursLocal);
}

String _hm(int minutes) {
  final m = ((minutes % 1440) + 1440) % 1440;
  return '${(m ~/ 60).toString().padLeft(2, '0')}:${(m % 60).toString().padLeft(2, '0')}';
}

MarketStatus marketStatus(Market m, DateTime now) {
  final utc = now.toUtc();
  final tz = m.code == 'NYSE' ? _nyOffset(utc) : m.tz;
  final local = utc.add(Duration(minutes: (tz * 60).round()));
  final mins = local.hour * 60 + local.minute;
  final isOpen = m.days.contains(local.weekday) && mins >= m.open && mins < m.close;

  // الأوقات بتوقيت دولة المستخدم
  final shift = ((activeCountry.tz - tz) * 60).round();
  final hours = '${_hm(m.open + shift)}–${_hm(m.close + shift)}';

  DateTime toDevice(DateTime marketLocalDay, int minute) => DateTime.utc(
        marketLocalDay.year, marketLocalDay.month, marketLocalDay.day,
      ).add(Duration(minutes: minute - (tz * 60).round())).toLocal();

  if (isOpen) return MarketStatus(true, toDevice(local, m.close), hours);
  var day = DateTime.utc(local.year, local.month, local.day);
  for (var i = 0; i < 8; i++) {
    if (m.days.contains(day.weekday) && (i > 0 || mins < m.open)) {
      return MarketStatus(false, toDevice(day, m.open), hours);
    }
    day = day.add(const Duration(days: 1));
  }
  return MarketStatus(false, now, hours);
}

/// سعر غرام الذهب عيار 24 بالريال من xaus.com (مجاني بلا مفتاح).
Future<double?> fetchGoldGram24Sar() async {
  try {
    final r = await http.get(Uri.parse('https://xaus.com/api/v1/spot')).timeout(const Duration(seconds: 10));
    if (r.statusCode != 200) return null;
    final j = jsonDecode(r.body) as Map<String, dynamic>;
    final usdOz = (j['spot_usd_oz'] ?? (j['xau'] is Map ? j['xau']['price'] : null)) as num?;
    if (usdOz == null) return null;
    return usdOz.toDouble() * 3.75 / 31.1034768; // الريال مربوط بالدولار عند 3.75
  } catch (_) {
    return null;
  }
}

/// سعر الذهب مع وقت جلبه. إذا تعذّر الاتصال نعرض آخر سعر محفوظ مع وسمه بأنه قديم.
class GoldPrice {
  final double gram24Sar;
  final DateTime at;
  final bool live; // جُلب الآن من المصدر
  const GoldPrice(this.gram24Sar, this.at, {this.live = true});

  Map<String, dynamic> toJson() => {'v': gram24Sar, 't': at.millisecondsSinceEpoch};
  static GoldPrice? fromJson(Map<String, dynamic>? j) => j == null || j['v'] == null || j['t'] == null
      ? null
      : GoldPrice((j['v'] as num).toDouble(), DateTime.fromMillisecondsSinceEpoch((j['t'] as num).toInt()), live: false);
}

/// حالة حداثة السعر: 0 حديث، 1 محفوظ من اليوم، 2 قديم (أكثر من 24 ساعة).
int goldFreshness(GoldPrice g, DateTime now) {
  if (g.live && now.difference(g.at) < const Duration(minutes: 30)) return 0;
  return now.difference(g.at) > const Duration(hours: 24) ? 2 : 1;
}

class MarketData {
  final GoldPrice? gold;
  final DateTime fetched;
  const MarketData(this.gold, this.fetched);
}

const _goldKey = 'gold_cache';

final marketDataProvider = FutureProvider.autoDispose<MarketData>((ref) async {
  final db = await ref.read(databaseProvider.future);
  final now = DateTime.now();
  final fresh = await fetchGoldGram24Sar();
  GoldPrice? gold;
  if (fresh != null) {
    gold = GoldPrice(fresh, now);
    await db.setSetting(_goldKey, jsonEncode(gold.toJson()));
  } else {
    final raw = await db.getSetting(_goldKey);
    if (raw != null) {
      try {
        gold = GoldPrice.fromJson(jsonDecode(raw) as Map<String, dynamic>);
      } catch (_) {}
    }
  }
  return MarketData(gold, now);
});
