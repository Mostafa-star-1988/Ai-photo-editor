import 'dart:typed_data';

import 'package:image/image.dart' as img;

/// Creates an all-transparent PNG mask, meaning every source pixel is editable.
class AiFullImageMask {
  const AiFullImageMask._();

  static Uint8List createPng({required int width, required int height}) {
    if (width < 1 || height < 1 || width * height > 16777216) {
      throw ArgumentError('Mask dimensions must be positive and at most 16 megapixels.');
    }
    final mask = img.Image(
      width: width,
      height: height,
      numChannels: 4,
    );
    for (var y = 0; y < height; y++) {
      for (var x = 0; x < width; x++) {
        mask.setPixelRgba(x, y, 0, 0, 0, 0);
      }
    }
    return Uint8List.fromList(img.encodePng(mask));
  }
}
