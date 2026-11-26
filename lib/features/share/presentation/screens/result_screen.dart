import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:pdfx/pdfx.dart';
import 'package:pure_scan/core/constants/app_constants.dart';
import 'package:pure_scan/core/security/privacy_logger.dart';
import 'package:pure_scan/core/theme/app_theme.dart';
import 'package:pure_scan/core/utils/file_utils.dart';
import 'package:pure_scan/shared/models/verification_report.dart';
import 'package:pure_scan/shared/providers/document_session_provider.dart';
import 'package:pure_scan/shared/providers/processing_provider.dart';
import 'package:pure_scan/shared/services/share_guard_service.dart';

class ResultScreen extends ConsumerStatefulWidget {
  const ResultScreen({super.key});

  @override
  ConsumerState<ResultScreen> createState() => _ResultScreenState();
}

class _ResultScreenState extends ConsumerState<ResultScreen> {
  bool _isSharing = false;
  PdfController? _pdfController;

  @override
  void initState() {
    super.initState();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _initPdfController();
    });
  }

  void _initPdfController() {
    final report = ref.read(processingProvider).verificationReport;
    if (report != null && report.isPassed && mounted) {
      setState(() {
        _pdfController = PdfController(
          document: PdfDocument.openFile(report.finalPdfPath),
        );
      });
    }
  }

  @override
  void dispose() {
    _pdfController?.dispose();
    super.dispose();
  }

  void _snack(String text, [Color? color]) {
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(text), backgroundColor: color));
  }

  Future<void> _handleShare(VerificationReport report) async {
    setState(() => _isSharing = true);
    try {
      final outcome = await ShareGuardService.shareVerifiedPdf(report: report);

      switch (outcome) {
        case ShareOutcome.shared:
          _snack('Paylaşım ekranında bir hedef seçildi.', AppTheme.success);
        case ShareOutcome.dismissed:
          _snack('Paylaşım iptal edildi.');
        case ShareOutcome.unknown:
          break;
      }
    } on ShareBlockedException catch (e) {
      PrivacyLogger.logError('SHARE_BLOCKED', e);
      _snack(e.message, AppTheme.danger);
    } catch (e) {
      PrivacyLogger.logError('SHARE_FAILED', e);
      _snack('Paylaşım yapılamadı.', AppTheme.danger);
    } finally {
      if (mounted) setState(() => _isSharing = false);
    }
  }

  Future<void> _handleSave(VerificationReport report) async {
    setState(() => _isSharing = true);
    try {
      final saved = await ShareGuardService.saveVerifiedPdf(report: report);
      if (saved) {
        _snack('Temiz dosya seçtiğiniz konuma kaydedildi.', AppTheme.success);
      }
    } on ShareBlockedException catch (e) {
      _snack(e.message, AppTheme.danger);
    } catch (e) {
      PrivacyLogger.logError('SAVE_FAILED', e);
      _snack('Dosya kaydedilemedi.', AppTheme.danger);
    } finally {
      if (mounted) setState(() => _isSharing = false);
    }
  }

  Future<void> _handleNewScan() async {
    _pdfController?.dispose();
    _pdfController = null;
    await ref.read(documentSessionProvider.notifier).cancelSession();
    ref.read(processingProvider.notifier).reset();
    if (!mounted) return;
    context.go('/');
  }

  @override
  Widget build(BuildContext context) {
    final report = ref.watch(processingProvider).verificationReport;
    final text = Theme.of(context).textTheme;

    if (report == null || !report.isPassed) {
      return Scaffold(
        appBar: AppBar(title: const Text('Dosya hazır değil')),
        body: Padding(
          padding: const EdgeInsets.all(AppSpace.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Dosya kontrolden geçmedi', style: text.headlineSmall),
              const SizedBox(height: AppSpace.xs),
              Text(
                'Hiçbir dosya kaydedilmedi veya paylaşılmadı.',
                style: text.bodyMedium?.copyWith(color: AppTheme.inkSecondary),
              ),
              const SizedBox(height: AppSpace.lg),
              FilledButton(
                onPressed: () => context.go('/'),
                child: const Text('Ana ekrana dön'),
              ),
            ],
          ),
        ),
      );
    }

    final rasterized = report.rasterizedPageNumbers;
    final notes = [
      AppConstants.postVerificationAdvisory,
      if (rasterized.isNotEmpty)
        'Sayfa ${rasterized.join(', ')} güvenle düzenlenemediği için görüntüye çevrildi.',
      ?report.modeNote,
    ].join(' ');

    return Scaffold(
      appBar: AppBar(
        title: const Text('Temiz dosya'),
        actions: [
          TextButton(
            onPressed: _isSharing ? null : _handleNewScan,
            child: const Text('Yeni belge'),
          ),
          const SizedBox(width: AppSpace.xs),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpace.md,
              0,
              AppSpace.md,
              AppSpace.sm,
            ),
            child: Text(
              notes,
              style: text.bodySmall?.copyWith(
                color: rasterized.isNotEmpty || report.modeNote != null
                    ? AppTheme.warning
                    : AppTheme.inkSecondary,
              ),
            ),
          ),
          Expanded(
            child: ColoredBox(
              color: AppTheme.sunken,
              child: _pdfController != null
                  ? PdfView(
                      controller: _pdfController!,
                      scrollDirection: Axis.vertical,
                      pageSnapping: false,
                      physics: const BouncingScrollPhysics(),
                      backgroundDecoration: const BoxDecoration(
                        color: AppTheme.sunken,
                      ),
                    )
                  : const Center(child: CircularProgressIndicator()),
            ),
          ),
          DecoratedBox(
            decoration: const BoxDecoration(
              color: AppTheme.surface,
              border: Border(top: BorderSide(color: AppTheme.line)),
            ),
            child: Padding(
              padding: const EdgeInsets.all(AppSpace.md),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      const Icon(
                        Icons.verified_outlined,
                        color: AppTheme.success,
                        size: 20,
                      ),
                      const SizedBox(width: AppSpace.xs),
                      Expanded(
                        child: Text(
                          'Dosya kontrol edildi',
                          style: text.titleMedium?.copyWith(
                            color: AppTheme.success,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpace.xs),
                  _buildCheckItem(
                    '${report.totalAreasVerified} alan silindi ve siyahla kapatıldı',
                  ),
                  _buildCheckItem(
                    report.keepsText
                        ? 'Silinen yerlerde yazı kalmadı, diğer yazılar seçilebilir'
                        : 'Dosyada gizli yazı katmanı yok',
                  ),
                  _buildCheckItem('Yorum, ek, form ve gizli belge bilgisi yok'),
                  _buildCheckItem(
                    'Paylaşacağınız dosya, kontrol edilen dosyanın aynısı',
                  ),
                  const SizedBox(height: AppSpace.xs),
                  Text(
                    '${report.actualPages} sayfa · ${FileUtils.formatBytes(report.fileSize)} · SHA-256 ${report.sha256Digest.substring(0, 12)}',
                    style: AppTheme.mono,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: AppSpace.md),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: _isSharing
                              ? null
                              : () => _handleSave(report),
                          icon: const Icon(Icons.download_outlined),
                          label: const Text('Kaydet'),
                        ),
                      ),
                      const SizedBox(width: AppSpace.sm),
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: _isSharing
                              ? null
                              : () => _handleShare(report),
                          icon: _isSharing
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: AppTheme.onAccent,
                                  ),
                                )
                              : const Icon(Icons.ios_share),
                          label: const Text('Paylaş'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCheckItem(String label) {
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.only(top: 2),
            child: Icon(Icons.check, size: 14, color: AppTheme.success),
          ),
          const SizedBox(width: AppSpace.xs),
          Expanded(
            child: Text(
              label,
              style: text.bodySmall?.copyWith(color: AppTheme.inkSecondary),
            ),
          ),
        ],
      ),
    );
  }
}
