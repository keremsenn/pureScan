import 'package:flutter/material.dart';
import 'package:pure_scan/core/constants/app_constants.dart';
import 'package:pure_scan/core/theme/app_theme.dart';
import 'package:pure_scan/shared/widgets/redaction_mark.dart';

class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key});

  static const _parts = [
    (
      Icons.picture_as_pdf_outlined,
      'PDF düzenleme',
      'PDFBox ve PDFium, işaretlediğiniz yazı ve resimleri PDF\'in içinden siler ve sonucu kontrol eder.',
    ),
    (
      Icons.document_scanner_outlined,
      'Belge tarama',
      'Google ML Kit, taramada kağıdın kenarlarını bulur ve eğik çekilen sayfayı düzeltir. Tarama telefonda yapılır.',
    ),
    (
      Icons.phone_android,
      'Uygulama altyapısı',
      'Uygulama Google\'ın Flutter altyapısıyla yazıldı.',
    ),
    (
      Icons.text_fields,
      'Yazı tipi',
      'Ekrandaki yazılar IBM Plex yazı tipiyle gösterilir.',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Hakkında')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(
          AppSpace.md,
          AppSpace.xs,
          AppSpace.md,
          AppSpace.xl,
        ),
        children: [
          const Row(
            children: [
              RedactionMark(width: 22, height: 10, color: AppTheme.accent),
              SizedBox(width: AppSpace.xs),
              Text(AppConstants.appName),
            ],
          ),
          const SizedBox(height: AppSpace.xxs),
          Text('Sürüm ${AppConstants.appVersion}', style: AppTheme.mono),
          const SizedBox(height: AppSpace.md),
          Text(
            'PureScan, bir belgeyi paylaşmadan önce içindeki kişisel bilgileri '
            'kalıcı olarak silmenizi sağlar. Tüm işlemler telefonunuzda yapılır; '
            'belgeleriniz hiçbir sunucuya gönderilmez.',
            style: text.bodyMedium?.copyWith(color: AppTheme.inkSecondary),
          ),
          const SizedBox(height: AppSpace.lg),
          Text('Neyle yapıldı', style: text.titleMedium),
          const SizedBox(height: AppSpace.xs),
          Text(
            'PureScan, herkesin ücretsiz kullanabildiği açık kaynak yazılımlarla '
            'geliştirildi. Başlıcaları:',
            style: text.bodySmall?.copyWith(color: AppTheme.inkSecondary),
          ),
          const SizedBox(height: AppSpace.sm),
          Card(
            child: Column(
              children: [
                for (final (i, part) in _parts.indexed) ...[
                  if (i > 0) const Divider(indent: 56),
                  ListTile(
                    leading: Icon(part.$1, color: AppTheme.accent),
                    title: Text(part.$2),
                    subtitle: Text(part.$3),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: AppSpace.lg),
          Center(
            child: TextButton(
              onPressed: () => showLicensePage(
                context: context,
                applicationName: AppConstants.appName,
                applicationVersion: AppConstants.appVersion,
              ),
              child: Text(
                'Tüm lisans metinleri',
                style: text.bodySmall?.copyWith(color: AppTheme.inkMuted),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
