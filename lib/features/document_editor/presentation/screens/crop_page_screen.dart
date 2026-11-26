import 'dart:io';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:pure_scan/core/security/privacy_logger.dart';
import 'package:pure_scan/core/theme/app_theme.dart';
import 'package:pure_scan/core/utils/crop_geometry.dart';
import 'package:pure_scan/shared/providers/document_session_provider.dart';

class CropPageScreen extends ConsumerStatefulWidget {
  final String pageId;
  const CropPageScreen({super.key, required this.pageId});

  @override
  ConsumerState<CropPageScreen> createState() => _CropPageScreenState();
}

class _CropPageScreenState extends ConsumerState<CropPageScreen> {
  static const double _touchRadius = 32;
  static const double _minFramePx = 48;

  final GlobalKey _boxKey = GlobalKey();
  Rect _crop = CropGeometry.full;
  bool _busy = false;

  CropHandle? _activeHandle;
  Rect? _cropAtStart;
  Offset? _pointerAtStart;

  RenderBox? get _box =>
      _boxKey.currentContext?.findRenderObject() as RenderBox?;

  Rect _frameOnScreen(Size size) => Rect.fromLTRB(
    _crop.left * size.width,
    _crop.top * size.height,
    _crop.right * size.width,
    _crop.bottom * size.height,
  );

  void _onPanStart(DragStartDetails d) {
    final box = _box;
    if (box == null || box.size.isEmpty) return;
    final local = box.globalToLocal(d.globalPosition);
    final handle = CropGeometry.hitTest(
      _frameOnScreen(box.size),
      local,
      _touchRadius,
    );
    if (handle == null) return;
    setState(() {
      _activeHandle = handle;
      _cropAtStart = _crop;
      _pointerAtStart = local;
    });
  }

  void _onPanUpdate(DragUpdateDetails d) {
    final box = _box;
    if (box == null || _activeHandle == null) return;
    final size = box.size;
    final local = box.globalToLocal(d.globalPosition);
    final delta = local - _pointerAtStart!;
    setState(() {
      _crop = CropGeometry.drag(
        _cropAtStart!,
        _activeHandle!,
        Offset(delta.dx / size.width, delta.dy / size.height),
        minWidth: min(1.0, _minFramePx / size.width),
        minHeight: min(1.0, _minFramePx / size.height),
      );
    });
  }

  void _onPanEnd([DragEndDetails? _]) {
    setState(() {
      _activeHandle = null;
      _cropAtStart = null;
      _pointerAtStart = null;
    });
  }

