/// الدول المدعومة وما يختلف بينها: العملة، أيام العمل الافتراضية، المحتوى النظامي،
/// قواعد العمل الإضافي والاشتراكات. أضف دولة = تعريف جديد + ملفات المحتوى الخاصة بها.

enum OvertimeRule {
  /// السعودية (المادة 107): أجر الساعة الفعلي + 50% من أجر الساعة الأساسي.
  saudi,

  /// الإمارات (المادة 19): أجر الساعة الأساسي + 25%، ويوم الراحة: الأساسي + 50%.
  uae,

  /// قطر (المادتان 74 و75): أجر الساعة الأساسي + 25%، ويوم الراحة: الأساسي + 150%.
  qatar,

  /// البحرين (المادتان 54 و57): الأجر + 25% نهارًا، ويوم الراحة: أجر اليوم + 150%.
  bahrain,
}

class Country {
  final String code;
  final String name;
  final String currency; // الرمز المختصر
  final String currencyName;
  final double usdPeg; // سعر الصرف الثابت مقابل الدولار
  final Set<int> defaultWorkdays; // DateTime.weekday
  final String rightsAsset;
  final String eventsAsset;
  final String lawLabel;
  final OvertimeRule overtime;
  final List<String> pensionLabels;
  final List<double> pensionRates;
  final String pensionName;
  final String overtimeNote;
  final String ramadanNote;
  final String defaultCity;
  final double tz; // فرق التوقيت عن غرينتش
  final String tzLabel;

  const Country({
    required this.code,
    required this.name,
    required this.currency,
    required this.currencyName,
    required this.usdPeg,
    required this.defaultWorkdays,
    required this.rightsAsset,
    required this.eventsAsset,
    required this.lawLabel,
    required this.overtime,
    required this.pensionLabels,
    required this.pensionRates,
    required this.pensionName,
    required this.overtimeNote,
    required this.ramadanNote,
    required this.defaultCity,
    required this.tz,
    required this.tzLabel,
  });

  /// هل الرابط من الجهات الحكومية الرسمية لهذه الدولة؟ (يُرفض أي محتوى نظامي من غيرها)
  bool isOfficialHost(String host) => switch (code) {
        'AE' => host.endsWith('.gov.ae') || host == 'u.ae' || host == 'government.ae' || host == 'beta.government.ae',
        'BH' => host.endsWith('.gov.bh') || host == 'bahrain.bh' || host == 'www.bahrain.bh',
        'QA' => host.endsWith('.gov.qa') || host == 'almeezan.qa' || host == 'www.almeezan.qa',
        _ => host.endsWith('.gov.sa'),
      };
}

const saudiArabia = Country(
  code: 'SA',
  name: 'السعودية',
  currency: 'ر.س',
  currencyName: 'ريال سعودي',
  usdPeg: 3.75,
  defaultWorkdays: {7, 1, 2, 3, 4},
  rightsAsset: 'assets/rights/sa.json',
  eventsAsset: 'assets/events/sa.json',
  lawLabel: 'نظام العمل السعودي',
  overtime: OvertimeRule.saudi,
  pensionLabels: ['غير مشترك', 'تقليدي 9.75%', 'جديد 10.75%'],
  pensionRates: [0.0, 0.0975, 0.1075],
  pensionName: 'التأمينات الاجتماعية',
  overtimeNote: 'حسب المادة 107: أجر الساعة الفعلي + 50% من أجر الساعة الأساسي.',
  ramadanNote: 'تُخفّض ساعات العمل الفعلية للمسلمين إلى 6 ساعات يوميًا أو 36 ساعة أسبوعيًا.',
  defaultCity: 'الرياض',
  tz: 3,
  tzLabel: 'بتوقيت الرياض',
);

