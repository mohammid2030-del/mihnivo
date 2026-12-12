import 'dart:math' as math;

/// مختبر مهنيفو: محاكاة محلية بالكامل. كل النتائج تقديرية وتعتمد على الافتراضات المعروضة للمستخدم.

// ======================= محاكي المستقبل الوظيفي =======================

class CareerScenario {
  final String name;
  final double basic; // الأساسي الشهري الآن
  final double allowances; // البدلات الشهرية الآن
  final double raisePct; // زيادة سنوية على الأساسي %
  final double allowanceGrowthPct; // تغيّر البدلات سنويًا %
  final int promotionEvery; // ترقية كل كم سنة (0 = بدون)
  final double promotionPct; // زيادة الأساسي عند الترقية %
  const CareerScenario({
    required this.name,
    required this.basic,
    required this.allowances,
    this.raisePct = 3,
    this.allowanceGrowthPct = 0,
    this.promotionEvery = 0,
    this.promotionPct = 10,
  });

  CareerScenario copyWith({
    String? name,
    double? basic,
    double? allowances,
    double? raisePct,
    double? allowanceGrowthPct,
    int? promotionEvery,
    double? promotionPct,
  }) =>
      CareerScenario(
        name: name ?? this.name,
        basic: basic ?? this.basic,
        allowances: allowances ?? this.allowances,
        raisePct: raisePct ?? this.raisePct,
        allowanceGrowthPct: allowanceGrowthPct ?? this.allowanceGrowthPct,
        promotionEvery: promotionEvery ?? this.promotionEvery,
        promotionPct: promotionPct ?? this.promotionPct,
      );

  Map<String, dynamic> toJson() => {
        'n': name, 'b': basic, 'a': allowances, 'r': raisePct, 'ag': allowanceGrowthPct, 'pe': promotionEvery, 'pp': promotionPct,
      };
  factory CareerScenario.fromJson(Map<String, dynamic> j) => CareerScenario(
        name: j['n'] as String? ?? '',
        basic: (j['b'] as num? ?? 0).toDouble(),
        allowances: (j['a'] as num? ?? 0).toDouble(),
        raisePct: (j['r'] as num? ?? 3).toDouble(),
        allowanceGrowthPct: (j['ag'] as num? ?? 0).toDouble(),
        promotionEvery: (j['pe'] as num? ?? 0).toInt(),
        promotionPct: (j['pp'] as num? ?? 10).toDouble(),
      );
}

class CareerYear {
  final int year; // 0 = الآن
  final double basic;
  final double allowances;
  final bool promoted;
  final double annualIncome; // دخل هذه السنة (12 × الإجمالي الشهري)
  final double cumulative; // الدخل التراكمي حتى نهاية هذه السنة
  const CareerYear(this.year, this.basic, this.allowances, this.promoted, this.annualIncome, this.cumulative);
  double get monthly => basic + allowances;
}

/// السنة 0 هي الوضع الحالي. في بداية كل سنة لاحقة تُطبّق الزيادة السنوية، ثم الترقية إن حان موعدها.
List<CareerYear> projectCareer(CareerScenario s, int years) {
  final out = <CareerYear>[];
  var basic = s.basic, allow = s.allowances, cum = 0.0;
  for (var y = 0; y <= years; y++) {
    var promoted = false;
    if (y > 0) {
      basic *= 1 + s.raisePct / 100;
      allow *= 1 + s.allowanceGrowthPct / 100;
      if (s.promotionEvery > 0 && y % s.promotionEvery == 0) {
        basic *= 1 + s.promotionPct / 100;
        promoted = true;
      }
    }
    final annual = (basic + allow) * 12;
    cum += annual;
    out.add(CareerYear(y, basic, allow, promoted, annual, cum));
  }
  return out;
}

// ======================= مقارنة العروض الوظيفية =======================

