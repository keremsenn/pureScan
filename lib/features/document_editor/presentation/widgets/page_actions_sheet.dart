import 'dart:io';

import 'package:flutter/material.dart';
import 'package:pure_scan/core/theme/app_theme.dart';
import 'package:pure_scan/shared/models/scanned_page.dart';

enum PageAction { rotate, crop, sharpen, undoSharpen, delete }

Future<PageAction?> showPageActionsSheet(
  BuildContext context,
  ScannedPage page,
  int index,
) {
  return showModalBottomSheet<PageAction>(
    context: context,
    useSafeArea: true,
    isScrollControlled: true,
    builder: (context) => PageActionsSheet(page: page, index: index),
  );
}

class PageActionsSheet extends StatelessWidget {
  final ScannedPage page;
  final int index;

  const PageActionsSheet({super.key, required this.page, required this.index});

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final canSharpen = page.sourcePageIndex == null;

    Widget tile(
      PageAction action,
      IconData icon,
      String title,
      String subtitle, {
      bool enabled = true,
      Color? color,
    }) => ListTile(
      enabled: enabled,
      contentPadding: const EdgeInsets.symmetric(horizontal: AppSpace.lg),
      leading: Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          color: (color ?? AppTheme.accent).withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(AppRadius.card),
        ),
        child: Icon(icon, color: color ?? AppTheme.accent),
      ),
      title: Text(
        title,
        style: text.titleMedium?.copyWith(color: color ?? AppTheme.ink),
      ),
      subtitle: Text(subtitle, style: text.bodySmall),
      onTap: () => Navigator.pop(context, action),
    );

    return SingleChildScrollView(
      padding: const EdgeInsets.only(bottom: AppSpace.md),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpace.lg,
              0,
              AppSpace.lg,
              AppSpace.md,
            ),
            child: Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: SizedBox(
                    width: 36,
                    height: 48,
                    child: Image.file(
                      File(page.currentImagePath),
                      fit: BoxFit.cover,
                      cacheWidth: 120,
                      errorBuilder: (_, __, ___) =>
                          const ColoredBox(color: AppTheme.sunken),
                    ),
                  ),
                ),
                const SizedBox(width: AppSpace.sm),
                Text('Sayfa ${index + 1}', style: text.titleLarge),
              ],
            ),
          ),
          tile(
            PageAction.rotate,
            Icons.rotate_90_degrees_cw_outlined,
            '90° döndür',
            'Sayfayı saat yönünde çevirir',
          ),
          tile(
            PageAction.crop,
            Icons.crop,
            'Kenarları kırp',
            'Sayfanın dışında kalan boşlukları atar',
          ),
          if (canSharpen)
            if (page.preEnhancePath != null)
              tile(
                PageAction.undoSharpen,
                Icons.undo,
                'Netleştirmeyi geri al',
                'Sayfanın netleştirilmeden önceki haline döner',
              )
            else
              tile(
                PageAction.sharpen,
                Icons.auto_fix_high_outlined,
                page.isEnhanced ? 'Netleştirildi' : 'Yazıları netleştir',
                'Hafif bulanık yazıları keskinleştirir',
                enabled: !page.isEnhanced,
              ),
          const Padding(
            padding: EdgeInsets.symmetric(vertical: AppSpace.xs),
            child: Divider(indent: AppSpace.lg, endIndent: AppSpace.lg),
          ),
          tile(
            PageAction.delete,
            Icons.delete_outline,
            'Sayfayı sil',
            'Bu sayfa yeni belgeye eklenmez',
            color: AppTheme.danger,
          ),
        ],
      ),
    );
  }
}
