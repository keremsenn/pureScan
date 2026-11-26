import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:pure_scan/core/constants/app_constants.dart';
import 'package:pure_scan/core/theme/app_theme.dart';
import 'package:pure_scan/core/utils/file_utils.dart';
import 'package:pure_scan/shared/providers/document_session_provider.dart';
import 'package:pure_scan/shared/providers/settings_provider.dart';

class ReviewAndWarningScreen extends ConsumerStatefulWidget {
  const ReviewAndWarningScreen({super.key});

  @override
  ConsumerState<ReviewAndWarningScreen> createState() =>
      _ReviewAndWarningScreenState();
}

class _ReviewAndWarningScreenState
    extends ConsumerState<ReviewAndWarningScreen> {
  late final TextEditingController _fileNameController;
  bool _understandTradeOffs = false;

  @override
  void initState() {
    super.initState();

    _fileNameController = TextEditingController(
      text: ref.read(settingsProvider).defaultFileStem,
    );
  }

  @override
  void dispose() {
    _fileNameController.dispose();
    super.dispose();
  }

  void _startProcessing() {
    final sanitizedName = FileUtils.sanitizePdfFileName(
      _fileNameController.text,
    );
    context.pushReplacement('/processing', extra: sanitizedName);
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(documentSessionProvider);
    final pages = session.pages;
    final totalRedactions = session.totalRedactionsCount;
    final keepsPdf = session.canKeepAsPdf;
    final text = Theme.of(context).textTheme;
    final perPage = [
      for (int i = 0; i < pages.length; i++)
        if ((session.redactionsMap[pages[i].id] ?? const []).isNotEmpty)
          'Sayfa ${i + 1} · ${session.redactionsMap[pages[i].id]!.length}',
    ];

    return Scaffold(
      appBar: AppBar(title: const Text('Son kontrol')),
      body: Column(
        children: [
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(
                AppSpace.md,
                AppSpace.xs,
                AppSpace.md,
                AppSpace.lg,
              ),
              children: [
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(AppSpace.md),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('$totalRedactions alan', style: text.displaySmall),
                        const SizedBox(height: AppSpace.xxs),
                        Text(
                          'yeni dosyadan silinecek',
                          style: text.bodyMedium?.copyWith(
                            color: AppTheme.inkSecondary,
                          ),
                        ),
                        const SizedBox(height: AppSpace.md),
                        const Divider(),
                        const SizedBox(height: AppSpace.sm),
                        _buildSummaryRow('Toplam sayfa', '${pages.length}'),
                        const SizedBox(height: AppSpace.xs),
                        _buildSummaryRow(
                          'Yeni dosya',
                          keepsPdf
                              ? 'PDF olarak kalır'
                              : 'Görüntü olarak oluşur',
                        ),
                        const SizedBox(height: AppSpace.xs),
                        _buildSummaryRow('Orijinal belge', 'Değişmez'),
                        if (perPage.isNotEmpty) ...[
                          const SizedBox(height: AppSpace.sm),
                          Text(perPage.join('   '), style: AppTheme.mono),
                        ],
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: AppSpace.lg),
                _Notice(
                  color: AppTheme.danger,
                  title: 'Silinen bilgi geri getirilemez',
                  body:
                      '${AppConstants.permanentRedactionWarning} Aynı bilgi başka sayfalarda da geçiyorsa onları da işaretleyin.',
                ),
                const SizedBox(height: AppSpace.md),
                _Notice(
                  color: keepsPdf ? AppTheme.success : AppTheme.warning,
                  title: keepsPdf
                      ? 'Belge PDF olarak kalacak'
                      : 'Belge görüntü olarak oluşturulacak',
                  body: [
                    if (!keepsPdf && session.keepAsPdfBlocker != null)
                      '${session.keepAsPdfBlocker} PDF yapısı korunamıyor.',
                    keepsPdf
                        ? AppConstants.keepPdfNotice
                        : AppConstants.rasterizationTradeOffNotice,
                  ].join(' '),
                ),
                if (session.sourceFeatures?.droppedFeatureLabels.isNotEmpty ==
                    true) ...[
                  const SizedBox(height: AppSpace.md),
                  _Notice(
                    color: AppTheme.warning,
                    title: 'Yeni dosyaya taşınmayacak öğeler',
                    body: session.sourceFeatures!.droppedFeatureLabels.join(
                      '\n',
                    ),
                  ),
                ],
                const SizedBox(height: AppSpace.lg),
                Text('Dosya adı', style: text.titleSmall),
                const SizedBox(height: AppSpace.xxs),
                Text(
                  'Belgedeki kişisel bilgileri içermeyen bir ad kullanın.',
                  style: text.bodySmall,
                ),
                const SizedBox(height: AppSpace.xs),
                TextField(
                  controller: _fileNameController,
                  style: text.bodyLarge,
                  decoration: const InputDecoration(suffixText: '.pdf'),
                ),
                const SizedBox(height: AppSpace.md),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  value: _understandTradeOffs,
                  onChanged: (val) {
                    setState(() {
                      _understandTradeOffs = val ?? false;
                    });
                  },
                  title: Text(
                    keepsPdf
                        ? 'Yalnızca işaretlediğim yerlerin silineceğini anladım.'
                        : 'Yeni dosyada metin seçme, arama, formlar ve dijital imza olmayacağını anladım.',
                    style: text.bodyMedium,
                  ),
                ),
              ],
            ),
          ),
          DecoratedBox(
            decoration: const BoxDecoration(
              color: AppTheme.surface,
              border: Border(top: BorderSide(color: AppTheme.line)),
            ),
            child: Padding(
              padding: const EdgeInsets.all(AppSpace.md),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: _understandTradeOffs && pages.isNotEmpty
                      ? _startProcessing
                      : null,
                  child: const Text('Yeni PDF oluştur'),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSummaryRow(String label, String value) {
    final text = Theme.of(context).textTheme;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Text(
            label,
            style: text.bodyMedium?.copyWith(color: AppTheme.inkSecondary),
          ),
        ),
        const SizedBox(width: AppSpace.sm),
        Flexible(
          child: Text(value, textAlign: TextAlign.end, style: text.titleSmall),
        ),
      ],
    );
  }
}

class _Notice extends StatelessWidget {
  final Color color;
  final String title;
  final String body;

  const _Notice({required this.color, required this.title, required this.body});

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Container(
      decoration: BoxDecoration(
        border: Border(left: BorderSide(color: color, width: 3)),
      ),
      padding: const EdgeInsets.only(left: AppSpace.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: text.titleSmall?.copyWith(color: color)),
          const SizedBox(height: AppSpace.xxs),
          Text(
            body,
            style: text.bodySmall?.copyWith(color: AppTheme.inkSecondary),
          ),
        ],
      ),
    );
  }
}
