import 'package:flutter/material.dart';
import 'package:pure_scan/core/theme/app_theme.dart';
import 'package:pure_scan/shared/services/image_processing_service.dart';

class EnhancePreviewDialog extends StatefulWidget {
  final String imagePath;

  const EnhancePreviewDialog({super.key, required this.imagePath});

  @override
  State<EnhancePreviewDialog> createState() => _EnhancePreviewDialogState();
}

class _EnhancePreviewDialogState extends State<EnhancePreviewDialog> {
  late final Future<EnhancePreview> _preview =
      ImageProcessingService.previewFile(widget.imagePath);
  bool _showAfter = true;

  @override
  Widget build(BuildContext context) {
    return Dialog.fullscreen(
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Yazıları Netleştir'),
          leading: IconButton(
            icon: const Icon(Icons.close),
            tooltip: 'Vazgeç',
            onPressed: () => Navigator.pop(context, false),
          ),
        ),
        body: FutureBuilder<EnhancePreview>(
          future: _preview,
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return const Center(child: Text('Önizleme hazırlanamadı.'));
            }
            final preview = snapshot.data;
            if (preview == null) {
              return const Center(child: CircularProgressIndicator());
            }
            return Column(
              children: [
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: SegmentedButton<bool>(
                    segments: const [
                      ButtonSegment(value: false, label: Text('Önce')),
                      ButtonSegment(value: true, label: Text('Sonra')),
                    ],
                    selected: {_showAfter},
                    onSelectionChanged: (v) =>
                        setState(() => _showAfter = v.first),
                  ),
                ),
                Expanded(
                  child: InteractiveViewer(
                    maxScale: 5,
                    child: Center(
                      child: Image.memory(
                        _showAfter ? preview.after : preview.before,
                        gaplessPlayback: true,
                        fit: BoxFit.contain,
                      ),
                    ),
                  ),
                ),
                if (preview.tooBlurry)
                  const Padding(
                    padding: EdgeInsets.fromLTRB(16, 10, 16, 0),
                    child: Text(
                      'Bu sayfa fazla bulanık, yeniden çekmeniz daha iyi olur.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 12,
                        color: AppTheme.accentAmber,
                      ),
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () => Navigator.pop(context, false),
                          child: const Text('Vazgeç'),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: ElevatedButton(
                          onPressed: () => Navigator.pop(context, true),
                          child: const Text('Uygula'),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}
