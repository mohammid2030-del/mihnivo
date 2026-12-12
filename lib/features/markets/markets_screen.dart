import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/format.dart';
import '../../core/theme.dart';
import '../../domain/payroll.dart';
import '../../core/country.dart';
import '../../services/markets.dart';
import '../../state/providers.dart';
import '../../widgets/common.dart';

class MarketsScreen extends ConsumerStatefulWidget {
  const MarketsScreen({super.key});
  @override
  ConsumerState<MarketsScreen> createState() => _MarketsScreenState();
}

class _MarketsScreenState extends ConsumerState<MarketsScreen> {
  int _region = 0;
  int _karat = 24;

  static const _tips = [
    ('صندوق الطوارئ أولًا', 'ادّخر ما يغطي 3 إلى 6 أشهر من مصاريفك في حساب سهل السحب قبل أي استثمار.', 'مبدأ أساسي في التخطيط المالي'),
    ('صكوك «صح» الحكومية', 'ادخار حكومي متوافق مع الشريعة بعائد ثابت معروف مسبقًا، يبدأ من 1,000 ريال، وبلغ عائد إصدار ديسمبر 2026 نسبة 5.70% سنويًا.', 'وزارة المالية · المركز الوطني لإدارة الدين'),
    ('صناديق أسواق النقد والمرابحة', 'مخاطرها منخفضة وسيولتها عالية، ومناسبة للمبالغ التي تحتاجها خلال سنة أو سنتين.', 'متوفرة لدى شركات الاستثمار المرخّصة'),
    ('قاعدة 50/30/20', 'نصف راتبك للاحتياجات، و30% للرغبات، و20% للادخار والاستثمار. مخطط الراتب في مهنيفو يحسبها لك.', 'قاعدة ميزانية شائعة'),
  ];

