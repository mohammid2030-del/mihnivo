import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/format.dart';
import '../../core/theme.dart';
import '../../domain/assistant.dart';
import '../../state/providers.dart';
import '../../widgets/common.dart';
import 'balance_screen.dart';

class AssistantScreen extends ConsumerWidget {
  const AssistantScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.pal;
    final insights = ref.watch(insightsProvider);
    final all = ref.watch(allInsightsProvider);
    final st = ref.watch(assistantStateProvider).valueOrNull ?? const AssistantState();
    final prefs = ref.watch(prefsProvider).valueOrNull ?? const Prefs();
    final hiddenCount = all.length - insights.length;

    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
          children: [
            const ScreenHeader(title: 'المساعد الذكي', subtitle: 'تحليل محلي لدوامك وراتبك وإجازاتك ومصاريفك وأهدافك'),
            const SizedBox(height: 14),
            if (insights.isEmpty)
              GlassCard(
                child: Column(children: [
                  Icon(Icons.check_circle_outline, color: p.greenSoft, size: 36),
                  const SizedBox(height: 8),
                  const Text('لا توجد توصيات الآن', style: TextStyle(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 4),
                  Text('ستظهر هنا عندما يجد المساعد شيئًا يستحق انتباهك.', style: TextStyle(fontSize: 13, color: p.sub)),
                ]),
              )
            else
              for (final i in insights) InsightCard(insight: i),
            if (hiddenCount > 0)
              Text('$hiddenCount توصية مخفية (تعود بعد أسبوعين أو إذا تغيّر محتواها).', style: TextStyle(fontSize: 12, color: p.muted)),
            const SizedBox(height: 18),
            const SectionLabel('أنواع التوصيات'),
            CardList(children: [
              for (final k in InsightKind.values)
                ListRow(
                  label: k.label,
                  icon: Icons.circle,
                  iconColor: Color(k.color),
                  last: k == InsightKind.values.last,
                  trailing: AppSwitch(
                    label: k.label,
                    value: !st.disabled.contains(k),
                    onChanged: (v) {
                      final n = ref.read(assistantStateProvider.notifier);
                      n.save(n.current.toggle(k, v));
                    },
                  ),
                ),
            ]),
            const SizedBox(height: 18),
            const SectionLabel('بيانات تساعد المساعد'),
            CardList(children: [
              ListRow(
                label: 'تاريخ انتهاء عقد العمل',
                value: prefs.contractEnd == null ? 'غير محدد' : '${dayMonth(prefs.contractEnd!)} ${prefs.contractEnd!.year}',
                last: true,
                onTap: () async {
                  final now = DateTime.now();
                  final d = await showDatePicker(
                    context: context,
                    initialDate: prefs.contractEnd ?? DateTime(now.year + 1, now.month, now.day),
                    firstDate: DateTime(now.year - 1),
                    lastDate: DateTime(now.year + 10),
                    helpText: 'تاريخ انتهاء العقد',
                  );
                  if (d != null) {
                    await ref.read(prefsProvider.notifier).save(prefs.copyWith(contractEndMs: d.millisecondsSinceEpoch));
                  }
                },
              ),
            ]),
            if (prefs.contractEnd != null)
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton(
                  onPressed: () => ref.read(prefsProvider.notifier).save(prefs.copyWith(contractEndMs: 0)),
                  child: const Text('إزالة تاريخ العقد'),
                ),
              ),
            const SizedBox(height: 10),
            Text(
              'المساعد يعمل بقواعد واضحة داخل جهازك فقط، ولا يرسل أي بيانات. كل توصية مبنية على ما سجلته: '
              'الحضور، الجدول، الراتب والمستلم، الإجازات، مصاريف الدوام، المواعيد، الأهداف، والنوم. '
              'لإيقاف الإزعاج: أخفِ أي توصية أو أوقف نوعها بالكامل.',
              style: TextStyle(fontSize: 11.5, color: p.muted, height: 1.7),
            ),
          ],
        ),
      ),
    );
  }
}
