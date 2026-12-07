import 'dart:typed_data';

import 'package:image/image.dart' as img;

/// Composites an AI-generated image only into the transparent area of the
/// selection mask. Opaque mask pixels are copied from the original exactly.
class AiMaskCompositor {
  const AiMaskCompositor._();

  static Uint8List composite({
    required Uint8List originalBytes,
    required Uint8List generatedBytes,
    required Uint8List maskBytes,
  }) {
    final decodedOriginal = img.decodeImage(originalBytes);
    final decodedGenerated = img.decodeImage(generatedBytes);
    final decodedMask = img.decodeImage(maskBytes);

    if (decodedOriginal == null ||
        decodedGenerated == null ||
        decodedMask == null) {
      throw const FormatException('تعذر قراءة الصورة أو قناع التحديد');
    }

    final original = img.bakeOrientation(decodedOriginal);
    final mask = img.bakeOrientation(decodedMask);
    if (mask.width != original.width || mask.height != original.height) {
      throw const FormatException('أبعاد قناع التحديد لا تطابق الصورة الأصلية');
    }

    final generated = img.bakeOrientation(decodedGenerated);
    final fittedGenerated = generated.width == original.width &&
            generated.height == original.height
        ? generated
        : img.copyResize(
            generated,
            width: original.width,
            height: original.height,
            interpolation: img.Interpolation.average,
          );

    final output = img.Image(
      width: original.width,
      height: original.height,
      numChannels: 4,
    );

    for (var y = 0; y < original.height; y++) {
      for (var x = 0; x < original.width; x++) {
        final sourcePixel = original.getPixel(x, y);
        final generatedPixel = fittedGenerated.getPixel(x, y);
        final maskAlpha = mask.getPixel(x, y).a.toDouble();
        // Transparent mask = selected; opaque mask = protected.
        final editWeight = (255.0 - maskAlpha) / 255.0;

        int mix(num source, num replacement) =>
            (source * (1.0 - editWeight) + replacement * editWeight)
                .round()
                .clamp(0, 255)
                .toInt();

        output.setPixelRgba(
          x,
          y,
          mix(sourcePixel.r, generatedPixel.r),
          mix(sourcePixel.g, generatedPixel.g),
          mix(sourcePixel.b, generatedPixel.b),
          mix(sourcePixel.a, generatedPixel.a),
        );
      }
    }

    return Uint8List.fromList(img.encodePng(output));
  }
}