  Future<void> _openSite(String url) async {
    var ok = false;
    try {
      ok = await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
    } catch (_) {}
    if (!ok && mounted) toast(context, 'تعذّر فتح الموقع');
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final now = watchNow(ref);
    final data = ref.watch(marketDataProvider);
    final md = data.valueOrNull;
    final list = markets.where((m) => _region == 0 || (_region == 1 ? m.gulf : !m.gulf)).toList();
    final g = md?.gold;
    // السعر محفوظ بالريال (3.75 للدولار) ويُحوّل لعملة الدولة المختارة بسعر ربطها بالدولار
    final gold = g == null ? null : g.gram24Sar * _karat / 24 * activeCountry.usdPeg / 3.75;
    final fresh = g == null ? null : goldFreshness(g, now);

    return Scaffold(
      body: GlowBackground(
        color: AppColors.amber,
        child: SafeArea(
          child: RefreshIndicator(
            onRefresh: () => ref.refresh(marketDataProvider.future),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
              children: [
                ScreenHeader(
                  title: 'الأسواق والمال',
                  subtitle: 'كل الأوقات ${activeCountry.tzLabel}',
                  trailing: SquareButton(icon: Icons.refresh, label: 'تحديث', onTap: () => ref.invalidate(marketDataProvider)),
                ),
                const SizedBox(height: 12),
                Segmented(labels: const ['الكل', 'الخليج', 'العالمية'], index: _region, onChanged: (i) => setState(() => _region = i)),
                const SizedBox(height: 12),
                CardList(children: [
                  for (var i = 0; i < list.length; i++)
                    Builder(builder: (_) {
                      final m = list[i];
                      final st = marketStatus(m, now);
                      final until = st.nextChange.difference(now);
                      final when = until.inHours < 24
                          ? 'بعد ${until.inHours > 0 ? '${until.inHours} س' : '${until.inMinutes} د'}'
                          : weekdayName(st.nextChange);
                      return Container(
                        constraints: const BoxConstraints(minHeight: 66),
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        decoration: BoxDecoration(border: i == list.length - 1 ? null : Border(bottom: BorderSide(color: p.divider))),
                        child: Row(children: [
                          Container(
                            width: 44,
                            height: 44,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(color: p.card, borderRadius: BorderRadius.circular(12), border: Border.all(color: p.border)),
                            child: Text(m.code, style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: p.sub)),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text(m.name, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                              Text(st.hoursLocal, textDirection: TextDirection.ltr, style: TextStyle(fontSize: 11, color: p.muted)),
                            ]),
                          ),
                          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                            InkWell(
                              borderRadius: BorderRadius.circular(6),
                              onTap: () => _openSite(m.site),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(vertical: 2),
                                child: Row(mainAxisSize: MainAxisSize.min, children: [
                                  Text(m.indexName, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: p.blueSoft)),
                                  const SizedBox(width: 3),
                                  Icon(Icons.open_in_new, size: 13, color: p.blueSoft),
                                ]),
                              ),
                            ),
                            const SizedBox(height: 2),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                              decoration: BoxDecoration(
                                color: (st.open ? AppColors.green : p.red).withAlpha(30),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(st.open ? 'مفتوح · يغلق $when' : 'مغلق · يفتح $when',
                                  style: TextStyle(fontSize: 10, color: st.open ? p.greenSoft : p.red)),
                            ),
                          ]),
                        ]),
                      );
                    }),
                ]),
                const SizedBox(height: 12),
                GlassCard(
                  radius: 22,
                  color: AppColors.amber.withAlpha(20),
                  borderColor: AppColors.amber.withAlpha(64),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('سعر الذهب · ${activeCountry.currencyName} للغرام', style: TextStyle(fontSize: 12, color: p.amberSoft)),
                    Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
                      Text(gold == null ? (data.isLoading ? '...' : '—') : money(gold),
                          style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700)),
                      const SizedBox(width: 6),
                      Text('عيار $_karat', style: TextStyle(fontSize: 12, color: p.amberSoft)),
                    ]),
                    const SizedBox(height: 10),
                    Row(children: [
                      for (final k in const [24, 22, 21, 18])
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 3),
                            child: InkWell(
                              borderRadius: BorderRadius.circular(10),
                              onTap: () => setState(() => _karat = k),
                              child: Container(
                                height: 36,
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  color: k == _karat ? AppColors.amber : Colors.transparent,
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(color: k == _karat ? AppColors.amber : AppColors.amber.withAlpha(64)),
                                ),
                                child: Text('$k', style: TextStyle(fontWeight: FontWeight.w600, color: k == _karat ? const Color(0xFF0A1428) : p.amberSoft)),
                              ),
                            ),
                          ),
                        ),
                    ]),
                    const SizedBox(height: 8),
                    Text(
                      g == null
                          ? (data.isLoading ? 'جارٍ التحميل' : 'تعذّر جلب السعر ولا يوجد سعر محفوظ. اسحب للتحديث.')
                          : switch (fresh) {
                              0 => 'محدّث ${timeLabel(g.at)} · المصدر: xaus.com (سعر فوري تقريبي)',
                              1 => 'غير متصل · آخر سعر محفوظ ${timeLabel(g.at)} · xaus.com',
                              _ => 'سعر قديم من ${dayMonth(g.at)} ${timeLabel(g.at)} · تحقق قبل أي قرار',
                            },
                      style: TextStyle(fontSize: 10, color: fresh == 2 ? p.red : p.muted),
                    ),
                    Text('سعر السوق العالمي للمعدن فقط، ولا يشمل المصنعية أو ضريبة القيمة المضافة.',
                        style: TextStyle(fontSize: 10, color: p.muted)),
                  ]),
                ),
                const SizedBox(height: 18),
                const Text('استثمر بأمان', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
                Text('خيارات منخفضة المخاطر، بالترتيب المقترح', style: TextStyle(fontSize: 12, color: p.muted)),
                const SizedBox(height: 10),
                for (final i in [for (var k = 0; k < _tips.length; k++) if (k != 1 || activeCountry.code == 'SA') k])
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: GlassCard(
                      radius: 20,
                      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Container(
                          width: 28,
                          height: 28,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(color: AppColors.blue.withAlpha(46), shape: BoxShape.circle),
                          child: Text('${i + 1}', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: p.blueSoft)),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(_tips[i].$1, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
                            const SizedBox(height: 4),
                            Text(_tips[i].$2, style: TextStyle(fontSize: 13, height: 1.6, color: p.sub)),
                            const SizedBox(height: 4),
                            Text(_tips[i].$3, style: TextStyle(fontSize: 10, color: p.blueSoft)),
                          ]),
                        ),
                      ]),
                    ),
                  ),
                Text(
                  'لا يوجد استثمار بلا مخاطرة إطلاقًا. هذه معلومات تثقيفية عامة وليست توصية استثمارية. قيم المؤشرات تُعرض من مواقع الأسواق الرسمية، وأوقات التداول محسوبة محليًا ولا تشمل العطل الاستثنائية.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 10, height: 1.6, color: p.muted),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
