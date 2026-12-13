import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/format.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../data/extra_models.dart';
import '../../domain/assistant.dart' show leaveDayChecker;
import '../../domain/attendance_guard.dart';
import '../../domain/geo.dart';
import '../../domain/live.dart';
import '../../domain/payroll.dart';
import '../../domain/prayer.dart';
import '../../domain/schedule.dart';
import '../../state/providers.dart';
import '../../widgets/common.dart';
import '../../core/country.dart';

/// تسجيل الحضور أو الانصراف مع ملخص واحتفال. يُستخدم من الرئيسية ومن شاشة الدوام المباشر.
/// خارج وقت الدوام لا يُسجّل حضور عادي: نسأل هل تم تكليفك بعمل إضافي؟ فإن نعم يُحسب كل الوقت إضافيًا.
Future<void> checkInOrOut(BuildContext context, WidgetRef ref) async {
  HapticFeedback.mediumImpact();
  final pattern = ref.read(profileProvider).valueOrNull?.pattern;
  final salary = ref.read(salaryProvider).valueOrNull?.config;
  final n = ref.read(attendanceProvider.notifier);
  final now = DateTime.now();
  final records = ref.read(attendanceProvider).valueOrNull ?? const <AttendanceRecord>[];
  List<ShiftWindow> windows() {
    if (pattern == null) return const [];
    final early = Duration(minutes: ref.read(geoSettingsProvider).valueOrNull?.earlyMinutes ?? 120);
    return shiftWindows(pattern, now.subtract(const Duration(days: 1)), now.add(const Duration(days: 1)),
        early: early, isOff: leaveDayChecker(ref.read(leavesProvider).valueOrNull ?? const LeavesState()));
  }

  final open = n.openRecord;
  if (open == null && pattern != null) {
    final ws = windows();
    // رجعت بعد انصراف في نفس الدوام؟ نكمل نفس السجل والفترة بينهما استراحة
    final prev = resumableRecord(records, ws, now);
    if (prev != null) {
      final choice = await _askResume(context, prev, now);
      if (choice == null) return;
      if (choice) {
        await n.resume(prev, now);
        if (context.mounted) toast(context, 'أكملنا دوامك، والفترة من ${timeLabel(prev.checkOut!)} حُسبت استراحة');
        return;
      }
    }
    if (windowAt(ws, now) == null) {
      final ok = await askAssignedOvertime(context);
      if (ok == true) await n.checkInAt(now, extra: true);
      if (ok == false && context.mounted) toast(context, 'لا يُسجّل الحضور خارج وقت دوامك إلا لعمل إضافي مكلّف به');
      return;
    }
  }

  String? reason;
  if (open != null && pattern != null) {
    // انصراف قبل نهاية الدوام؟ نتأكد أولًا
    final left = earlyLeaveBy(open, windows(), now);
    if (left != null) {
      if (!context.mounted) return;
      final r = await _askEarlyLeave(context, left);
      if (r == null) return;
      if (r == _breakChoice) {
        if (!open.onBreak) await n.startBreak();
        if (context.mounted) toast(context, 'بدأت استراحة. اضغط «إنهاء الاستراحة» عند عودتك');
        return;
      }
      reason = r;
    }
  }

  final closed = await n.toggle(reason: reason);
  if (closed != null && context.mounted) {
    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(SnackBar(
      duration: undoWindow,
      content: Text('سجّلنا انصرافك ${timeLabel(closed.checkOut ?? now)}'),
      action: SnackBarAction(
        label: 'تراجع',
        onPressed: () async {
          if (!canUndoCheckout(closed, DateTime.now())) return;
          await n.undoCheckout(closed);
          messenger.showSnackBar(const SnackBar(content: Text('تراجعنا عن الانصراف، وحضورك ما زال مفتوحًا')));
        },
      ),
    ));
    if (pattern != null) {
      final hide = ref.read(prefsProvider).valueOrNull?.hideHome ?? false;
      final undone = await showShiftSummary(context, closed, pattern, salary, hideMoney: hide, records: records, canUndo: true);
      if (undone == true) {
        messenger.hideCurrentSnackBar();
        if (canUndoCheckout(closed, DateTime.now())) {
          await n.undoCheckout(closed);
          messenger.showSnackBar(const SnackBar(content: Text('تراجعنا عن الانصراف، وحضورك ما زال مفتوحًا')));
        } else {
          messenger.showSnackBar(const SnackBar(content: Text('انتهت مهلة التراجع (5 دقائق). عدّل الوقت من سجل الحضور')));
        }
      }
    }
  }
}

