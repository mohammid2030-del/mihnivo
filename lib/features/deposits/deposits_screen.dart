import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/country.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../domain/deposits.dart';
import '../../domain/payroll.dart';
import '../../state/providers.dart';
import '../../widgets/common.dart';
import '../../widgets/inputs.dart';
import '../share/share_cards.dart';

/// مواعيد الإيداعات: الراتب وحساب المواطن والضمان والمعاشات وما تضيفه بنفسك.
class DepositsScreen extends ConsumerWidget {
  const DepositsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.pal;
    final prefs = ref.watch(depositsProvider).valueOrNull ?? const DepositsPrefs();
    final salary = ref.watch(salaryProvider).valueOrNull?.config;
    final now = DateTime.now();
    final today = dateOnly(now);
    final n = ref.read(depositsProvider.notifier);

    String inDays(DateTime d) {
      final k = daysBetween(today, d);
      return k == 0 ? 'اليوم' : (k == 1 ? 'غدًا' : 'بعد $k ${k <= 10 && k > 2 ? 'أيام' : 'يوم'}');
    }

    final cc = activeCountry.code;
    final programs = programsFor(cc);
    String next(DepositProgram prog) {
      final d = nextDeposit(prog, now, country: cc);
      return d == null ? 'لم تُعلن الجهة الموعد القادم بعد' : '${inDays(d)} · ${fullDate(d)}';
    }

    final note = switch (cc) {
      'SA' => 'فعّل ما تستفيد منه فقط. المواعيد محسوبة من الجدول المعتاد لكل جهة: '
          'حساب المواطن يوم 10 والضمان يوم 1 (الجمعة تُقدَّم للخميس والسبت تُؤخَّر للأحد)، '
          'والمعاشات يوم 1 (تُقدَّم لآخر يوم عمل قبل العطلة). المعتمد دائمًا إعلان الجهة الرسمي.',
      'AE' => 'معاشات الهيئة لا تُصرف في يوم ثابت؛ تعلن الهيئة جدولًا سنويًا. أضفنا جدول 2026 كما أعلنته، '
          'وجدول 2027 يُضاف عند إعلانه. برامج الدعم الاجتماعي ليس لها موعد شهري معلن، فأضفها يدويًا إن أردت.',
      'BH' => 'علاوة الغلاء تُصرف ابتداءً من يوم 15 من كل شهر حسب وزارة التنمية الاجتماعية. '
          'لم نجد موعدًا رسميًا ثابتًا لمعاشات التأمين الاجتماعي، فأضفه يدويًا إن أردت.',
      'QA' => 'لم نجد موعدًا شهريًا رسميًا معلنًا لمعاشات التقاعد أو المساعدات في قطر، فلم نضف موعدًا تقديريًا. '
          'أضف إيداعاتك يدويًا بالأسفل.',
      _ => 'أضف إيداعاتك يدويًا بالأسفل.',
    };

    return Scaffold(
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.fromLTRB(20, 16, 20, 40), children: [
          ScreenHeader(
            title: 'مواعيد الإيداعات',
            subtitle: 'تظهر في التقويم وفي «شارك إنجازك»',
            trailing: SquareButton(
              icon: Icons.ios_share,
              label: 'شارك',
              onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const ShareStudioScreen(initial: CardKind.deposits))),
            ),
          ),
          const SizedBox(height: 12),
          if (salary != null) ...[
            const SectionLabel('الراتب'),
            CardList(children: [
              ListRow(
                icon: Icons.account_balance_wallet_outlined,
                label: 'الراتب (يوم ${salary.payday})',
                value: '${inDays(nextPayday(now, salary.payday))} · ${dayMonth(nextPayday(now, salary.payday))}',
                last: true,
              ),
            ]),
          ],
          if (programs.isNotEmpty) ...[
            const SectionLabel('برامج الدعم والمعاشات'),
            CardList(children: [
              for (final (i, prog) in programs.indexed)
                ListRow(
                  icon: Icons.event_available_outlined,
                  label: prog.name,
                  value: !prefs.enabled.contains(prog.id)
                      ? (prog.schedule != null ? 'حسب الجدول المعلن من الجهة' : 'يوم ${prog.day} من كل شهر ميلادي')
                      : next(prog),
                  trailing: Switch(value: prefs.enabled.contains(prog.id), onChanged: (_) => n.save(prefs.toggle(prog.id))),
                  last: i == programs.length - 1,
                ),
            ]),
            Padding(
              padding: const EdgeInsets.fromLTRB(6, 8, 6, 0),
              child: Text(note, style: TextStyle(fontSize: 12, color: p.muted, height: 1.6)),
            ),
          ] else
            Padding(
              padding: const EdgeInsets.fromLTRB(6, 8, 6, 4),
              child: Text(note, style: TextStyle(fontSize: 12, color: p.muted, height: 1.6)),
            ),
          const SectionLabel('إيداعات تضيفها بنفسك'),
          CardList(children: [
            for (final c in prefs.custom)
              ListRow(
                icon: Icons.savings_outlined,
                label: '${c.name} (يوم ${c.day})',
                value: next(c),
                trailing: IconButton(
                  tooltip: 'حذف',
                  icon: const Icon(Icons.delete_outline),
                  onPressed: () => n.save(prefs.removeCustom(c.id)),
                ),
              ),
            ListRow(
              icon: Icons.add,
              color: AppColors.blue,
              label: 'إضافة إيداع شهري',
              value: 'مثل بدل، إيجار مستلم، دعم آخر',
              onTap: () async {
                final c = await _addCustom(context);
                if (c != null) await n.save(prefs.addCustom(c));
              },
              last: true,
            ),
          ]),
        ]),
      ),
    );
  }
}

Future<DepositProgram?> _addCustom(BuildContext context) {
  final name = TextEditingController();
  var day = 1.0;
  var before = true;
  return showModalBottomSheet<DepositProgram>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, set) => Padding(
        padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.of(ctx).viewInsets.bottom),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const Text('إيداع شهري جديد', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
          const SizedBox(height: 12),
          TextField(controller: name, decoration: const InputDecoration(labelText: 'الاسم'), autofocus: true),
          const SizedBox(height: 12),
          SliderRow(
            label: 'يوم الإيداع من الشهر الميلادي',
            value: day,
            min: 1,
            max: 31,
            divisions: 30,
            display: '${day.round()}',
            onChanged: (v) => set(() => day = v),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('إذا وافق عطلة نهاية الأسبوع يُقدَّم لآخر يوم عمل قبلها'),
            subtitle: const Text('إذا أطفأته: أول يوم عطلة يُقدَّم، وثانيها يُؤخَّر ليوم العمل بعده'),
            value: before,
            onChanged: (v) => set(() => before = v),
          ),
          const SizedBox(height: 8),
          FilledButton(
            onPressed: () {
              final t = name.text.trim();
              if (t.isEmpty) return;
              Navigator.pop(
                  ctx,
                  DepositProgram('c${DateTime.now().millisecondsSinceEpoch}', t, day.round(),
                      before ? WeekendShift.before : WeekendShift.nearest,
                      builtIn: false, country: activeCountry.code));
            },
            child: const Text('إضافة'),
          ),
        ]),
      ),
    ),
  );
}