const uae = Country(
  code: 'AE',
  name: 'الإمارات',
  currency: 'د.إ',
  currencyName: 'درهم إماراتي',
  usdPeg: 3.6725,
  defaultWorkdays: {1, 2, 3, 4, 5},
  rightsAsset: 'assets/rights/ae.json',
  eventsAsset: 'assets/events/ae.json',
  lawLabel: 'قانون العمل الإماراتي (القطاع الخاص)',
  overtime: OvertimeRule.uae,
  pensionLabels: ['غير مشترك', 'مواطن 5%', 'مواطن 11%'],
  pensionRates: [0.0, 0.05, 0.11],
  pensionName: 'اشتراك المعاشات',
  overtimeNote: 'حسب قانون العمل: أجر الساعة الأساسي + 25%، وفي يوم الراحة الأساسي + 50%. '
      'العمل الإضافي بين 10 مساءً و4 فجرًا يُستحق عنه 50% لغير العاملين بنظام المناوبات، ولا يُفصل هنا تلقائيًا.',
  ramadanNote: 'تُخفّض ساعات العمل في القطاع الخاص ساعتين يوميًا خلال رمضان.',
  defaultCity: 'دبي',
  tz: 4,
  tzLabel: 'بتوقيت الإمارات',
);

const qatar = Country(
  code: 'QA',
  name: 'قطر',
  currency: 'ر.ق',
  currencyName: 'ريال قطري',
  usdPeg: 3.64,
  defaultWorkdays: {7, 1, 2, 3, 4},
  rightsAsset: 'assets/rights/qa.json',
  eventsAsset: 'assets/events/qa.json',
  lawLabel: 'قانون العمل القطري رقم 14 لسنة 2004',
  overtime: OvertimeRule.qatar,
  pensionLabels: ['غير مشترك', 'مواطن 7%'],
  pensionRates: [0.0, 0.07],
  pensionName: 'التأمينات الاجتماعية',
  overtimeNote: 'حسب المادة 74: أجر الساعة الأساسي + 25%، وفي يوم الراحة (المادة 75) الأساسي + 150% إن لم يُمنح يوم بديل. '
      'العمل بين 9 مساءً و3 فجرًا يُستحق عنه 50% لغير العاملين بنظام المناوبات، ولا يُفصل هنا تلقائيًا.',
  ramadanNote: 'ساعات العمل في رمضان 6 ساعات يوميًا و36 ساعة أسبوعيًا.',
  defaultCity: 'الدوحة',
  tz: 3,
  tzLabel: 'بتوقيت الدوحة',
);

const bahrain = Country(
  code: 'BH',
  name: 'البحرين',
  currency: 'د.ب',
  currencyName: 'دينار بحريني',
  usdPeg: 0.376,
  defaultWorkdays: {7, 1, 2, 3, 4},
  rightsAsset: 'assets/rights/bh.json',
  eventsAsset: 'assets/events/bh.json',
  lawLabel: 'قانون العمل في القطاع الأهلي رقم 36 لسنة 2012',
  overtime: OvertimeRule.bahrain,
  pensionLabels: ['وافد 1%', 'مواطن 8%'],
  pensionRates: [0.01, 0.08],
  pensionName: 'التأمين الاجتماعي',
  overtimeNote: 'حسب المادة 54: أجر الساعة + 25% نهارًا و+ 50% ليلًا (من 7 مساءً إلى 7 صباحًا)، ولا يُفصل الليلي هنا تلقائيًا. '
      'وفي يوم الراحة (المادة 57) أجر اليوم + 150% إن لم تختر يومًا بديلًا.',
  ramadanNote: 'ساعات العمل للمسلمين في رمضان 6 ساعات يوميًا و36 ساعة أسبوعيًا.',
  defaultCity: 'المنامة',
  tz: 3,
  tzLabel: 'بتوقيت المنامة',
);

const countries = [saudiArabia, uae, qatar, bahrain];

Country countryByCode(String? code) => countries.firstWhere((c) => c.code == code, orElse: () => saudiArabia);

/// الدولة المختارة حاليًا. يضبطها جذر التطبيق من التفضيلات، ويُعاد بناء الواجهة عند تغييرها.
Country activeCountry = saudiArabia;

/// رمز العملة الحالي (ر.س / د.إ).
String get cur => activeCountry.currency;
