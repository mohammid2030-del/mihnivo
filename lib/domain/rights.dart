import 'dart:convert';
import 'dart:math' as math;

import '../core/country.dart';

/// محتوى «حقوقي» يُحمّل من ملف JSON محلي لكل دولة، ليسهل تحديثه وإضافة دول لاحقًا.

class RightsSource {
  final String id, title, publisher, url;
  const RightsSource(this.id, this.title, this.publisher, this.url);
}

class RightPoint {
  final String text;
  final String ref; // رقم المادة إن تحققنا منه، وإلا فارغ
  final String src;
  final String? pending; // ملاحظة إذا كانت المعلومة لم يُتحقق منها كاملة
  const RightPoint(this.text, this.ref, this.src, this.pending);
}

class RightTopic {
  final String id, title, icon, calc;
  final List<RightPoint> points;
  const RightTopic(this.id, this.title, this.icon, this.calc, this.points);
}

class RightsPack {
  final String country, countryName, law, scope, disclaimer;
  final int version;
  final DateTime verifiedAt;
  final Map<String, RightsSource> sources;
  final List<RightTopic> topics;
  const RightsPack(this.country, this.countryName, this.version, this.verifiedAt, this.law, this.scope, this.disclaimer, this.sources,
      this.topics);

  /// يرفض المحتوى إذا كانت أي نقطة بلا مصدر معروف (لا ننشر معلومة دون مصدر).
  factory RightsPack.parse(String json) {
    final j = jsonDecode(json) as Map<String, dynamic>;
    final sources = {
      for (final e in (j['sources'] as Map<String, dynamic>).entries)
        e.key: RightsSource(e.key, e.value['title'] as String, e.value['publisher'] as String, e.value['url'] as String),
    };
    final topics = [
      for (final t in j['topics'] as List)
        RightTopic(
          t['id'] as String,
          t['title'] as String,
          t['icon'] as String? ?? '',
          t['calc'] as String? ?? '',
          [
            for (final p in t['points'] as List)
              RightPoint(p['text'] as String, p['ref'] as String? ?? '', p['src'] as String, p['pending'] as String?),
          ],
        ),
    ];
    for (final t in topics) {
      for (final p in t.points) {
        if (!sources.containsKey(p.src)) throw FormatException('نقطة بلا مصدر في ${t.id}');
        final url = sources[p.src]!.url;
        if (!url.startsWith('https://') || !countryByCode(j['country'] as String?).isOfficialHost(Uri.parse(url).host)) {
          throw FormatException('مصدر غير حكومي: $url');
        }
      }
    }
    return RightsPack(j['country'] as String, j['countryName'] as String, j['version'] as int, DateTime.parse(j['verifiedAt'] as String),
        j['law'] as String, j['scope'] as String, j['disclaimer'] as String, sources, topics);
  }
}

// ======================= حاسبات تقديرية =======================

/// مكافأة نهاية الخدمة: نصف شهر عن كل سنة من الخمس الأولى، وشهر عن كل سنة بعدها، وأجزاء السنة بنسبتها،
/// والأجر الأخير أساس الحساب. عند الاستقالة: لا شيء قبل سنتين، ثلث (2–5)، ثلثان (أكثر من 5 وأقل من 10)، كاملة (10 فأكثر).
class EosResult {
  final double years;
  final double full;
  final double factor; // نسبة الاستحقاق عند الاستقالة
  const EosResult(this.years, this.full, this.factor);
  double get due => full * factor;
}

EosResult endOfService({required double wage, required DateTime start, required DateTime end, required bool resignation}) {
  final days = end.difference(start).inDays.clamp(0, 100000);
  final years = days / 365;
  final first = math.min(years, 5.0), rest = math.max(0.0, years - 5);
  final full = wage / 2 * first + wage * rest;
  var factor = 1.0;
  if (resignation) {
    if (years < 2) {
      factor = 0;
    } else if (years <= 5) {
      factor = 1 / 3;
    } else if (years < 10) {
      factor = 2 / 3;
    }
  }
  return EosResult(years, full, factor);
}

/// الإجازة السنوية: 21 يومًا، و30 بعد 5 سنوات متصلة. أجر اليوم = الأجر الشهري ÷ 30.
int annualLeaveDays(double serviceYears) => serviceYears >= 5 ? 30 : 21;

/// الإجازة المرضية خلال السنة: 30 يومًا بأجر كامل، 60 بثلاثة أرباع، 30 دون أجر.
class SickPay {
  final int fullDays, threeQuarterDays, unpaidDays, beyondDays;
  final double pay;
  const SickPay(this.fullDays, this.threeQuarterDays, this.unpaidDays, this.beyondDays, this.pay);
}

SickPay sickPay(int days, double monthlyWage) {
  final d = math.max(0, days);
  final full = math.min(d, 30);
  final tq = math.min(math.max(0, d - 30), 60);
  final unpaid = math.min(math.max(0, d - 90), 30);
  final beyond = math.max(0, d - 120);
  final daily = monthlyWage / 30;
  return SickPay(full, tq, unpaid, beyond, full * daily + tq * daily * 0.75);
}