enum Criterion {
  basic('الراتب الأساسي', true),
  allowances('البدلات', true),
  bonus('المكافآت السنوية', true),
  weeklyHours('ساعات العمل الأسبوعية', false),
  workDays('أيام العمل في الأسبوع', false),
  leaveDays('أيام الإجازة السنوية', true),
  medical('التأمين الطبي', true),
  commute('مصاريف المواصلات الشهرية', false),
  distance('المسافة إلى العمل', false),
  growth('فرص التطور المهني', true),
  balance('التوازن بين العمل والحياة', true);

  final String label;
  final bool higherIsBetter;
  const Criterion(this.label, this.higherIsBetter);
}

class JobOffer {
  final String name;
  final Map<Criterion, double> values;
  const JobOffer(this.name, this.values);

  double v(Criterion c) => values[c] ?? 0;

  /// الدخل الشهري الفعلي بعد المواصلات، مع توزيع المكافأة على 12 شهرًا.
  double get monthlyNet => v(Criterion.basic) + v(Criterion.allowances) + v(Criterion.bonus) / 12 - v(Criterion.commute);

  /// قيمة الساعة: الدخل الشهري الفعلي ÷ ساعات الشهر (الأسبوعية × 52 ÷ 12).
  double get hourlyValue {
    final h = v(Criterion.weeklyHours) * 52 / 12;
    return h <= 0 ? 0 : monthlyNet / h;
  }

  JobOffer copyWith({String? name, Map<Criterion, double>? values}) => JobOffer(name ?? this.name, values ?? this.values);

  Map<String, dynamic> toJson() => {'n': name, 'v': {for (final e in values.entries) e.key.name: e.value}};
  factory JobOffer.fromJson(Map<String, dynamic> j) => JobOffer(j['n'] as String? ?? '', {
        for (final e in (j['v'] as Map? ?? {}).entries)
          if (Criterion.values.any((c) => c.name == e.key)) Criterion.values.byName(e.key as String): (e.value as num).toDouble(),
      });
}

class OfferResult {
  final JobOffer offer;
  final double score; // 0–100
  final List<Criterion> strengths; // الأفضل بين العروض
  final List<Criterion> weaknesses; // الأسوأ بين العروض
  const OfferResult(this.offer, this.score, this.strengths, this.weaknesses);
}

/// كل معيار يُحوَّل إلى درجة من 0 إلى 1 بين أسوأ وأفضل عرض (عكسيًا للمعايير التي الأقل فيها أفضل)،
/// ثم يُضرب في أهميته عند المستخدم (0–5). المعايير المتساوية في كل العروض لا تؤثر.
List<OfferResult> compareOffers(List<JobOffer> offers, Map<Criterion, int> weights) {
  if (offers.isEmpty) return const [];
  final norm = <Criterion, List<double>>{};
  for (final c in Criterion.values) {
    final vals = offers.map((o) => o.v(c)).toList();
    final lo = vals.reduce(math.min), hi = vals.reduce(math.max);
    norm[c] = [
      for (final x in vals)
        hi == lo ? 1.0 : (c.higherIsBetter ? (x - lo) / (hi - lo) : (hi - x) / (hi - lo)),
    ];
  }
  final activeWeight = Criterion.values.fold<int>(0, (s, c) => s + (weights[c] ?? 0));
  return [
    for (var i = 0; i < offers.length; i++)
      OfferResult(
        offers[i],
        activeWeight == 0
            ? 0
            : 100 * Criterion.values.fold<double>(0, (s, c) => s + (weights[c] ?? 0) * norm[c]![i]) / activeWeight,
        offers.length < 2
            ? const []
            : [for (final c in Criterion.values) if ((weights[c] ?? 0) > 0 && !_allEqual(offers, c) && norm[c]![i] == 1) c],
        offers.length < 2
            ? const []
            : [for (final c in Criterion.values) if ((weights[c] ?? 0) > 0 && !_allEqual(offers, c) && norm[c]![i] == 0) c],
      ),
  ];
}

bool _allEqual(List<JobOffer> o, Criterion c) => o.every((x) => x.v(c) == o.first.v(c));

// ======================= محاكي الادخار =======================

