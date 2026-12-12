import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme.dart';
import '../../state/providers.dart';
import '../../widgets/common.dart';
import '../registry.dart';

/// المزيد: أدواتي (البحث، المفضلة، آخر المستخدم، كل الأدوات) + الخزنة والباقات والإعدادات.
class MoreHub extends ConsumerStatefulWidget {
  const MoreHub({super.key});
  @override
  ConsumerState<MoreHub> createState() => _MoreHubState();
}

class _MoreHubState extends ConsumerState<MoreHub> {
  final _q = TextEditingController();

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  bool _match(Feature f, String q) {
    if (q.isEmpty) return true;
    final hay = '${f.title} ${f.subtitle} ${f.keywords.join(' ')}'.toLowerCase();
    return q.toLowerCase().split(' ').where((w) => w.isNotEmpty).every(hay.contains);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final ui = ref.watch(uiProvider).valueOrNull ?? const UiState();
    final q = _q.text.trim();
    final results = features.where((f) => _match(f, q)).toList();
    final favs = [for (final id in ui.favorites) if (features.any((f) => f.id == id)) featureById(id)];
    final recent = [for (final id in ui.recent) if (features.any((f) => f.id == id)) featureById(id)];

    Widget row(Feature f, {bool last = false}) => ListRow(
          icon: f.icon,
          color: null,
          label: f.title,
          last: last,
          onTap: () => openFeature(context, ref, f),
          trailing: Row(mainAxisSize: MainAxisSize.min, children: [
            IconButton(
              tooltip: ui.favorites.contains(f.id) ? 'إزالة من المفضلة' : 'إضافة للمفضلة',
              onPressed: () => ref.read(uiProvider.notifier).toggleFavorite(f.id),
              icon: Icon(ui.favorites.contains(f.id) ? Icons.star_rounded : Icons.star_outline_rounded,
                  color: ui.favorites.contains(f.id) ? AppColors.amber : p.muted, size: 20),
            ),
            Icon(Icons.chevron_right, size: 18, color: p.muted),
          ]),
        );

    return SafeArea(
      bottom: false,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 110),
        children: [
          const ScreenHeader(title: 'المزيد', subtitle: 'أدواتي وكل أقسام مهنيفو', back: false),
          const SizedBox(height: 12),
          TextField(
            controller: _q,
            onChanged: (_) => setState(() {}),
            textInputAction: TextInputAction.search,
            decoration: InputDecoration(
              hintText: 'ابحث: راتب، إجازة، نوم، ذهب...',
              prefixIcon: const Icon(Icons.search),
              suffixIcon: q.isEmpty
                  ? null
                  : IconButton(tooltip: 'مسح', onPressed: () => setState(_q.clear), icon: const Icon(Icons.close)),
            ),
          ),
          if (q.isNotEmpty) ...[
            SectionLabel('النتائج (${results.length})'),
            if (results.isEmpty)
              GlassCard(child: Text('ما لقينا شيء باسم «$q»', style: TextStyle(color: p.muted)))
            else
              CardList(children: [for (var i = 0; i < results.length; i++) row(results[i], last: i == results.length - 1)]),
          ] else ...[
            if (favs.isNotEmpty) ...[
              const SectionLabel('المفضلة'),
              FeatureGrid(items: favs),
            ],
            if (recent.isNotEmpty) ...[
              const SectionLabel('آخر ما استخدمت'),
              FeatureGrid(items: recent.take(4).toList()),
            ],
            for (final (hub, title) in const [
              (Hub.work, 'دوامي'),
              (Hub.money, 'مالي'),
              (Hub.life, 'حياتي'),
              (Hub.more, 'الحساب والأمان'),
            ]) ...[
              SectionLabel(title),
              Builder(builder: (_) {
                final list = features.where((f) => f.hub == hub).toList();
                return CardList(children: [for (var i = 0; i < list.length; i++) row(list[i], last: i == list.length - 1)]);
              }),
            ],
          ],
        ],
      ),
    );
  }
}
