import 'package:flutter/services.dart';
import '../../core/security/privacy_logger.dart';

class DocumentScannerService {
  DocumentScannerService._();

  static const _channel = MethodChannel('purescan/scanner');

  static Future<List<String>?> scan({required int maxPages}) async {
    try {
      final reply = await _channel.invokeMapMethod<String, dynamic>('scan', {
        'maxPages': maxPages,
      });
      if (reply == null || reply['available'] != true) return null;
      return (reply['paths'] as List).cast<String>();
    } on PlatformException catch (e) {
      PrivacyLogger.logError('DOCUMENT_SCANNER_FAILED', e);
      return null;
    } on MissingPluginException {
      return null;
    }
  }
}