class SavingsInput {
  final double goal;
  final double current;
  final double monthly;
  final double raisePct; // زيادة مبلغ الادخار سنويًا مع زيادة الراتب %
  final double expenseCut; // مبلغ إضافي شهري من تخفيض المصاريف
  final double returnPct; // عائد سنوي مفترض % (الافتراضي 0)
  const SavingsInput({
    required this.goal,
    this.current = 0,
    required this.monthly,
    this.raisePct = 0,
    this.expenseCut = 0,
    this.returnPct = 0,
  });
}

class SavingsResult {
  final int? months; // null = لن يتحقق خلال 50 سنة
  final List<double> balances; // الرصيد في نهاية كل شهر (الشهر 0 = الآن)
  final double contributed; // مجموع ما ادّخرته فعليًا
  const SavingsResult(this.months, this.balances, this.contributed);
}

SavingsResult simulateSavings(SavingsInput s, {int maxMonths = 600}) {
  var bal = s.current, contributed = 0.0;
  final balances = <double>[bal];
  if (bal >= s.goal) return SavingsResult(0, balances, 0);
  final r = s.returnPct / 100 / 12;
  var monthly = s.monthly + s.expenseCut;
  for (var m = 1; m <= maxMonths; m++) {
    if (m > 1 && (m - 1) % 12 == 0) monthly = s.monthly * math.pow(1 + s.raisePct / 100, (m - 1) ~/ 12) + s.expenseCut;
    bal = bal * (1 + r) + monthly;
    contributed += monthly;
    balances.add(bal);
    if (bal >= s.goal) return SavingsResult(m, balances, contributed);
    if (monthly <= 0 && r <= 0) break;
  }
  return SavingsResult(null, balances, contributed);
}

// ======================= محاكي العمل الإضافي =======================

class OvertimeInput {
  final double hoursPerMonth;
  final double hourlyRate; // أجر الساعة الإضافية (المادة 107) من إعداد الراتب
  final double costPerHour; // مصاريف مرتبطة بكل ساعة إضافية (وجبة، مواصلات، رعاية...)
  final double regularWeeklyHours;
  final double sleepHoursPerDay;
  final double commuteHoursPerWeek;
  const OvertimeInput({
    required this.hoursPerMonth,
    required this.hourlyRate,
    this.costPerHour = 0,
    this.regularWeeklyHours = 40,
    this.sleepHoursPerDay = 7,
    this.commuteHoursPerWeek = 5,
  });
}

class OvertimeResult {
  final double gross;
  final double costs;
  final double net;
  final double netPerHour;
  final double weeklyExtraHours;
  final double freeHoursBefore; // ساعات حرّة أسبوعيًا قبل الإضافي
  final double freeHoursAfter;
  final bool exceeds48; // مجموع ساعات العمل الأسبوعية يتجاوز 48
  const OvertimeResult(this.gross, this.costs, this.net, this.netPerHour, this.weeklyExtraHours, this.freeHoursBefore,
      this.freeHoursAfter, this.exceeds48);
  double get freeLossPct => freeHoursBefore <= 0 ? 0 : (freeHoursBefore - freeHoursAfter) / freeHoursBefore * 100;
}

OvertimeResult simulateOvertime(OvertimeInput o) {
  final gross = o.hoursPerMonth * o.hourlyRate;
  final costs = o.hoursPerMonth * o.costPerHour;
  final net = gross - costs;
  final weekly = o.hoursPerMonth * 12 / 52;
  final before = 168 - o.regularWeeklyHours - o.sleepHoursPerDay * 7 - o.commuteHoursPerWeek;
  return OvertimeResult(
    gross,
    costs,
    net,
    o.hoursPerMonth <= 0 ? 0 : net / o.hoursPerMonth,
    weekly,
    math.max(0, before),
    math.max(0, before - weekly),
    o.regularWeeklyHours + weekly > 48,
  );
}

// ======================= محاكي التقاعد =======================

