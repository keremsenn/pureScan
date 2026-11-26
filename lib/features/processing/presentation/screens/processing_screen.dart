import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:pure_scan/core/theme/app_theme.dart';
import 'package:pure_scan/shared/providers/processing_provider.dart';

class ProcessingScreen extends ConsumerStatefulWidget {
  final String? customFileName;

  const ProcessingScreen({super.key, this.customFileName});

  @override
  ConsumerState<ProcessingScreen> createState() => _ProcessingScreenState();
}

class _ProcessingScreenState extends ConsumerState<ProcessingScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _executeProcessing();
    });
  }

  Future<void> _executeProcessing() async {
    final report = await ref
        .read(processingProvider.notifier)
        .processDocument(customFileName: widget.customFileName);

    if (!mounted) return;
    if (report != null && report.isPassed) {
      context.pushReplacement('/result');
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(processingProvider);
    final text = Theme.of(context).textTheme;
    final failed = state.phase == ProcessingPhase.failed;

    return PopScope(
      canPop: failed,
      child: Scaffold(
        body: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) => SingleChildScrollView(
              padding: const EdgeInsets.all(AppSpace.lg),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight: constraints.maxHeight - AppSpace.lg * 2,
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: failed
                      ? [
                          const Icon(
                            Icons.gpp_maybe_outlined,
                            color: AppTheme.danger,
                            size: 40,
                          ),
                          const SizedBox(height: AppSpace.md),
                          Text(
                            'Dosya kontrolden geçmedi',
                            style: text.headlineSmall,
                          ),
                          const SizedBox(height: AppSpace.xs),
                          Text(
                            'Hiçbir dosya kaydedilmedi veya paylaşılmadı.',
                            style: text.bodyMedium?.copyWith(
                              color: AppTheme.inkSecondary,
                            ),
                          ),
                          const SizedBox(height: AppSpace.md),
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(AppSpace.sm),
                            decoration: BoxDecoration(
                              color: AppTheme.dangerSoft,
                              borderRadius: BorderRadius.circular(
                                AppRadius.control,
                              ),
                            ),
                            child: Text(
                              state.errorMessage ??
                                  'Güvenlik kontrollerinden biri geçilemedi.',
                              style: text.bodySmall?.copyWith(
                                color: AppTheme.danger,
                              ),
                            ),
                          ),
                          const SizedBox(height: AppSpace.lg),
                          SizedBox(
                            width: double.infinity,
                            child: FilledButton(
                              onPressed: () => context.pop(),
                              child: const Text('Düzenlemeye dön'),
                            ),
                          ),
                        ]
                      : [
                          Text(
                            'Yeni PDF hazırlanıyor',
                            style: text.headlineSmall,
                          ),
                          const SizedBox(height: AppSpace.xs),
                          Text(
                            state.statusMessage,
                            style: text.bodyMedium?.copyWith(
                              color: AppTheme.inkSecondary,
                            ),
                          ),
                          const SizedBox(height: AppSpace.lg),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(2),
                            child: LinearProgressIndicator(
                              value: state.progress <= 0
                                  ? null
                                  : state.progress,
                              minHeight: 4,
                            ),
                          ),
                          const SizedBox(height: AppSpace.lg),
                          _buildStepItem(
                            title: 'İşaretli yerler siliniyor',
                            isDone: state.progress >= 0.50,
                            isActive:
                                state.phase == ProcessingPhase.redactingPixels,
                          ),
                          _buildStepItem(
                            title: 'Yeni PDF oluşturuluyor',
                            isDone: state.progress >= 0.85,
                            isActive:
                                state.phase == ProcessingPhase.buildingPdf,
                          ),
                          _buildStepItem(
                            title: 'Kaydedilen dosya kontrol ediliyor',
                            isDone: state.progress >= 1.0,
                            isActive:
                                state.phase == ProcessingPhase.verifyingOutput,
                          ),
                        ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildStepItem({
    required String title,
    required bool isDone,
    required bool isActive,
  }) {
    final text = Theme.of(context).textTheme;
    final Widget icon = isDone
        ? const Icon(Icons.check, size: 18, color: AppTheme.success)
        : isActive
        ? const SizedBox(
            width: 14,
            height: 14,
            child: CircularProgressIndicator(strokeWidth: 2),
          )
        : const Icon(Icons.remove, size: 18, color: AppTheme.line);

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpace.xs),
      child: Row(
        children: [
          SizedBox(width: 20, child: Center(child: icon)),
          const SizedBox(width: AppSpace.sm),
          Expanded(
            child: Text(
              title,
              style: text.bodyMedium?.copyWith(
                color: isDone || isActive ? AppTheme.ink : AppTheme.inkMuted,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