const _breakChoice = '__break__';

String _durLabel(Duration d) {
  final h = d.inHours, m = d.inMinutes % 60;
  if (h == 0) return '$m دقيقة';
  final hs = h == 1 ? 'ساعة' : (h == 2 ? 'ساعتين' : '$h ساعات');
  return m == 0 ? hs : '$hs و$m دقيقة';
}

/// يعيد سبب الانصراف المبكر، أو _breakChoice للاستراحة، أو null للإلغاء.
Future<String?> _askEarlyLeave(BuildContext context, Duration left) {
  String? reason;
  const reasons = ['استئذان', 'مهمة عمل', 'ظرف طارئ', 'انتهى عملي'];
  return showModalBottomSheet<String>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, set) {
        final p = ctx.pal;
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Icon(Icons.schedule, size: 40, color: AppColors.amber),
              const SizedBox(height: 8),
              const Text('انصراف قبل نهاية دوامك', textAlign: TextAlign.center, style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
              const SizedBox(height: 6),
              Text('باقي على نهاية دوامك ${_durLabel(left)}. متأكد تبي تسجّل الانصراف الآن؟',
                  textAlign: TextAlign.center, style: TextStyle(color: p.sub, height: 1.5)),
              const SizedBox(height: 14),
              Text('السبب (اختياري)', style: TextStyle(fontSize: 13, color: p.muted)),
              const SizedBox(height: 6),
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final r in reasons)
                  ChoiceChip(label: Text(r), selected: reason == r, onSelected: (v) => set(() => reason = v ? r : null)),
              ]),
              const SizedBox(height: 16),
              FilledButton(
                style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48), backgroundColor: AppColors.amber),
                onPressed: () => Navigator.pop(ctx, reason ?? 'بدون سبب'),
                child: const Text('نعم، انصراف مبكر'),
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                onPressed: () => Navigator.pop(ctx, _breakChoice),
                icon: const Icon(Icons.free_breakfast_outlined),
                label: const Text('لا، أبدأ استراحة'),
              ),
              TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء — ضغطت بالغلط')),
            ]),
          ),
        );
      },
    ),
  );
}

/// true = إكمال نفس الدوام، false = حضور جديد، null = إلغاء.
Future<bool?> _askResume(BuildContext context, AttendanceRecord prev, DateTime now) => showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        icon: const Icon(Icons.restart_alt, size: 32),
        title: const Text('تكمل نفس الدوام؟'),
        content: Text('سجّلت انصرافك الساعة ${timeLabel(prev.checkOut!)}.\n'
            'إذا كملت نفس الدوام، تُحسب الفترة من ${timeLabel(prev.checkOut!)} إلى ${timeLabel(now)} استراحة، ويبقى عندك سجل واحد لليوم.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('حضور جديد')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('نعم، أكمل الدوام')),
        ],
      ),
    );

Future<bool?> askAssignedOvertime(BuildContext context) => showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        icon: const Icon(Icons.more_time, size: 32),
        title: const Text('أنت خارج وقت دوامك'),
        content: const Text('هل تم تكليفك بعمل إضافي اليوم؟\nإذا نعم، يبدأ احتساب العمل الإضافي من الآن بالثانية حسب أجرك.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('لا')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('نعم، ابدأ الإضافي')),
        ],
      ),
    );