  Future<void> _apply() async {
    if (CropGeometry.isFull(_crop)) {
      context.pop();
      return;
    }
    setState(() => _busy = true);
    try {
      await ref
          .read(documentSessionProvider.notifier)
          .cropPage(widget.pageId, _crop);
    } catch (e) {
      PrivacyLogger.logError('CROP_FAILED', e);
      if (mounted) {
        setState(() => _busy = false);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Sayfa kırpılamadı.'),
            backgroundColor: AppTheme.danger,
          ),
        );
      }
      return;
    }
    if (mounted) context.pop();
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(documentSessionProvider);
    final page = session.pages.where((p) => p.id == widget.pageId).firstOrNull;

    if (page == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Sayfayı kırp')),
        body: const Center(child: Text('Sayfa bulunamadı')),
      );
    }

    final text = Theme.of(context).textTheme;
    const editorBackground = Color(0xFF111110);

    return Scaffold(
      backgroundColor: editorBackground,
      appBar: AppBar(
        backgroundColor: editorBackground,
        foregroundColor: Colors.white,
        iconTheme: const IconThemeData(color: Colors.white),
        titleTextStyle: text.titleLarge?.copyWith(
          color: Colors.white,
          fontSize: 18,
        ),
        systemOverlayStyle: SystemUiOverlayStyle.light,
        title: const Text('Sayfayı kırp'),
      ),
      body: Column(
        children: [
          Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onPanStart: _busy ? null : _onPanStart,
              onPanUpdate: _busy ? null : _onPanUpdate,
              onPanEnd: _busy ? null : _onPanEnd,
              onPanCancel: _busy ? null : _onPanEnd,
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.all(28),
                  child: AspectRatio(
                    aspectRatio: page.width / page.height,
                    child: Stack(
                      key: _boxKey,
                      fit: StackFit.expand,
                      clipBehavior: Clip.none,
                      children: [
                        Image.file(
                          File(page.currentImagePath),
                          fit: BoxFit.fill,
                          cacheWidth: 1600,
                        ),
                        LayoutBuilder(
                          builder: (context, c) => CustomPaint(
                            painter: _CropFramePainter(
                              frame: _frameOnScreen(
                                Size(c.maxWidth, c.maxHeight),
                              ),
                              showGrid: _activeHandle != null,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpace.md,
              AppSpace.xs,
              AppSpace.md,
              AppSpace.md,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Köşelerden veya kenarlardan içeri çekin. '
                  'İşaretlediğiniz alanlar yeni kenarlara göre taşınır.',
                  textAlign: TextAlign.center,
                  style: text.bodySmall?.copyWith(color: Colors.white70),
                ),
                const SizedBox(height: AppSpace.sm),
                Row(
                  children: [
                    TextButton(
                      style: TextButton.styleFrom(
                        foregroundColor: Colors.white,
                        disabledForegroundColor: Colors.white38,
                      ),
                      onPressed: _busy || CropGeometry.isFull(_crop)
                          ? null
                          : () => setState(() => _crop = CropGeometry.full),
                      child: const Text('Sıfırla'),
                    ),
                    const SizedBox(width: AppSpace.sm),
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: _busy ? null : _apply,
                        icon: _busy
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(Icons.crop),
                        label: const Text('Kırp'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _CropFramePainter extends CustomPainter {
  final Rect frame;
  final bool showGrid;
  _CropFramePainter({required this.frame, required this.showGrid});

  @override
  void paint(Canvas canvas, Size size) {
    final outside = Path.combine(
      PathOperation.difference,
      Path()..addRect(Offset.zero & size),
      Path()..addRect(frame),
    );
    canvas.drawPath(
      outside,
      Paint()..color = Colors.black.withValues(alpha: 0.6),
    );

    if (showGrid) {
      final grid = Paint()
        ..color = Colors.white.withValues(alpha: 0.45)
        ..strokeWidth = 1;
      for (var i = 1; i < 3; i++) {
        final x = frame.left + frame.width * i / 3;
        final y = frame.top + frame.height * i / 3;
        canvas.drawLine(Offset(x, frame.top), Offset(x, frame.bottom), grid);
        canvas.drawLine(Offset(frame.left, y), Offset(frame.right, y), grid);
      }
    }

    canvas.drawRect(
      frame,
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5,
    );

    final handle = Paint()
      ..color = Colors.white
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    final len = min(22.0, min(frame.width, frame.height) / 3);

    void corner(Offset p, double sx, double sy) {
      canvas.drawLine(p, p + Offset(len * sx, 0), handle);
      canvas.drawLine(p, p + Offset(0, len * sy), handle);
    }

    corner(frame.topLeft, 1, 1);
    corner(frame.topRight, -1, 1);
    corner(frame.bottomLeft, 1, -1);
    corner(frame.bottomRight, -1, -1);

    final edge = len * 0.9;
    final c = frame.center;
    canvas.drawLine(
      Offset(c.dx - edge / 2, frame.top),
      Offset(c.dx + edge / 2, frame.top),
      handle,
    );
    canvas.drawLine(
      Offset(c.dx - edge / 2, frame.bottom),
      Offset(c.dx + edge / 2, frame.bottom),
      handle,
    );
    canvas.drawLine(
      Offset(frame.left, c.dy - edge / 2),
      Offset(frame.left, c.dy + edge / 2),
      handle,
    );
    canvas.drawLine(
      Offset(frame.right, c.dy - edge / 2),
      Offset(frame.right, c.dy + edge / 2),
      handle,
    );
  }

  @override
  bool shouldRepaint(_CropFramePainter old) =>
      old.frame != frame || old.showGrid != showGrid;
}