/// مدة الإشعار في العقد غير محدد المدة: 60 يومًا من صاحب العمل و30 من العامل للأجر الشهري، و30 لأي طرف لغير الشهري.
int noticeDays({required bool byEmployer, required bool monthlyWage}) => monthlyWage && byEmployer ? 60 : 30;

/// تعويض الإنهاء لسبب غير مشروع (ما لم يحدد العقد غيره): 15 يومًا عن كل سنة في غير محدد المدة، أو أجر المدة الباقية في محدد المدة، وبحد أدنى أجر شهرين.
double unfairTerminationComp({required double wage, required double serviceYears, required bool fixedTerm, double remainingMonths = 0}) {
  final v = fixedTerm ? wage * remainingMonths : wage / 30 * 15 * serviceYears;
  return math.max(v, wage * 2);
}

/// أجر العمل الإضافي: أجر الساعة الفعلي + 50% من أجر الساعة الأساسي.
double overtimePay({required double hours, required double fullWage, required double basicWage, double dailyHours = 8}) =>
    hours * (fullWage / 30 / dailyHours + 0.5 * basicWage / 30 / dailyHours);

/// نهاية فترة التجربة: البداية + المدة المتفق عليها (بحد أقصى 180) + أيام الإجازات المستثناة.
DateTime probationEnd(DateTime start, int days, {int excludedDays = 0}) =>
    DateTime(start.year, start.month, start.day).add(Duration(days: math.min(days, 180) + excludedDays - 1));

// ======================= الإمارات (المرسوم بقانون اتحادي 33 لسنة 2021) =======================

/// مكافأة نهاية الخدمة للوافدين (المادة 51): لا شيء قبل سنة، ثم 21 يومًا من الأجر الأساسي عن كل سنة
/// من الخمس الأولى و30 يومًا عن كل سنة بعدها، وأجزاء السنة بنسبتها، دون أيام الغياب بلا أجر،
/// وبحد أقصى أجر سنتين (يُحسب هنا على الأساسي). أجر اليوم = الأساسي ÷ 30.
EosResult endOfServiceUae({required double basic, required DateTime start, required DateTime end, int unpaidDays = 0}) {
  final days = (end.difference(start).inDays - unpaidDays).clamp(0, 100000);
  final years = days / 365;
  if (years < 1) return EosResult(years, 0, 1);
  final daily = basic / 30;
  final first = math.min(years, 5.0), rest = math.max(0.0, years - 5);
  final full = math.min(daily * 21 * first + daily * 30 * rest, basic * 24);
  return EosResult(years, full, 1);
}

/// الإجازة السنوية: 30 يومًا بعد سنة، ويومان عن كل شهر بعد ستة أشهر وقبل إتمام السنة.
int annualLeaveDaysUae(double serviceYears) {
  if (serviceYears >= 1) return 30;
  if (serviceYears >= 0.5) return (serviceYears * 12).floor() * 2;
  return 0;
}

/// الإجازة المرضية (بعد التجربة) حتى 90 يومًا في السنة: 15 بأجر كامل، 30 بنصف الأجر، 45 دون أجر.
/// تُعاد في SickPay: الحقل الثاني هنا «نصف الأجر».
SickPay sickPayUae(int days, double monthlyWage) {
  final d = math.max(0, days);
  final full = math.min(d, 15);
  final half = math.min(math.max(0, d - 15), 30);
  final unpaid = math.min(math.max(0, d - 45), 45);
  final beyond = math.max(0, d - 90);
  final daily = monthlyWage / 30;
  return SickPay(full, half, unpaid, beyond, full * daily + half * daily * 0.5);
}

/// العمل الإضافي (المادة 19): أجر الساعة الأساسي + 25%، وبين 10 مساءً و4 فجرًا + 50% (لغير المناوبات)،
/// ويوم الراحة: الأساسي + 50% إن لم يُمنح يوم بديل.
double overtimePayUae({required double basicWage, double dayHours = 0, double nightHours = 0, double restDayHours = 0, double dailyHours = 8}) {
  final h = basicWage / 30 / dailyHours;
  return h * (1.25 * dayHours + 1.5 * nightHours + 1.5 * restDayHours);
}

/// نهاية التجربة: لا تزيد على 6 أشهر ولا تُمدّد.
DateTime probationEndUae(DateTime start, int months) {
  final m = months.clamp(1, 6);
  return DateTime(start.year, start.month + m, start.day).subtract(const Duration(days: 1));
}

// ======================= قطر (قانون العمل رقم 14 لسنة 2004 وتعديلاته) =======================

/// مكافأة نهاية الخدمة (المادة 54): لا تقل عن أجر 3 أسابيع (21 يومًا) من آخر أجر أساسي عن كل سنة
/// بعد إتمام سنة كاملة، وأجزاء السنة بنسبتها. أجر اليوم = الأساسي ÷ 30. هذا هو الحد الأدنى، وقد يمنح العقد أكثر.
EosResult endOfServiceQatar({required double basic, required DateTime start, required DateTime end}) {
  final days = end.difference(start).inDays.clamp(0, 100000);
  final years = days / 365;
  if (years < 1) return EosResult(years, 0, 1);
  return EosResult(years, basic / 30 * 21 * years, 1);
}