/// يعيد true إذا ضغط المستخدم «تراجع عن الانصراف».
Future<bool?> showShiftSummary(BuildContext context, AttendanceRecord r, WorkPattern pattern, SalaryConfig? salary,
    {bool hideMoney = false, List<AttendanceRecord> records = const [], bool canUndo = false}) {
  final end = r.checkOut ?? DateTime.now();
  final s = liveState(r, pattern, salary, end, records: records);
  return showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) {
      final p = ctx.pal;
      return SafeArea(
        child: Stack(children: [
          if (!MediaQuery.of(ctx).disableAnimations) const Positioned.fill(child: IgnorePointer(child: Confetti())),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Container(
                width: 72,
                height: 72,
                decoration: BoxDecoration(shape: BoxShape.circle, color: AppColors.green.withAlpha(40)),
                child: Icon(Icons.check_rounded, size: 40, color: p.greenSoft),
              ),
              const SizedBox(height: 12),
              Text(s.finished ? 'أحسنت! أكملت دوامك' : 'سجّلت انصرافك', style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
              Text('${timeLabel(r.checkIn)} – ${timeLabel(end)}', style: TextStyle(color: p.muted)),
              const SizedBox(height: 16),
              Row(children: [
                _SummaryStat('ساعات العمل', hoursLabel(s.worked)),
                _SummaryStat('إضافي', hoursLabel(s.overtime)),
                _SummaryStat('استراحات', '${s.breaks.inMinutes} د'),
              ]),
              if (s.income != null && !hideMoney) ...[
                const SizedBox(height: 12),
                Text('دخلك التقديري لهذا الدوام: ${money(s.income!)} ${activeCountry.currency}', style: TextStyle(color: p.greenSoft, fontWeight: FontWeight.w600)),
              ],
              const SizedBox(height: 18),
              FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('تمام')),
              if (canUndo)
                TextButton.icon(
                  onPressed: () => Navigator.pop(ctx, true),
                  icon: const Icon(Icons.undo),
                  label: const Text('تراجع عن الانصراف — ضغطته بالغلط'),
                ),
            ]),
          ),
        ]),
      );
    },
  );
}

class _SummaryStat extends StatelessWidget {
  const _SummaryStat(this.label, this.value);
  final String label;
  final String value;
  @override
  Widget build(BuildContext context) => Expanded(
        child: Column(children: [
          Text(value, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700)),
          Text(label, style: TextStyle(fontSize: 12, color: context.pal.muted)),
        ]),
      );
}

/// احتفال بقصاصات ملوّنة (خفيف، يتوقف بعد ثانيتين، ويُلغى عند تقليل الحركة).
class Confetti extends StatefulWidget {
  const Confetti({super.key});
  @override
  State<Confetti> createState() => _ConfettiState();
}

class _ConfettiState extends State<Confetti> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 2200))..forward();
  final _rnd = math.Random(7);
  late final _pieces = List.generate(
    60,
    (_) => (_rnd.nextDouble(), _rnd.nextDouble() * 0.4, _rnd.nextDouble() * 2 - 1, _rnd.nextInt(4), _rnd.nextDouble() * math.pi),
  );

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _c,
        builder: (_, __) => CustomPaint(painter: _ConfettiPainter(_c.value, _pieces)),
      );
}

class _ConfettiPainter extends CustomPainter {
  _ConfettiPainter(this.t, this.pieces);
  final double t;
  final List<(double, double, double, int, double)> pieces;
  static const _colors = [AppColors.blue, AppColors.green, AppColors.amber, AppColors.violet];

  @override
  void paint(Canvas canvas, Size size) {
    if (t >= 1) return;
    final paint = Paint();
    for (final (x, delay, drift, c, rot) in pieces) {
      final k = ((t - delay) / (1 - delay)).clamp(0.0, 1.0);
      if (k <= 0) continue;
      paint.color = _colors[c].withAlpha((255 * (1 - k)).round());
      final dx = x * size.width + drift * 40 * k;
      final dy = -10 + k * size.height * 0.9;
      canvas.save();
      canvas.translate(dx, dy);
      canvas.rotate(rot + k * 6);
      canvas.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(-4, -2, 8, 4), const Radius.circular(1)), paint);
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_ConfettiPainter old) => old.t != t;
}

class LiveScreen extends ConsumerWidget {
  const LiveScreen({super.key});

  Future<void> _pickCheckout(BuildContext context, WidgetRef ref, AttendanceRecord r) async {
    final date = await showDatePicker(
      context: context,
      initialDate: r.checkIn,
      firstDate: r.checkIn,
      lastDate: DateTime.now(),
    );
    if (date == null || !context.mounted) return;
    final t = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(r.checkIn.add(const Duration(hours: 8))));
    if (t == null) return;
    final at = DateTime(date.year, date.month, date.day, t.hour, t.minute);
    if (!at.isAfter(r.checkIn)) {
      if (context.mounted) toast(context, 'وقت الانصراف لازم يكون بعد الحضور');
      return;
    }
    await ref.read(attendanceProvider.notifier).checkOutAt(r.id, at);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.pal;
    final now = watchNow(ref);
    final pattern = ref.watch(profileProvider).valueOrNull?.pattern;
    final records = ref.watch(attendanceProvider).valueOrNull ?? const [];
    final open = ref.read(attendanceProvider.notifier).openRecord;
    final salary = ref.watch(salaryProvider).valueOrNull?.config;
    final prefs = ref.watch(prefsProvider).valueOrNull ?? const Prefs();
    if (pattern == null) return const Scaffold();

