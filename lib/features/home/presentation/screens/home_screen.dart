import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:pure_scan/core/constants/app_constants.dart';
import 'package:pure_scan/core/security/privacy_logger.dart';
import 'package:pure_scan/core/theme/app_theme.dart';
import 'package:pure_scan/shared/widgets/redaction_mark.dart';
import 'package:pure_scan/shared/providers/document_session_provider.dart';
import 'package:pdfx/pdfx.dart' show PdfDocument;
import 'package:pure_scan/core/security/temp_file_manager.dart';
import 'package:pure_scan/shared/services/document_scanner_service.dart';
import 'package:pure_scan/shared/services/image_sanitizer.dart';
import 'package:pure_scan/shared/services/pdf_rasterizer_service.dart';
import 'package:pure_scan/shared/services/pdf_structure_inspector.dart';

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  bool _isLoading = false;
  String? _loadingMessage;

  void _showError(String message, {Color color = AppTheme.danger}) {
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message), backgroundColor: color));
  }

  void _setLoading(bool value, [String? message]) {
    if (!mounted) return;
    setState(() {
      _isLoading = value;
      _loadingMessage = message;
    });
  }

  Future<void> _handleScanCamera() async {
    final notifier = ref.read(documentSessionProvider.notifier);
    final paths = await DocumentScannerService.scan(
      maxPages: AppConstants.maxPages,
    );
    if (!mounted) return;
    if (paths != null) {
      if (paths.isEmpty) return;
      _setLoading(true, 'Taranan sayfalar hazırlanıyor...');
      try {
        await notifier.initSession();
        await notifier.addScannedPages(paths);
        if (mounted) context.push('/pages');
      } catch (e) {
        PrivacyLogger.logError('SCAN_IMPORT_FAILED', e);
        await notifier.cancelSession();
        _showError('Taranan sayfalar eklenemedi.');
      } finally {
        if (mounted) _setLoading(false);
      }
      return;
    }

    final status = await Permission.camera.request();
    if (!status.isGranted) {
      _showError('Kamera izni verilmedi. Belge taramak için izin gereklidir.');
      return;
    }

    await ref.read(documentSessionProvider.notifier).initSession();
    if (!mounted) return;
    context.push('/camera');
  }

  Future<String?> _askPassword() {
    return showDialog<String>(
      context: context,
      builder: (_) => const _PasswordDialog(),
    );
  }

  Future<void> _handleOpenPdf() async {
    String? pickedPath;
    try {
      final result = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['pdf'],
        allowMultiple: false,
      );
      if (result == null || result.files.isEmpty) return;
      pickedPath = result.files.first.path;
      if (pickedPath == null) {
        _showError('Dosya okunamadı.');
        return;
      }

      final pdfFile = File(pickedPath);
      final fileSize = await pdfFile.length();
      if (fileSize > AppConstants.maxInputFileMb * 1024 * 1024) {
        _showError(
          'Dosya çok büyük. Bu sürüm en fazla ${AppConstants.maxInputFileMb} MB destekler.',
        );
        return;
      }

      _setLoading(true, 'PDF açılıyor...');

      PdfDocument doc;
      String? password;
      try {
        doc = await PdfRasterizerService.open(pdfFile);
      } on PdfOpenException catch (e) {
        if (!e.needsPassword) rethrow;
        _setLoading(false);
        password = await _askPassword();
        if (password == null || password.isEmpty) {
          _showError(e.message);
          return;
        }
        _setLoading(true, 'PDF açılıyor...');
        doc = await PdfRasterizerService.open(pdfFile, password: password);
      }

      final sourceBytes = await pdfFile.readAsBytes();
      final sourceFeatures = PdfStructureInspector.detectSourceFeatures(
        sourceBytes,
      );

      final sessionNotifier = ref.read(documentSessionProvider.notifier);
      await sessionNotifier.initSession();
      final sessionDir = ref.read(documentSessionProvider).sessionDir!;
      final sourceCopy = File(TempFileManager.getSourcePdfPath(sessionDir));
      await sourceCopy.writeAsBytes(sourceBytes, flush: true);

      try {
        final pages = await PdfRasterizerService.rasterizePdf(
          doc: doc,
          sessionDir: sessionDir,
          onProgress: (done, total) => _setLoading(
            true,
            'Sayfalar görüntüye dönüştürülüyor ($done / $total)...',
          ),
        );
        sessionNotifier.setPages(
          pages,
          sourceFeatures: sourceFeatures,
          sourcePdfPath: sourceCopy.path,
          sourcePdfPassword: password,
        );
      } finally {
        await doc.close();
      }

      _setLoading(false);
      if (!mounted) return;
      context.push('/pages');
    } on PdfOpenException catch (e) {
      PrivacyLogger.logError('OPEN_PDF_FAILED', e);
      await ref.read(documentSessionProvider.notifier).cancelSession();
      _setLoading(false);
      _showError(e.message);
    } catch (e) {
      PrivacyLogger.logError('OPEN_PDF_FAILED', e);
      await ref.read(documentSessionProvider.notifier).cancelSession();
      _setLoading(false);
      _showError('PDF açılamadı. Dosya bozuk veya desteklenmiyor olabilir.');
    } finally {
      if (pickedPath != null) {
        try {
          await FilePicker.clearTemporaryFiles();
        } catch (_) {}
      }
    }
  }

  Future<void> _handleAddPhoto() async {
    try {
      final images = await ImagePicker().pickMultiImage();
      if (images.isEmpty) return;
      if (images.length > AppConstants.maxPages) {
        _showError('En fazla ${AppConstants.maxPages} sayfa eklenebilir.');
        for (final image in images) {
          await TempFileManager.deleteIfPrivateTemp(image.path);
        }
        return;
      }

      _setLoading(true, 'Fotoğraflar içe aktarılıyor...');

      final sessionNotifier = ref.read(documentSessionProvider.notifier);
      await sessionNotifier.initSession();
      for (final image in images) {
        await sessionNotifier.addPageFromImage(
          File(image.path),
          deleteSourceAfter: true,
        );
      }

      _setLoading(false);
      if (!mounted) return;
      context.push('/pages');
    } catch (e) {
      PrivacyLogger.logError('IMPORT_PHOTO_FAILED', e);
      await ref.read(documentSessionProvider.notifier).cancelSession();
      _setLoading(false);
      _showError(
        e is ImageImportException ? e.message : 'Fotoğraf eklenemedi.',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(
        titleSpacing: AppSpace.md,
        title: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            RedactionMark(width: 18, height: 8, color: AppTheme.accent),
            SizedBox(width: AppSpace.xs),
            Text(AppConstants.appName),
          ],
        ),
      ),
      body: _isLoading
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(AppSpace.lg),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const CircularProgressIndicator(),
                    const SizedBox(height: AppSpace.md),
                    Text(
                      _loadingMessage ?? 'İşleniyor',
                      textAlign: TextAlign.center,
                      style: text.bodyMedium?.copyWith(
                        color: AppTheme.inkSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            )
          : ListView(
              padding: const EdgeInsets.fromLTRB(
                AppSpace.md,
                AppSpace.xs,
                AppSpace.md,
                AppSpace.xl,
              ),
              children: [
                Text(
                  'Gizli bilgiyi paylaşmadan önce silin',
                  style: text.displaySmall?.copyWith(fontSize: 30),
                ),
                const SizedBox(height: AppSpace.sm),
                Text(
                  'İşaretlediğiniz yerler yeni dosyada siyahla kapanır ve '
                  'dosyanın içinden çıkarılır. Belge telefonunuzdan çıkmaz.',
                  style: text.bodyMedium?.copyWith(
                    color: AppTheme.inkSecondary,
                  ),
                ),
                const SizedBox(height: AppSpace.lg),
                _ScanHero(onTap: _handleScanCamera),
                const SizedBox(height: AppSpace.sm),
                Row(
                  children: [
                    Expanded(
                      child: _SourceTile(
                        icon: Icons.picture_as_pdf_outlined,
                        title: 'PDF aç',
                        subtitle: 'Telefondaki dosya',
                        onTap: _handleOpenPdf,
                      ),
                    ),
                    const SizedBox(width: AppSpace.sm),
                    Expanded(
                      child: _SourceTile(
                        icon: Icons.photo_library_outlined,
                        title: 'Fotoğraf seç',
                        subtitle: 'Galeriden',
                        onTap: _handleAddPhoto,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpace.lg),
                Card(
                  clipBehavior: Clip.antiAlias,
                  child: ListTile(
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: AppSpace.md,
                      vertical: AppSpace.xxs,
                    ),
                    leading: const Icon(
                      Icons.menu_book_outlined,
                      color: AppTheme.accent,
                    ),
                    title: Text('Nasıl çalışır?', style: text.titleMedium),
                    subtitle: Text(
                      '5 adımda temiz dosya ve sık sorulanlar',
                      style: text.bodySmall,
                    ),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => context.go('/guide'),
                  ),
                ),
                const SizedBox(height: AppSpace.lg),
                Row(
                  children: [
                    const Icon(
                      Icons.wifi_off_rounded,
                      size: 16,
                      color: AppTheme.inkMuted,
                    ),
                    const SizedBox(width: AppSpace.xs),
                    Expanded(
                      child: Text(
                        'İnternet gerekmez · Orijinal belgeniz değişmez',
                        style: text.bodySmall,
                      ),
                    ),
                  ],
                ),
              ],
            ),
    );
  }
}

class _ScanHero extends StatelessWidget {
  final VoidCallback onTap;

  const _ScanHero({required this.onTap});

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Material(
      color: AppTheme.accent,
      borderRadius: BorderRadius.circular(AppRadius.sheet),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Stack(
          children: [
            const Positioned(
              right: -16,
              top: 16,
              child: RotationTransition(
                turns: AlwaysStoppedAnimation(0.03),
                child: RedactedSheet(width: 112),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(AppSpace.lg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.all(AppSpace.sm),
                    decoration: BoxDecoration(
                      color: AppTheme.onAccent.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(AppRadius.card),
                    ),
                    child: const Icon(
                      Icons.document_scanner_outlined,
                      color: AppTheme.onAccent,
                      size: 28,
                    ),
                  ),
                  const SizedBox(height: AppSpace.xl),
                  Padding(
                    padding: const EdgeInsets.only(right: 96),
                    child: Text(
                      'Belge tara',
                      style: text.headlineSmall?.copyWith(
                        color: AppTheme.onAccent,
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSpace.xxs),
                  Padding(
                    padding: const EdgeInsets.only(right: 96),
                    child: Text(
                      'Kenarlar otomatik bulunur, çok sayfa desteklenir',
                      style: text.bodySmall?.copyWith(
                        color: AppTheme.onAccent.withValues(alpha: 0.8),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SourceTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  const _SourceTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Material(
      color: AppTheme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.sheet),
        side: const BorderSide(color: AppTheme.line),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(AppSpace.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, color: AppTheme.accent, size: 28),
              const SizedBox(height: AppSpace.lg),
              Text(title, style: text.titleMedium),
              const SizedBox(height: 2),
              Text(subtitle, style: text.bodySmall),
            ],
          ),
        ),
      ),
    );
  }
}

class _PasswordDialog extends StatefulWidget {
  const _PasswordDialog();

  @override
  State<_PasswordDialog> createState() => _PasswordDialogState();
}

class _PasswordDialogState extends State<_PasswordDialog> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Şifreli PDF'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Dosya açılamadı. Şifreliyse şifresini girin.'),
          const SizedBox(height: AppSpace.sm),
          TextField(
            controller: _controller,
            obscureText: true,
            autofocus: true,
            decoration: const InputDecoration(labelText: 'Şifre'),
            onSubmitted: (v) => Navigator.pop(context, v),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Vazgeç'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, _controller.text),
          child: const Text('Aç'),
        ),
      ],
    );
  }
}
