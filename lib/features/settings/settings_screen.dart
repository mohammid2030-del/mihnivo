import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme.dart';
import '../../state/providers.dart';
import '../../widgets/common.dart';
import '../onboarding/setup_screen.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  Future<void> _confirmWipe(BuildContext context, WidgetRef ref) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('حذف جميع البيانات؟'),
        content: const Text('سيتم حذف نمط الدوام وكل سجلات الحضور من هذا الجهاز نهائيًا.'),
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

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(profileProvider).valueOrNull;
    final name = profile?.name ?? '';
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
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const SetupScreen(editing: true)),
                ),
              ),
            ]),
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
            child: Text('Mihnivo 0.1.0', textDirection: TextDirection.ltr, style: TextStyle(fontSize: 11, color: Color(0xFF5B6779))),
          ),
        ],
      ),
    );
  }
}
