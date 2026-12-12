import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

/// سوق مالي وأوقاته بتوقيته المحلي.
class Market {
  final String code;
  final String name;
  final bool gulf;
  final Set<int> days; // DateTime.weekday
  final int open; // دقائق بالتوقيت المحلي للسوق
  final int close;
  final double tz; // فرق توقيت السوق عن غرينتش
  final String? yahoo; // رمز المؤشر
  final String indexName;
  const Market(this.code, this.name, this.gulf, this.days, this.open, this.close, this.tz, this.yahoo, this.indexName);
}

const _sunThu = {7, 1, 2, 3, 4};
const _monFri = {1, 2, 3, 4, 5};

const markets = <Market>[
  Market('TASI', 'السوق السعودي', true, _sunThu, 10 * 60, 15 * 60, 3, '^TASI.SR', 'تاسي'),
  Market('DFM', 'سوق دبي المالي', true, _monFri, 10 * 60, 14 * 60 + 45, 4, 'DFMGI.AE', 'مؤشر دبي'),
  Market('ADX', 'سوق أبوظبي', true, _monFri, 10 * 60, 14 * 60 + 45, 4, 'FADGI.FGI', 'مؤشر أبوظبي'),
  Market('QSE', 'بورصة قطر', true, _sunThu, 9 * 60 + 30, 13 * 60, 3, '^QSI', 'مؤشر قطر'),
  Market('NYSE', 'السوق الأمريكي', false, _monFri, 9 * 60 + 30, 16 * 60, -5, '^GSPC', 'S&P 500'),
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

  // الأوقات بتوقيت الرياض (+3)
  final shift = ((3 - tz) * 60).round();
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

class Quote {
  final double price;
  final double changePct;
  const Quote(this.price, this.changePct);
}

/// آخر سعر لمؤشر (مصدر غير رسمي، قد لا يتوفر).
Future<Quote?> fetchIndex(String symbol) async {
  try {
    final uri = Uri.parse('https://query1.finance.yahoo.com/v8/finance/chart/${Uri.encodeComponent(symbol)}?range=5d&interval=1d');
    final r = await http.get(uri, headers: {'User-Agent': 'Mozilla/5.0'}).timeout(const Duration(seconds: 10));
    if (r.statusCode != 200) return null;
    final meta = (jsonDecode(r.body)['chart']['result'][0]['meta']) as Map<String, dynamic>;
    final price = (meta['regularMarketPrice'] as num).toDouble();
    final prev = ((meta['chartPreviousClose'] ?? meta['previousClose']) as num?)?.toDouble();
    return Quote(price, prev == null || prev == 0 ? 0 : (price - prev) / prev * 100);
  } catch (_) {
    return null;
  }
}

/// سعر غرام الذهب عيار 24 بالريال (xaus.com مجاني بدون مفتاح).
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

class MarketData {
  final Map<String, Quote?> indices;
  final double? goldGram24;
  final DateTime fetched;
  const MarketData(this.indices, this.goldGram24, this.fetched);
}

final marketDataProvider = FutureProvider.autoDispose<MarketData>((ref) async {
  final results = await Future.wait([
    for (final m in markets) m.yahoo == null ? Future<Quote?>.value(null) : fetchIndex(m.yahoo!),
  ]);
  final gold = await fetchGoldGram24Sar();
  return MarketData({for (var i = 0; i < markets.length; i++) markets[i].code: results[i]}, gold, DateTime.now());
});
