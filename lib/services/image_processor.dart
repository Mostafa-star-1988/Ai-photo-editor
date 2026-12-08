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
    // Respect EXIF orientation so portrait photos stay upright after export.
    final oriented = img.bakeOrientation(decoded);

    final operation = options['operation'] as String? ?? 'adjust';
    final img.Image result = switch (operation) {
      'brighten' => img.adjustColor(oriented, brightness: 1.18),
      'darken' => img.adjustColor(oriented, brightness: 0.82),
      'contrast' => img.adjustColor(oriented, contrast: 1.22),
      'saturation' => img.adjustColor(oriented, saturation: 1.25),
      'grayscale' => img.grayscale(oriented),
      'sepia' => img.sepia(oriented),
      'flip' => img.flipHorizontal(oriented),
      'rotate' => img.copyRotate(oriented, angle: 90),
      'rotate180' => img.copyRotate(oriented, angle: 180),
      'rotate270' => img.copyRotate(oriented, angle: 270),
      'flipVertical' => img.flipVertical(oriented),
      'invert' => img.invert(oriented),
      'blur' => img.gaussianBlur(oriented, radius: 7),
      'vignette' => img.vignette(
          oriented,
          start: 0.28,
          end: 0.88,
          amount: 0.78,
        ),
      'pixelate' => img.pixelate(
          oriented,
          size: 14,
          mode: img.PixelateMode.average,
        ),
      'emboss' => img.emboss(oriented, amount: 0.85),
      'edges' => img.sobel(oriented, amount: 1),
      'sketch' => img.sketch(oriented, amount: 1),
      'gammaBright' => img.adjustColor(oriented, gamma: 0.82),
      'gammaDark' => img.adjustColor(oriented, gamma: 1.22),
      'exposureUp' => img.adjustColor(oriented, exposure: 0.45),
      'exposureDown' => img.adjustColor(oriented, exposure: -0.45),
      'hueWarm' => img.adjustColor(oriented, hue: 12),
      'hueCool' => img.adjustColor(oriented, hue: -12),
      'bleach' => img.bleachBypass(oriented, amount: 0.85),
      'solarize' => img.solarize(oriented, threshold: 128),
      'normalize' => img.normalize(oriented, min: 0, max: 255),
      'adjust' => img.adjustColor(
          oriented,
          brightness: (options['brightness'] as num?)?.toDouble() ?? 1,
          contrast: (options['contrast'] as num?)?.toDouble() ?? 1,
          saturation: (options['saturation'] as num?)?.toDouble() ?? 1,
          exposure: (options['exposure'] as num?)?.toDouble() ?? 0,
          hue: (options['hue'] as num?)?.toDouble() ?? 0,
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