    final next = nextShift(pattern, now);
    final np = nextPrayer(now, prefs.city);

    Widget body;
    if (open == null) {
      final cur = currentShift(pattern, now);
      final target = cur ?? next;
      body = Column(children: [
        const SizedBox(height: 40),
        Icon(Icons.timer_outlined, size: 64, color: p.blueSoft),
        const SizedBox(height: 14),
        const Text('لم تبدأ دوامك بعد', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
        const SizedBox(height: 6),
        Text(
          target == null
              ? 'لا توجد مناوبة قريبة. تقدر تسجل حضورك متى ما بدأت العمل.'
              : '${cur != null ? 'مناوبتك الآن' : 'مناوبتك القادمة'}: ${target.kind.label} ${timeLabel(target.start)} – ${timeLabel(target.end)}',
          textAlign: TextAlign.center,
          style: TextStyle(color: p.sub, height: 1.6),
        ),
        const SizedBox(height: 24),
        FilledButton.icon(onPressed: () => checkInOrOut(context, ref), icon: const Icon(Icons.login), label: const Text('تسجيل الحضور')),
      ]);
    } else {
      final s = liveState(open, pattern, salary, now, records: records);
      final remaining = s.remainingAt(now);
      final endShown = s.expectedEnd.add(s.breaks);
      final prayersIn = prayersBetween(open.checkIn, endShown, prefs.city).where((x) => x.time.isAfter(now)).toList();
      final hide = prefs.hideHome;
      body = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (s.forgotCheckout(now))
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: GlassCard(
              radius: 20,
              color: AppColors.amber.withAlpha(26),
              borderColor: AppColors.amber.withAlpha(90),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  const Icon(Icons.warning_amber_rounded, color: AppColors.amber),
                  const SizedBox(width: 8),
                  const Expanded(child: Text('نسيت تسجيل الانصراف؟', style: TextStyle(fontWeight: FontWeight.w700))),
                ]),
                const SizedBox(height: 6),
                Text('سجلت حضورك ${fullDate(open.checkIn)} ${timeLabel(open.checkIn)}، ودوامك كان المفروض ينتهي ${timeLabel(endShown)}.',
                    style: TextStyle(fontSize: 13, color: p.sub, height: 1.6)),
                const SizedBox(height: 10),
                Row(children: [
                  Expanded(
                    child: FilledButton(
                      style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(42)),
                      onPressed: () => ref.read(attendanceProvider.notifier).checkOutAt(open.id, endShown),
                      child: Text('انصراف ${timeLabel(endShown)}', style: const TextStyle(fontSize: 13)),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton(
                      style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(42)),
                      onPressed: () => _pickCheckout(context, ref, open),
                      child: const Text('وقت آخر'),
                    ),
                  ),
                ]),
              ]),
            ),
          ),
        Center(
          child: SizedBox(
            width: 230,
            height: 230,
            child: Stack(alignment: Alignment.center, children: [
              ProgressRing(progress: s.progress, size: 230, child: const SizedBox()),
              Column(mainAxisSize: MainAxisSize.min, children: [
                Text(open.onBreak ? 'في استراحة' : (s.finished ? 'اكتمل الدوام' : 'متبقي'), style: TextStyle(fontSize: 13, color: p.muted)),
                Text(
                  s.finished ? '+${hms(s.overtime)}' : hms(remaining),
                  textDirection: TextDirection.ltr,
                  style: TextStyle(
                    fontSize: 36,
                    fontWeight: FontWeight.w700,
                    fontFeatures: const [FontFeature.tabularFigures()],
                    color: s.finished ? p.greenSoft : p.text,
                  ),
                ),
                Text('${(s.progress * 100).round()}% · تنتهي ${timeLabel(endShown)}', style: TextStyle(fontSize: 12, color: p.sub)),
              ]),
            ]),
          ),
        ),
        const SizedBox(height: 8),
        Center(
          child: Pill(
            s.unscheduled ? 'دوام في يوم راحة' : (s.shift == null ? 'خارج وقت المناوبة' : 'مناوبة ${s.shift!.kind.label}'),
            color: s.unscheduled ? AppColors.amber : AppColors.blue,
          ),
        ),
        const SizedBox(height: 16),
        GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          padding: EdgeInsets.zero,
          mainAxisSpacing: 10,
          crossAxisSpacing: 10,
          childAspectRatio: 2.1,
          children: [
            _Stat(label: 'ساعات العمل الفعلية', value: hms(s.worked)),
            _Stat(label: 'العمل الإضافي', value: hms(s.overtime), color: s.overtime > Duration.zero ? p.greenSoft : null),
            _Stat(label: 'الاستراحات', value: hms(s.breaks)),
            _Stat(
              label: 'الدخل التقديري',
              value: s.income == null ? 'أضف راتبك' : (hide ? '••••' : '${money(s.income!)} ${activeCountry.currency}'),
              small: s.income == null,
            ),
          ],
        ),
        const SizedBox(height: 12),
        Row(children: [
          Expanded(
            child: OutlinedButton.icon(
              style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(52)),
              onPressed: () {
                HapticFeedback.selectionClick();
                open.onBreak ? ref.read(attendanceProvider.notifier).endBreak() : ref.read(attendanceProvider.notifier).startBreak();
              },
              icon: Icon(open.onBreak ? Icons.play_arrow_rounded : Icons.free_breakfast_outlined),
              label: Text(open.onBreak ? 'إنهاء الاستراحة' : 'بدء استراحة'),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: p.dark ? const Color(0xFF1E2C4A) : const Color(0xFF0E1A33)),
              onPressed: () => checkInOrOut(context, ref),
              icon: const Icon(Icons.logout),
              label: const Text('تسجيل الانصراف'),
            ),
          ),
        ]),
        const SizedBox(height: 12),
        GlassCard(
          radius: 20,
          color: AppColors.green.withAlpha(22),
          borderColor: AppColors.green.withAlpha(64),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Icon(Icons.mosque_outlined, color: p.greenSoft, size: 20),
              const SizedBox(width: 8),
              Expanded(
                  child: Text(np == null ? 'لا يتوفر جدول رسمي للصلاة لهذا التاريخ' : '${np.prayer.label} · ${timeLabel(np.time)}',
                      style: const TextStyle(fontWeight: FontWeight.w600))),
              if (np != null)
                Text(hms(np.time.difference(now)), textDirection: TextDirection.ltr, style: TextStyle(color: p.greenSoft, fontWeight: FontWeight.w700)),
            ]),
            const SizedBox(height: 6),
            Text(
              prayersIn.isEmpty ? 'لا توجد صلاة متبقية داخل دوامك' : 'متبقي داخل دوامك: ${prayersIn.map((x) => '${x.prayer.label} ${timeLabel(x.time)}').join('، ')}',
              style: TextStyle(fontSize: 12, color: p.sub),
            ),
          ]),
        ),
        if (next != null) ...[
          const SizedBox(height: 12),
          GlassCard(
            radius: 20,
            child: Row(children: [
              Icon(next.kind == ShiftKind.night ? Icons.nightlight_round : Icons.wb_sunny_outlined, color: next.kind.color),
              const SizedBox(width: 10),
              Expanded(
                child: Text('المناوبة القادمة: ${weekdayName(next.start)} · ${next.kind.label} ${timeLabel(next.start)}',
                    style: const TextStyle(fontSize: 13)),
              ),
            ]),
          ),
        ],
      ]);
    }

    return Scaffold(
      body: GlowBackground(
        child: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
            children: [
              ScreenHeader(
                title: 'الدوام المباشر',
                subtitle: open == null ? null : 'منذ ${timeLabel(open.checkIn)} · يُحفظ حتى لو أغلقت التطبيق',
              ),
              const SizedBox(height: 16),
              body,
            ],
          ),
        ),
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.label, required this.value, this.color, this.small = false});
  final String label;
  final String value;
  final Color? color;
  final bool small;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return GlassCard(
      radius: 18,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
        Text(label, style: TextStyle(fontSize: 11, color: p.muted)),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: AlignmentDirectional.centerStart,
          child: Text(
            value,
            textDirection: value.contains(':') ? TextDirection.ltr : null,
            style: TextStyle(fontSize: small ? 14 : 20, fontWeight: FontWeight.w700, color: color, fontFeatures: const [FontFeature.tabularFigures()]),
          ),
        ),
      ]),
    );
  }
}
