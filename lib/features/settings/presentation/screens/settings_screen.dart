import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:pure_scan/core/constants/app_constants.dart';
import 'package:pure_scan/core/security/temp_file_manager.dart';
import 'package:pure_scan/core/theme/app_theme.dart';
import 'package:pure_scan/shared/providers/document_session_provider.dart';
import 'package:pure_scan/shared/providers/settings_provider.dart';
import 'package:pure_scan/shared/widgets/redaction_mark.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  Future<void> _editFileName(BuildContext context, WidgetRef ref) async {
    final result = await showDialog<String>(
      context: context,
      builder: (_) =>
          _FileNameDialog(initial: ref.read(settingsProvider).defaultFileStem),
    );
    if (result != null) {
      await ref.read(settingsProvider.notifier).setDefaultFileName(result);
    }
  }

  Future<void> _clearTemp(BuildContext context, WidgetRef ref) async {
    final messenger = ScaffoldMessenger.of(context);
    if (ref.read(documentSessionProvider).sessionDir != null) {
      messenger.showSnackBar(
        const SnackBar(
          content: Text('Açık bir belge varken temizlik yapılamaz.'),
        ),
      );
      return;
    }
    await TempFileManager.performStartupCleanup();
    messenger.showSnackBar(
      const SnackBar(content: Text('Geçici dosyalar silindi.')),
    );
  }

  Future<void> _replayIntro(BuildContext context, WidgetRef ref) async {
    await ref.read(settingsProvider.notifier).setOnboardingSeen(false);
    if (context.mounted) context.go('/welcome');
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    final text = Theme.of(context).textTheme;

    Widget section(String title, List<Widget> children) => Padding(
      padding: const EdgeInsets.only(bottom: AppSpace.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(
              left: AppSpace.xxs,
              bottom: AppSpace.xs,
            ),
            child: Text(
              title,
              style: text.labelLarge?.copyWith(color: AppTheme.accent),
            ),
          ),
          Card(
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                for (final (i, child) in children.indexed) ...[
                  if (i > 0) const Divider(indent: 56),
                  child,
                ],
              ],
            ),
          ),
        ],
      ),
    );

    return Scaffold(
      appBar: AppBar(title: const Text('Ayarlar')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(
          AppSpace.md,
          AppSpace.xs,
          AppSpace.md,
          AppSpace.xl,
        ),
        children: [
          section('Belge', [
            ListTile(
              leading: const Icon(Icons.drive_file_rename_outline),
              title: const Text('Varsayılan dosya adı'),
              subtitle: Text(settings.defaultFileName, style: AppTheme.mono),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => _editFileName(context, ref),
            ),
          ]),
          section('Gizlilik', [
            ListTile(
              leading: const Icon(Icons.cleaning_services_outlined),
              title: const Text('Geçici dosyaları temizle'),
              subtitle: const Text(
                'Yarım kalan işlemlerden kalan kopyaları siler',
              ),
              onTap: () => _clearTemp(context, ref),
            ),
            const ListTile(
              leading: Icon(Icons.wifi_off_rounded),
              title: Text('İnternet kullanılmaz'),
              subtitle: Text(
                'Belgeler yalnızca telefonda işlenir, hiçbir sunucuya gönderilmez',
              ),
            ),
            const ListTile(
              leading: Icon(Icons.screenshot_monitor_outlined),
              title: Text('Ekran görüntüsü engelli'),
              subtitle: Text(
                'Belge içeriği ekran görüntüsünde, ekran kaydında ve son uygulamalarda görünmez',
              ),
            ),
          ]),
          section('Uygulama', [
            ListTile(
              leading: const Icon(Icons.replay),
              title: const Text('Tanıtımı yeniden göster'),
              onTap: () => _replayIntro(context, ref),
            ),
            ListTile(
              leading: const Icon(Icons.info_outline),
              title: const Text('Hakkında'),
              subtitle: const Text('Sürüm ve kullanılan teknolojiler'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => context.push('/about'),
            ),
          ]),
          const SizedBox(height: AppSpace.md),
          Center(
            child: Column(
              children: [
                const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    RedactionMark(width: 18, height: 8, color: AppTheme.accent),
                    SizedBox(width: AppSpace.xs),
                    Text(AppConstants.appName),
                  ],
                ),
                const SizedBox(height: AppSpace.xxs),
                Text('Sürüm ${AppConstants.appVersion}', style: text.bodySmall),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _FileNameDialog extends StatefulWidget {
  final String initial;

  const _FileNameDialog({required this.initial});

  @override
  State<_FileNameDialog> createState() => _FileNameDialogState();
}

class _FileNameDialogState extends State<_FileNameDialog> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.initial,
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Varsayılan dosya adı'),
      content: TextField(
        controller: _controller,
        autofocus: true,
        decoration: const InputDecoration(suffixText: '.pdf'),
        onSubmitted: (v) => Navigator.pop(context, v),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Vazgeç'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, _controller.text),
          child: const Text('Kaydet'),
        ),
      ],
    );
  }
}
