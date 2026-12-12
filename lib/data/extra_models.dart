/// نماذج الإجازات ومخطط الراتب والخزنة.

enum LeaveType { annual, sick, emergency, permission }

extension LeaveTypeX on LeaveType {
  String get label => switch (this) {
        LeaveType.annual => 'سنوية',
        LeaveType.sick => 'مرضية',
        LeaveType.emergency => 'طارئة',
        LeaveType.permission => 'استئذان',
      };
}

class Leave {
  final int id;
  final LeaveType type;
  final DateTime start;
  final int days; // للإجازات
  final double hours; // للاستئذان
  const Leave({required this.id, required this.type, required this.start, this.days = 0, this.hours = 0});

  DateTime get end => start.add(Duration(days: days == 0 ? 0 : days - 1));

  Map<String, dynamic> toJson() => {'id': id, 't': type.name, 's': start.toIso8601String(), 'd': days, 'h': hours};
  factory Leave.fromJson(Map<String, dynamic> j) => Leave(
        id: j['id'] as int,
        type: LeaveType.values.byName(j['t'] as String),
        start: DateTime.parse(j['s'] as String),
        days: j['d'] as int? ?? 0,
        hours: (j['h'] as num? ?? 0).toDouble(),
      );
}

class LeavesState {
  final int annualEntitlement;
  final List<Leave> leaves;
  const LeavesState({this.annualEntitlement = 21, this.leaves = const []});

  int usedAnnual(int year) => leaves
      .where((l) => l.type == LeaveType.annual && l.start.year == year)
      .fold(0, (a, l) => a + l.days);
  int usedSick(int year) =>
      leaves.where((l) => l.type == LeaveType.sick && l.start.year == year).fold(0, (a, l) => a + l.days);
  int usedEmergency(int year) =>
      leaves.where((l) => l.type == LeaveType.emergency && l.start.year == year).fold(0, (a, l) => a + l.days);
  double permissionHours(int year) =>
      leaves.where((l) => l.type == LeaveType.permission && l.start.year == year).fold(0.0, (a, l) => a + l.hours);

  bool isOnLeave(DateTime day) => leaves.any((l) =>
      l.type != LeaveType.permission && !day.isBefore(l.start) && !day.isAfter(l.end));

  Map<String, dynamic> toJson() => {'annual': annualEntitlement, 'list': leaves.map((l) => l.toJson()).toList()};
  factory LeavesState.fromJson(Map<String, dynamic> j) => LeavesState(
        annualEntitlement: j['annual'] as int? ?? 21,
        leaves: (j['list'] as List? ?? []).map((e) => Leave.fromJson(e as Map<String, dynamic>)).toList(),
      );
}

class Commitment {
  final String name;
  final double amount;
  final int dueDay;
  const Commitment(this.name, this.amount, this.dueDay);
  Map<String, dynamic> toJson() => {'n': name, 'a': amount, 'd': dueDay};
  factory Commitment.fromJson(Map<String, dynamic> j) =>
      Commitment(j['n'] as String, (j['a'] as num).toDouble(), j['d'] as int? ?? 1);
}

class PlannerState {
  final List<Commitment> commitments;
  final double monthlyExpenses;
  final int savingsPct;
  final double emergencyGoal;
  final double emergencySaved;
  final bool approved;
  const PlannerState({
    this.commitments = const [],
    this.monthlyExpenses = 0,
    this.savingsPct = 20,
    this.emergencyGoal = 0,
    this.emergencySaved = 0,
    this.approved = false,
  });

  double get commitmentsTotal => commitments.fold(0.0, (a, c) => a + c.amount);

  PlannerState copyWith({
    List<Commitment>? commitments,
    double? monthlyExpenses,
    int? savingsPct,
    double? emergencyGoal,
    double? emergencySaved,
    bool? approved,
  }) =>
      PlannerState(
        commitments: commitments ?? this.commitments,
        monthlyExpenses: monthlyExpenses ?? this.monthlyExpenses,
        savingsPct: savingsPct ?? this.savingsPct,
        emergencyGoal: emergencyGoal ?? this.emergencyGoal,
        emergencySaved: emergencySaved ?? this.emergencySaved,
        approved: approved ?? this.approved,
      );

  Map<String, dynamic> toJson() => {
        'c': commitments.map((c) => c.toJson()).toList(),
        'e': monthlyExpenses,
        'p': savingsPct,
        'g': emergencyGoal,
        's': emergencySaved,
        'ok': approved,
      };
  factory PlannerState.fromJson(Map<String, dynamic> j) => PlannerState(
        commitments: (j['c'] as List? ?? []).map((e) => Commitment.fromJson(e as Map<String, dynamic>)).toList(),
        monthlyExpenses: (j['e'] as num? ?? 0).toDouble(),
        savingsPct: j['p'] as int? ?? 20,
        emergencyGoal: (j['g'] as num? ?? 0).toDouble(),
        emergencySaved: (j['s'] as num? ?? 0).toDouble(),
        approved: j['ok'] as bool? ?? false,
      );
}

const vaultFolders = ['عقود العمل', 'مسيرات الرواتب', 'الشهادات', 'مستندات أخرى'];

class VaultDoc {
  final String id;
  final String name;
  final int folder;
  final String ext;
  final int size;
  final DateTime added;
  const VaultDoc({required this.id, required this.name, required this.folder, required this.ext, required this.size, required this.added});

  Map<String, dynamic> toJson() =>
      {'id': id, 'n': name, 'f': folder, 'e': ext, 's': size, 'a': added.toIso8601String()};
  factory VaultDoc.fromJson(Map<String, dynamic> j) => VaultDoc(
        id: j['id'] as String,
        name: j['n'] as String,
        folder: j['f'] as int,
        ext: j['e'] as String,
        size: j['s'] as int,
        added: DateTime.parse(j['a'] as String),
      );
}
