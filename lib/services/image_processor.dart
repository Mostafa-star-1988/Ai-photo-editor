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
    final img.Image result = switch (operation) {
      'brighten' => img.adjustColor(decoded, brightness: 1.18),
      'darken' => img.adjustColor(decoded, brightness: 0.82),
      'contrast' => img.adjustColor(decoded, contrast: 1.22),
      'saturation' => img.adjustColor(decoded, saturation: 1.25),
      'grayscale' => img.grayscale(decoded),
      'sepia' => img.sepia(decoded),
      'flip' => img.flipHorizontal(decoded),
      'rotate' => img.copyRotate(decoded, angle: 90),
      'adjust' => img.adjustColor(
          decoded,
          brightness: (options['brightness'] as num?)?.toDouble() ?? 1,
          contrast: (options['contrast'] as num?)?.toDouble() ?? 1,
          saturation: (options['saturation'] as num?)?.toDouble() ?? 1,
        ),
      _ => throw ArgumentError.value(
          operation, 'operation', 'Unknown image operation'),
    };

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
