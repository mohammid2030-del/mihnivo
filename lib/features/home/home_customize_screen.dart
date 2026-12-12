import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme.dart';
import '../../state/providers.dart';
import '../../widgets/common.dart';

/// أسماء بطاقات الرئيسية القابلة للتخصيص.
const homeCardLabels = {
  'pay': ('الراتب ودخل اليوم', Icons.account_balance_wallet_outlined),
  'next': ('المناوبة القادمة', Icons.event_outlined),
  'week': ('ساعات هذا الأسبوع', Icons.bar_chart_rounded),
  'tip': ('الاقتراح الذكي', Icons.auto_awesome),
};

class HomeCustomizeScreen extends ConsumerWidget {
  const HomeCustomizeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.pal;
    final prefs = ref.watch(prefsProvider).valueOrNull ?? const Prefs();
    final pn = ref.read(prefsProvider.notifier);
    final order = prefs.homeOrder;
    final hidden = prefs.homeHidden.toSet();

    return Scaffold(
      body: SafeArea(
        child: Column(children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(20, 16, 20, 4),
            child: ScreenHeader(title: 'تخصيص الرئيسية', back: true),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Text('اسحب لإعادة الترتيب، وأوقف ما لا تريد رؤيته. بطاقة الدوام تبقى دائمًا في الأعلى.',
                style: TextStyle(fontSize: 13, color: p.muted, height: 1.6)),
          ),
          const SizedBox(height: 12),
          Expanded(
            child: ReorderableListView(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
              buildDefaultDragHandles: false,
              onReorder: (from, to) {
                final list = [...order];
                if (to > from) to--;
                list.insert(to, list.removeAt(from));
                pn.save(prefs.copyWith(homeOrder: list));
              },
              children: [
                for (var i = 0; i < order.length; i++)
                  Padding(
                    key: ValueKey(order[i]),
                    padding: const EdgeInsets.only(bottom: 10),
                    child: GlassCard(
                      radius: 18,
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      child: Row(children: [
                        ReorderableDragStartListener(
                          index: i,
                          child: Padding(
                            padding: const EdgeInsets.all(8),
                            child: Icon(Icons.drag_indicator, color: p.muted, semanticLabel: 'اسحب للترتيب'),
                          ),
                        ),
                        Icon(homeCardLabels[order[i]]?.$2 ?? Icons.circle_outlined, color: p.blueSoft, size: 20),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(homeCardLabels[order[i]]?.$1 ?? order[i],
                              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: hidden.contains(order[i]) ? p.muted : null)),
                        ),
                        AppSwitch(
                          label: homeCardLabels[order[i]]?.$1 ?? order[i],
                          value: !hidden.contains(order[i]),
                          onChanged: (v) {
                            final h = {...hidden};
                            v ? h.remove(order[i]) : h.add(order[i]);
                            pn.save(prefs.copyWith(homeHidden: h.toList()));
                          },
                        ),
                      ]),
                    ),
                  ),
              ],
            ),
          ),
        ]),
      ),
    );
  }
}
