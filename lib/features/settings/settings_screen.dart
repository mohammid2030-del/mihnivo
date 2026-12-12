import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme.dart';
import '../../data/cities.dart';
import '../../services/notifications.dart';
import '../../state/providers.dart';
import '../../widgets/common.dart';
import '../onboarding/setup_screen.dart';
import '../salary/salary_setup_screen.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  Future<void> _confirmWipe(BuildContext context, WidgetRef ref) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('حذف جميع البيانات؟'),
        content: const Text('سيتم حذف نمط الدوام والراتب وكل سجلات الحضور من هذا الجهاز نهائيًا.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('إلغاء')),
          TextButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('حذف', style: TextStyle(color: AppColors.red)),
          ),
        ],
      ),
    );
    if (ok == true) await ref.read(profileProvider.notifier).wipeAll();
  }

  Future<void> _pickCity(BuildContext context, WidgetRef ref, Prefs prefs) async {
    final i = await showModalBottomSheet<int>(
      context: context,
      backgroundColor: const Color(0xFF111C33),
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: ListView.builder(
          itemCount: cities.length,
          itemBuilder: (_, i) => ListTile(
            title: Text(cities[i].name),
            trailing: i == prefs.cityIndex ? const Icon(Icons.check, color: AppColors.blue) : null,
            onTap: () => Navigator.pop(c, i),
          ),
        ),
      ),
    );
    if (i != null) await ref.read(prefsProvider.notifier).update(prefs.copyWith(cityIndex: i));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(profileProvider).valueOrNull;
    final prefs = ref.watch(prefsProvider).valueOrNull ?? const Prefs();
    final salary = ref.watch(salaryProvider).valueOrNull?.config;
    final scheduled = ref.watch(notificationSyncProvider).valueOrNull;
    final name = profile?.name ?? '';
    final prefsN = ref.read(prefsProvider.notifier);

    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
        children: [
          const Text('الإعدادات', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
          const SizedBox(height: 14),
          GlassCard(
            child: Row(children: [
              CircleAvatar(
                radius: 26,
                backgroundColor: const Color(0x2E3D8BFF),
                child: Text(
                  name.isEmpty ? 'م' : name.characters.first,
                  style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: AppColors.blueSoft),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(name.isEmpty ? 'بدون اسم' : name, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                  const Text('باقة مجانية · بياناتك على جهازك فقط', style: TextStyle(fontSize: 12, color: AppColors.muted)),
                ]),
              ),
            ]),
          ),
          const SectionLabel('العمل'),
          GlassCard(
            padding: EdgeInsets.zero,
            child: Column(children: [
              ListTile(
                leading: const Icon(Icons.calendar_month_outlined, color: AppColors.blueSoft),
                title: const Text('نمط الدوام والاسم'),
                subtitle: Text(profile?.pattern?.summary ?? '', style: const TextStyle(color: AppColors.muted, fontSize: 12)),
                trailing: const Icon(Icons.chevron_left, color: AppColors.muted),
                onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const SetupScreen(editing: true))),
              ),
              const Divider(height: 1, color: AppColors.divider),
              ListTile(
                leading: const Icon(Icons.account_balance_wallet_outlined, color: AppColors.blueSoft),
                title: const Text('الراتب والبدلات'),
                subtitle: Text(
                  salary == null ? 'غير مُدخل' : 'يُصرف يوم ${salary.payday} من كل شهر',
                  style: const TextStyle(color: AppColors.muted, fontSize: 12),
                ),
                trailing: const Icon(Icons.chevron_left, color: AppColors.muted),
                onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const SalarySetupScreen())),
              ),
              const Divider(height: 1, color: AppColors.divider),
              ListTile(
                leading: const Icon(Icons.location_on_outlined, color: AppColors.blueSoft),
                title: const Text('المدينة (لأوقات الصلاة)'),
                subtitle: Text(prefs.city.name, style: const TextStyle(color: AppColors.muted, fontSize: 12)),
                trailing: const Icon(Icons.chevron_left, color: AppColors.muted),
                onTap: () => _pickCity(context, ref, prefs),
              ),
            ]),
          ),
          const SectionLabel('التذكيرات'),
          GlassCard(
            padding: EdgeInsets.zero,
            child: Column(children: [
              SwitchListTile(
                value: prefs.notifyShift,
                activeColor: AppColors.green,
                title: const Text('تذكير قبل الدوام وعند نهايته'),
                subtitle: Text('قبل البداية بـ ${prefs.shiftLeadMinutes} دقيقة', style: const TextStyle(color: AppColors.muted, fontSize: 12)),
                onChanged: (v) => prefsN.update(prefs.copyWith(notifyShift: v)),
              ),
              if (prefs.notifyShift)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                  child: Segmented(
                    labels: const ['15 د', '30 د', '60 د'],
                    index: prefs.shiftLeadMinutes <= 15 ? 0 : (prefs.shiftLeadMinutes <= 30 ? 1 : 2),
                    onChanged: (i) => prefsN.update(prefs.copyWith(shiftLeadMinutes: const [15, 30, 60][i])),
                  ),
                ),
              const Divider(height: 1, color: AppColors.divider),
              SwitchListTile(
                value: prefs.notifyPrayer,
                activeColor: AppColors.green,
                title: const Text('تذكير بالصلاة أثناء الدوام'),
                subtitle: const Text('قبل الصلاة بـ 10 دقائق', style: TextStyle(color: AppColors.muted, fontSize: 12)),
                onChanged: (v) => prefsN.update(prefs.copyWith(notifyPrayer: v)),
              ),
            ]),
          ),
          if (scheduled != null && scheduled > 0)
            Padding(
              padding: const EdgeInsets.fromLTRB(6, 8, 6, 0),
              child: Text('$scheduled تذكير مجدول للأيام السبعة القادمة', style: const TextStyle(fontSize: 11, color: AppColors.muted)),
            ),
          const SectionLabel('الخصوصية والأمان'),
          GlassCard(
            padding: EdgeInsets.zero,
            child: Column(children: [
              const ListTile(
                leading: Icon(Icons.lock_outline, color: AppColors.greenSoft),
                title: Text('البيانات مشفّرة على جهازك'),
                subtitle: Text('SQLCipher · المفتاح محفوظ في خزنة النظام', style: TextStyle(color: AppColors.muted, fontSize: 12)),
              ),
              const Divider(height: 1, color: AppColors.divider),
              ListTile(
                leading: const Icon(Icons.delete_outline, color: AppColors.red),
                title: const Text('حذف جميع البيانات', style: TextStyle(color: AppColors.red)),
                onTap: () => _confirmWipe(context, ref),
              ),
            ]),
          ),
          const SizedBox(height: 20),
          const Center(
            child: Text('Mihnivo 0.2.0', textDirection: TextDirection.ltr, style: TextStyle(fontSize: 11, color: Color(0xFF5B6779))),
          ),
        ],
      ),
    );
  }
}