/// الإجازة السنوية (المادة 79) بعد سنة خدمة: 3 أسابيع على الأقل إن قلّت الخدمة عن 5 سنوات، و4 أسابيع بعدها.
/// تُعاد بالأسابيع.
int annualLeaveWeeksQatar(double serviceYears) {
  if (serviceYears < 1) return 0;
  return serviceYears >= 5 ? 4 : 3;
}

/// الإجازة المرضية (المادة 82) بعد 3 أشهر خدمة: أسبوعان بأجر كامل، ثم 4 أسابيع بنصف الأجر، ثم دون أجر
/// حتى نهاية الأسبوع الثاني عشر. أجر اليوم = الأجر ÷ 30. الحقل الثاني في SickPay هنا «نصف الأجر».
SickPay sickPayQatar(int days, double monthlyWage) {
  final d = math.max(0, days);
  final full = math.min(d, 14);
  final half = math.min(math.max(0, d - 14), 28);
  final unpaid = math.min(math.max(0, d - 42), 42);
  final beyond = math.max(0, d - 84);
  final daily = monthlyWage / 30;
  return SickPay(full, half, unpaid, beyond, full * daily + half * daily * 0.5);
}

/// مهلة الإشعار بعد التجربة (المادة 49): شهر في أول سنتين، وشهران بعدهما.
int noticeMonthsQatar(double serviceYears) => serviceYears > 2 ? 2 : 1;

/// العمل الإضافي (المادتان 74 و75): أجر الساعة الأساسي + 25%، ومن 9 مساءً إلى 3 فجرًا + 50% (لغير المناوبات)،
/// ويوم الراحة إن لم يُمنح يوم بديل: الأجر الأساسي + 150%.
double overtimePayQatar({required double basicWage, double dayHours = 0, double nightHours = 0, double restDayHours = 0, double dailyHours = 8}) {
  final h = basicWage / 30 / dailyHours;
  return h * (1.25 * dayHours + 1.5 * nightHours + 2.5 * restDayHours);
}

// ======================= البحرين (قانون العمل في القطاع الأهلي رقم 36 لسنة 2012) =======================

/// مكافأة نهاية الخدمة (المادة 116): أجر نصف شهر عن كل سنة من السنوات الثلاث الأولى، وأجر شهر عن كل سنة بعدها،
/// وأجزاء السنة بنسبتها. لا شرط لمدة دنيا في النص. للوافدين منذ 1 مارس 2024 تصرفها الهيئة العامة للتأمين الاجتماعي.
EosResult endOfServiceBahrain({required double wage, required DateTime start, required DateTime end}) {
  final days = end.difference(start).inDays.clamp(0, 100000);
  final years = days / 365;
  final first = math.min(years, 3.0), rest = math.max(0.0, years - 3);
  return EosResult(years, wage * 0.5 * first + wage * rest, 1);
}

/// الإجازة السنوية (المادة 58): 30 يومًا على الأقل بعد سنة، بواقع يومين ونصف عن كل شهر.
double annualLeaveDaysBahrain(double serviceYears) {
  if (serviceYears >= 1) return 30;
  return ((serviceYears * 12).floor() * 2.5);
}

/// الإجازة المرضية (المادة 65) بعد 3 أشهر خدمة متصلة، خلال السنة: 15 يومًا بأجر كامل، 20 بنصف الأجر، 20 دون أجر.
/// الحقل الثاني في SickPay هنا «نصف الأجر».
SickPay sickPayBahrain(int days, double monthlyWage) {
  final d = math.max(0, days);
  final full = math.min(d, 15);
  final half = math.min(math.max(0, d - 15), 20);
  final unpaid = math.min(math.max(0, d - 35), 20);
  final beyond = math.max(0, d - 55);
  final daily = monthlyWage / 30;
  return SickPay(full, half, unpaid, beyond, full * daily + half * daily * 0.5);
}

/// العمل الإضافي (المادتان 54 و57): أجر الساعة + 25% نهارًا و+ 50% ليلًا (7 مساءً إلى 7 صباحًا)،
/// ويوم الراحة: أجر الساعة + 150% إن لم يختر العامل يومًا بديلًا.
double overtimePayBahrain({required double wage, double dayHours = 0, double nightHours = 0, double restDayHours = 0, double dailyHours = 8}) {
  final h = wage / 30 / dailyHours;
  return h * (1.25 * dayHours + 1.5 * nightHours + 2.5 * restDayHours);
}

/// نهاية التجربة (المادة 21): لا تزيد على 3 أشهر، ويجوز 6 أشهر للمهن التي يحددها الوزير.
DateTime probationEndBahrain(DateTime start, int months) {
  final m = months.clamp(1, 6);
  return DateTime(start.year, start.month + m, start.day).subtract(const Duration(days: 1));
}
