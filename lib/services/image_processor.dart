import 'dart:typed_data';

import 'package:image/image.dart' as img;

/// CPU-heavy image operations kept outside the widget layer so they can be
/// executed in a background isolate with Flutter's [compute].
class ImageProcessor {
  ImageProcessor._();

  static Uint8List process(Uint8List source, Map<String, Object?> options) {
    final decoded = img.decodeImage(source);
    if (decoded == null) {
      throw const FormatException('صيغة الصورة غير مدعومة أو الملف تالف');
    }

    final operation = options['operation'] as String? ?? 'adjust';
    img.Image result;

    switch (operation) {
      case 'brighten':
        result = img.adjustColor(decoded, brightness: 1.18);
      case 'darken':
        result = img.adjustColor(decoded, brightness: 0.82);
      case 'contrast':
        result = img.adjustColor(decoded, contrast: 1.22);
      case 'saturation':
        result = img.adjustColor(decoded, saturation: 1.25);
      case 'grayscale':
        result = img.grayscale(decoded);
      case 'sepia':
        result = img.sepia(decoded);
      case 'flip':
        result = img.flipHorizontal(decoded);
      case 'rotate':
        result = img.copyRotate(decoded, angle: 90);
      case 'adjust':
        result = img.adjustColor(
          decoded,
          brightness: (options['brightness'] as num?)?.toDouble() ?? 1,
          contrast: (options['contrast'] as num?)?.toDouble() ?? 1,
          saturation: (options['saturation'] as num?)?.toDouble() ?? 1,
        );
      default:
        throw ArgumentError.value(operation, 'operation', 'Unknown image operation');
    }

    return Uint8List.fromList(img.encodeJpg(result, quality: 95));
  }
}

/// Top-level entry point required by [compute].
Uint8List processImageInBackground(Map<String, Object?> payload) {
  final source = payload['source'];
  final options = payload['options'];
  if (source is! Uint8List || options is! Map<String, Object?>) {
    throw ArgumentError('Invalid image processing payload');
  }
  return ImageProcessor.process(source, options);
}
