import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/format.dart';
import '../../core/theme.dart';
import '../../domain/assistant.dart';
import '../../domain/balance.dart';
import '../../state/providers.dart';
import '../../widgets/common.dart';
import '../registry.dart';

Color bandColor(int score) =>
    score >= 80 ? AppColors.green : (score >= 60 ? AppColors.blue : (score >= 40 ? AppColors.amber : const Color(0xFFEF5A5A)));

class BalanceScreen extends ConsumerWidget {
  const BalanceScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.pal;
    final r = ref.watch(balanceProvider);
    final insights = ref.watch(insightsProvider).where((i) => i.kind == InsightKind.rest || i.kind == InsightKind.leave).toList();

    if (r == null) {
      return const Scaffold(
        body: SafeArea(
          child: Padding(
            padding: EdgeInsets.all(20),
            child: Column(children: [ScreenHeader(title: 'التوازن بين العمل والحياة'), Spacer(), Text('أكمل إعداد جدول دوامك أولًا.'), Spacer()]),
          ),
        ),
      );
    }
    final color = bandColor(r.score);

    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
          children: [
            const ScreenHeader(title: 'التوازن بين العمل والحياة', subtitle: 'آخر 4 أسابيع والأسبوعين القادمين'),
            const SizedBox(height: 14),
            GlassCard(
              child: Row(children: [
                ProgressRing(
                  progress: r.score / 100,
                  size: 118,
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Text('${r.score}', style: TextStyle(fontSize: 34, fontWeight: FontWeight.w700, color: color)),
                    Text('من 100', style: TextStyle(fontSize: 11, color: p.muted)),
                  ]),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Pill(r.band, color: color),
                    const SizedBox(height: 10),
                    Text('${r.restDays} يوم راحة · ${hoursLabel(r.weeklyAvg)} أسبوعيًا',
                        style: TextStyle(fontSize: 13, color: p.sub, height: 1.6)),
                    Text('${r.nights} مناوبة ليلية · أطول سلسلة ${r.maxStreak} أيام', style: TextStyle(fontSize: 13, color: p.sub, height: 1.6)),
                  ]),
                ),
              ]),
            ),
            if (insights.isNotEmpty) ...[
              const SizedBox(height: 16),
              const SectionLabel('توصيات'),
              for (final i in insights) InsightCard(insight: i),
            ],
            const SizedBox(height: 16),
            const SectionLabel('طريقة الاحتساب'),
            GlassCard(
              child: Column(children: [
                for (final c in r.components) ...[
                  _Component(c: c),
                  if (c != r.components.last) Divider(color: p.divider, height: 22),
                ],
              ]),
            ),
            for (final e in r.excluded)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Row(children: [
                  Icon(Icons.info_outline, size: 15, color: p.muted),
                  const SizedBox(width: 6),
                  Expanded(child: Text(e, style: TextStyle(fontSize: 12, color: p.muted))),
                ]),
              ),
            const SizedBox(height: 10),
            Text(
              'المؤشر = مجموع نقاط المكونات المتاحة ÷ مجموع حدودها القصوى × 100. المكونات التي لا تتوفر لها بيانات لا تُحسب ولا تُفترض.'
              '${r.hoursFromSchedule ? ' لا يوجد حضور مسجل خلال الفترة، فاستُخدمت ساعات الجدول.' : ''}\n'
              'هذا المؤشر أداة توعوية مبنية على بياناتك المسجلة، وليس تشخيصًا طبيًا أو تقييمًا رسميًا لصحتك.',
              style: TextStyle(fontSize: 11.5, color: p.muted, height: 1.7),
            ),
          ],
        ),
      ),
    );
  }
}

class _Component extends StatelessWidget {
  const _Component({required this.c});
  final BalanceComponent c;
  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final col = c.ratio >= 0.8 ? AppColors.green : (c.ratio >= 0.5 ? AppColors.amber : const Color(0xFFEF5A5A));
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        Expanded(child: Text(c.label, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600))),
        Text('${c.points.toStringAsFixed(c.points == c.points.roundToDouble() ? 0 : 1)} / ${c.max.toStringAsFixed(0)}',
            style: const TextStyle(fontWeight: FontWeight.w700)),
      ]),
      const SizedBox(height: 2),
      Text(c.value, style: TextStyle(fontSize: 12.5, color: p.sub)),
      const SizedBox(height: 6),
      ClipRRect(
        borderRadius: BorderRadius.circular(4),
        child: LinearProgressIndicator(value: c.ratio, minHeight: 6, backgroundColor: p.track, valueColor: AlwaysStoppedAnimation(col)),
      ),
      const SizedBox(height: 4),
      Text(c.rule, style: TextStyle(fontSize: 11, color: p.muted)),
    ]);
  }
}

/// بطاقة توصية واحدة مع زر إخفاء.
class InsightCard extends ConsumerWidget {
  const InsightCard({super.key, required this.insight, this.compact = false});
  final Insight insight;
  final bool compact;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.pal;
    final color = Color(insight.kind.color);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: GlassCard(
        padding: const EdgeInsets.fromLTRB(14, 12, 6, 12),
        onTap: insight.featureId == null ? null : () => openFeature(context, ref, featureById(insight.featureId!)),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(
            margin: const EdgeInsets.only(top: 2),
            width: 30,
            height: 30,
            decoration: BoxDecoration(color: color.withAlpha(40), borderRadius: BorderRadius.circular(10)),
            child: Icon(Icons.auto_awesome, size: 16, color: color),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(insight.title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
              const SizedBox(height: 3),
              Text(insight.body, style: TextStyle(fontSize: 13, color: p.sub, height: 1.55)),
            ]),
          ),
          IconButton(
            tooltip: 'إخفاء لمدة أسبوعين',
            visualDensity: VisualDensity.compact,
            icon: Icon(Icons.close, size: 18, color: p.muted),
            onPressed: () {
              final n = ref.read(assistantStateProvider.notifier);
              n.save(n.current.dismiss(insight.key, DateTime.now()));
            },
          ),
        ]),
      ),
    );
  }
}