class RetirementInput {
  final int age;
  final int retireAge;
  final double savings; // المدخرات الحالية
  final double monthly; // الادخار الشهري
  final double monthlyGrowthPct; // نمو الادخار الشهري سنويًا %
  final double inflationPct; // التضخم المفترض %
  const RetirementInput({
    required this.age,
    required this.retireAge,
    this.savings = 0,
    required this.monthly,
    this.monthlyGrowthPct = 2,
    this.inflationPct = 2,
  });
  int get years => math.max(0, retireAge - age);
}

class RetirementScenario {
  final String label;
  final double returnPct;
  final List<double> yearly; // الرصيد في نهاية كل سنة (0 = الآن)
  final double contributed;
  final double inflationPct;
  const RetirementScenario(this.label, this.returnPct, this.yearly, this.contributed, this.inflationPct);
  double get nominal => yearly.last;
  /// القيمة بقوة شراء اليوم.
  double get real => nominal / math.pow(1 + inflationPct / 100, yearly.length - 1);
  /// دخل شهري يمكن سحبه بقاعدة السحب 4% سنويًا (قاعدة شائعة، ليست ضمانًا).
  double get monthlyAt4pct => nominal * 0.04 / 12;
}

/// ثلاثة سيناريوهات بعوائد مفترضة: بدون عائد، متحفظ 3%، متوسط 6%.
List<RetirementScenario> simulateRetirement(RetirementInput r,
    {List<(String, double)> scenarios = const [('بدون عائد', 0), ('متحفظ', 3), ('متوسط', 6)]}) {
  return [
    for (final (label, ret) in scenarios) _retire(r, label, ret),
  ];
}

RetirementScenario _retire(RetirementInput r, String label, double ret) {
  var bal = r.savings, contributed = 0.0;
  final yearly = <double>[bal];
  final mr = ret / 100 / 12;
  for (var y = 0; y < r.years; y++) {
    final monthly = r.monthly * math.pow(1 + r.monthlyGrowthPct / 100, y);
    for (var m = 0; m < 12; m++) {
      bal = bal * (1 + mr) + monthly;
      contributed += monthly;
    }
    yearly.add(bal);
  }
  return RetirementScenario(label, ret, yearly, contributed, r.inflationPct);
}

// ======================= الحالة المحفوظة =======================

class LabState {
  final List<CareerScenario> scenarios;
  final List<JobOffer> offers;
  final Map<Criterion, int> weights;
  const LabState({this.scenarios = const [], this.offers = const [], this.weights = defaultWeights});

  static const defaultWeights = {
    Criterion.basic: 5,
    Criterion.allowances: 4,
    Criterion.bonus: 3,
    Criterion.weeklyHours: 4,
    Criterion.workDays: 3,
    Criterion.leaveDays: 3,
    Criterion.medical: 3,
    Criterion.commute: 2,
    Criterion.distance: 2,
    Criterion.growth: 4,
    Criterion.balance: 4,
  };

  LabState copyWith({List<CareerScenario>? scenarios, List<JobOffer>? offers, Map<Criterion, int>? weights}) =>
      LabState(scenarios: scenarios ?? this.scenarios, offers: offers ?? this.offers, weights: weights ?? this.weights);

  Map<String, dynamic> toJson() => {
        's': scenarios.map((e) => e.toJson()).toList(),
        'o': offers.map((e) => e.toJson()).toList(),
        'w': {for (final e in weights.entries) e.key.name: e.value},
      };
  factory LabState.fromJson(Map<String, dynamic> j) => LabState(
        scenarios: (j['s'] as List? ?? []).map((e) => CareerScenario.fromJson(e as Map<String, dynamic>)).toList(),
        offers: (j['o'] as List? ?? []).map((e) => JobOffer.fromJson(e as Map<String, dynamic>)).toList(),
        weights: {
          ...defaultWeights,
          for (final e in (j['w'] as Map? ?? {}).entries)
            if (Criterion.values.any((c) => c.name == e.key)) Criterion.values.byName(e.key as String): (e.value as num).toInt(),
        },
      );
}
