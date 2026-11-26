import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:pure_scan/core/constants/app_constants.dart';
import 'package:pure_scan/core/security/privacy_logger.dart';
import 'package:pure_scan/core/security/temp_file_manager.dart';
import 'package:pure_scan/core/theme/app_theme.dart';
import 'package:pure_scan/features/document_editor/presentation/widgets/enhance_preview_dialog.dart';
import 'package:pure_scan/features/document_editor/presentation/widgets/page_actions_sheet.dart';
import 'package:pure_scan/shared/models/scanned_page.dart';
import 'package:pure_scan/shared/providers/document_session_provider.dart';
import 'package:pure_scan/shared/services/document_scanner_service.dart';
import 'package:pure_scan/shared/services/image_sanitizer.dart';
import 'package:pure_scan/shared/widgets/redaction_mark.dart';

class PageManagerScreen extends ConsumerStatefulWidget {
  const PageManagerScreen({super.key});

  @override
  ConsumerState<PageManagerScreen> createState() => _PageManagerScreenState();
}

class _PageManagerScreenState extends ConsumerState<PageManagerScreen> {
  bool _busy = false;
  final Set<String> _unchecked = {};

  void _snack(String text, {Color? color}) {
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(text), backgroundColor: color));
  }

  int get _remainingSlots =>
      AppConstants.maxPages - ref.read(documentSessionProvider).pages.length;

  Future<void> _run(Future<void> Function() action, String errorText) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
    } catch (e) {
      PrivacyLogger.logError('PAGE_EDIT_FAILED', e);
      _snack(
        e is ImageImportException ? e.message : errorText,
        color: AppTheme.danger,
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _addMoreFromGallery() async {
    final images = await ImagePicker().pickMultiImage();
    if (images.isEmpty) return;
    if (images.length > _remainingSlots) {
      _snack(
        'En fazla ${AppConstants.maxPages} sayfa eklenebilir.',
        color: AppTheme.warning,
      );
      for (final i in images) {
        await TempFileManager.deleteIfPrivateTemp(i.path);
      }
      return;
    }
    await _run(() async {
      for (final imgFile in images) {
        await ref
            .read(documentSessionProvider.notifier)
            .addPageFromImage(File(imgFile.path), deleteSourceAfter: true);
      }
    }, 'Fotoğraf eklenemedi.');
  }

  Future<void> _addFromCamera() async {
    if (_remainingSlots <= 0) {
      _snack(
        'En fazla ${AppConstants.maxPages} sayfa eklenebilir.',
        color: AppTheme.warning,
      );
      return;
    }
    final paths = await DocumentScannerService.scan(maxPages: _remainingSlots);
    if (!mounted) return;
    if (paths != null) {
      if (paths.isEmpty) return;
      await _run(
        () => ref.read(documentSessionProvider.notifier).addScannedPages(paths),
        'Taranan sayfalar eklenemedi.',
      );
      return;
    }
    final status = await Permission.camera.request();
    if (!status.isGranted) {
      _snack('Kamera izni verilmedi.', color: AppTheme.danger);
      return;
    }
    if (!mounted) return;
    context.push('/camera?append=1');
  }

  Future<void> _proceedToRedaction() async {
    final session = ref.read(documentSessionProvider);
    if (session.pages.isEmpty) {
      _snack('Lütfen en az bir sayfa ekleyin.');
      return;
    }
    final excluded = {
      for (final p in session.pages)
        if (_unchecked.contains(p.id)) p.id,
    };
    if (excluded.length == session.pages.length) {
      _snack('Lütfen en az bir sayfa işaretleyin.');
      return;
    }
    if (excluded.isNotEmpty) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text('${excluded.length} sayfa çıkarılsın mı?'),
          content: const Text(
            'İşaretli olmayan sayfalar yeni belgeye eklenmez. Orijinal belgeniz değişmez.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Vazgeç'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Çıkar ve devam et'),
            ),
          ],
        ),
      );
      if (confirmed != true) return;
      await _run(
        () => ref.read(documentSessionProvider.notifier).removePages(excluded),
        'Sayfalar çıkarılamadı.',
      );
      _unchecked.removeAll(excluded);
    }
    if (!mounted || ref.read(documentSessionProvider).pages.isEmpty) return;
    context.push('/redaction');
  }

  Future<void> _showPageActions(ScannedPage page, int index) async {
    final notifier = ref.read(documentSessionProvider.notifier);
    final action = await showPageActionsSheet(context, page, index);
    if (action == null || !mounted) return;
    switch (action) {
      case PageAction.rotate:
        await _run(() => notifier.rotatePage(page.id), 'Sayfa döndürülemedi.');
      case PageAction.crop:
        context.push('/crop/${page.id}');
      case PageAction.sharpen:
        await _enhance(page);
      case PageAction.undoSharpen:
        await _run(
          () => notifier.undoEnhance(page.id),
          'Netleştirme geri alınamadı.',
        );
      case PageAction.delete:
        await _run(() => notifier.removePage(page.id), 'Sayfa silinemedi.');
    }
  }

  Future<void> _enhance(ScannedPage page) async {
    final apply = await showDialog<bool>(
      context: context,
      useSafeArea: false,
      builder: (_) => EnhancePreviewDialog(imagePath: page.currentImagePath),
    );
    if (apply != true) return;
    await _run(
      () => ref.read(documentSessionProvider.notifier).enhancePage(page.id),
      'Sayfa netleştirilemedi.',
    );
  }

  Widget _buildSelectionBar(List<ScannedPage> pages) {
    final checked = pages.where((p) => !_unchecked.contains(p.id)).length;
    final allChecked = checked == pages.length;
    return InkWell(
      onTap: () => setState(() {
        if (allChecked) {
          _unchecked.addAll(pages.map((p) => p.id));
        } else {
          _unchecked.clear();
        }
      }),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(AppSpace.xs, 0, AppSpace.md, 0),
        child: Row(
          children: [
            IgnorePointer(
              child: Checkbox(
                tristate: true,
                value: allChecked ? true : (checked == 0 ? false : null),
                onChanged: (_) {},
              ),
            ),
            const Expanded(child: Text('Tümünü seç')),
            Text('$checked / ${pages.length} sayfa', style: AppTheme.mono),
          ],
        ),
      ),
    );
  }

  Future<bool> _confirmLeave() async {
    final result = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Belgeden çıkılsın mı?'),
        content: const Text(
          'Çalışma kopyaları ve işaretleriniz silinir. Orijinal belgeniz değişmez.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Vazgeç'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Çık'),
          ),
        ],
      ),
    );
    return result ?? false;
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(documentSessionProvider);
    final pages = session.pages;
    final text = Theme.of(context).textTheme;
    final checkedCount = pages.where((p) => !_unchecked.contains(p.id)).length;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        if (await _confirmLeave()) {
          await ref.read(documentSessionProvider.notifier).cancelSession();
          if (context.mounted) context.go('/');
        }
      },
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Sayfalar'),
          actions: [
            IconButton(
              icon: const Icon(Icons.add_photo_alternate_outlined),
              tooltip: 'Galeriden sayfa ekle',
              onPressed: _busy ? null : _addMoreFromGallery,
            ),
            IconButton(
              icon: const Icon(Icons.document_scanner_outlined),
              tooltip: 'Sayfa tara',
              onPressed: _busy ? null : _addFromCamera,
            ),
            const SizedBox(width: AppSpace.xxs),
          ],
        ),
        body: pages.isEmpty
            ? Center(
                child: Padding(
                  padding: const EdgeInsets.all(AppSpace.lg),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const RedactedSheet(width: 96),
                      const SizedBox(height: AppSpace.lg),
                      Text('Henüz sayfa yok', style: text.titleMedium),
                      const SizedBox(height: AppSpace.xs),
                      Text(
                        'Belgeyi tarayın veya galeriden fotoğraf ekleyin.',
                        textAlign: TextAlign.center,
                        style: text.bodyMedium?.copyWith(
                          color: AppTheme.inkSecondary,
                        ),
                      ),
                      const SizedBox(height: AppSpace.lg),
                      FilledButton.icon(
                        onPressed: _addFromCamera,
                        icon: const Icon(Icons.document_scanner_outlined),
                        label: const Text('Sayfa tara'),
                      ),
                    ],
                  ),
                ),
              )
            : Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpace.md,
                      0,
                      AppSpace.md,
                      AppSpace.xs,
                    ),
                    child: Text(
                      session.sourcePdfPath == null
                          ? 'Sıralamak için sayfayı basılı tutup sürükleyin. Döndürme, kırpma ve netleştirme sayfanın menüsünde.'
                          : session.canKeepAsPdf
                          ? 'Belge PDF olarak kalacak. Döndürme, kırpma veya fotoğraf eklemek belgeyi görüntüye çevirir.'
                          : 'Yaptığınız düzenlemeler nedeniyle belge görüntü olarak oluşturulacak.',
                      style: text.bodySmall?.copyWith(
                        color: AppTheme.inkSecondary,
                      ),
                    ),
                  ),
                  _buildSelectionBar(pages),
                  const Divider(),
                  SizedBox(
                    height: 2,
                    child: _busy ? const LinearProgressIndicator() : null,
                  ),
                  Expanded(
                    child: ReorderableListView.builder(
                      padding: const EdgeInsets.fromLTRB(
                        AppSpace.md,
                        AppSpace.sm,
                        AppSpace.md,
                        AppSpace.md,
                      ),
                      itemCount: pages.length,
                      onReorder: (oldIndex, newIndex) {
                        ref
                            .read(documentSessionProvider.notifier)
                            .reorderPages(oldIndex, newIndex);
                      },
                      itemBuilder: (context, index) {
                        final page = pages[index];
                        return _buildPageCard(
                          page,
                          index,
                          session.redactionsMap[page.id]?.length ?? 0,
                          key: ValueKey(page.id),
                        );
                      },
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
                          onPressed: _busy || checkedCount == 0
                              ? null
                              : _proceedToRedaction,
                          child: const Text('Silinecek yerleri seç'),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
      ),
    );
  }

  Widget _buildPageCard(
    ScannedPage page,
    int index,
    int selectionCount, {
    required Key key,
  }) {
    final text = Theme.of(context).textTheme;
    final included = !_unchecked.contains(page.id);
    return Padding(
      key: key,
      padding: const EdgeInsets.only(bottom: AppSpace.xs),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(0, AppSpace.xs, 0, AppSpace.xs),
          child: Row(
            children: [
              Checkbox(
                value: included,
                semanticLabel: 'Sayfa ${index + 1} yeni belgeye eklensin',
                onChanged: (v) => setState(() {
                  if (v == true) {
                    _unchecked.remove(page.id);
                  } else {
                    _unchecked.add(page.id);
                  }
                }),
              ),
              Opacity(
                opacity: included ? 1 : 0.45,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    border: Border.all(color: AppTheme.line),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(3),
                    child: SizedBox(
                      width: 48,
                      height: 64,
                      child: Image.file(
                        File(page.currentImagePath),
                        fit: BoxFit.cover,
                        cacheWidth: 180,
                        errorBuilder: (_, __, ___) => const ColoredBox(
                          color: AppTheme.sunken,
                          child: Icon(
                            Icons.broken_image_outlined,
                            color: AppTheme.inkMuted,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: AppSpace.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Sayfa ${index + 1}',
                      style: text.titleSmall?.copyWith(
                        color: included ? AppTheme.ink : AppTheme.inkMuted,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      !included
                          ? 'Yeni belgeye eklenmeyecek'
                          : selectionCount > 0
                          ? '$selectionCount alan işaretli'
                          : 'İşaret yok',
                      style: text.bodySmall,
                    ),
                    if (page.qualityWarning != null)
                      Padding(
                        padding: const EdgeInsets.only(top: AppSpace.xxs),
                        child: Text(
                          page.qualityWarning!,
                          style: text.bodySmall?.copyWith(
                            color: AppTheme.warning,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Sayfa ${index + 1} işlemleri',
                icon: const Icon(
                  Icons.more_horiz,
                  color: AppTheme.inkSecondary,
                ),
                onPressed: _busy ? null : () => _showPageActions(page, index),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
