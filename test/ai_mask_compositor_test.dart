import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:ai_photo_editor/services/ai_mask_compositor.dart';

void main() {
  Uint8List png(img.Image image) => Uint8List.fromList(img.encodePng(image));

  test('keeps every pixel outside the selection exactly unchanged', () {
    final original = img.Image(width: 4, height: 2);
    final generated = img.Image(width: 4, height: 2);
    final mask = img.Image(width: 4, height: 2, numChannels: 4);

    for (var y = 0; y < 2; y++) {
      for (var x = 0; x < 4; x++) {
        original.setPixelRgba(x, y, 20 + x, 40 + y, 60, 255);
        generated.setPixelRgba(x, y, 220, 180, 140, 255);
        mask.setPixelRgba(x, y, x == 1 ? 0 : 255, 255, 255, x == 1 ? 0 : 255);
      }
    }

    final result = img.decodePng(AiMaskCompositor.composite(
      originalBytes: png(original),
      generatedBytes: png(generated),
      maskBytes: png(mask),
    ))!;

    for (var y = 0; y < 2; y++) {
      for (var x = 0; x < 4; x++) {
        final pixel = result.getPixel(x, y);
        if (x == 1) {
          expect(pixel.r, 220);
          expect(pixel.g, 180);
          expect(pixel.b, 140);
        } else {
          final source = original.getPixel(x, y);
          expect(pixel.r, source.r);
          expect(pixel.g, source.g);
          expect(pixel.b, source.b);
          expect(pixel.a, source.a);
        }
      }
    }
  });

  test('blends antialiased selection edges proportionally', () {
    final original = img.Image(width: 1, height: 1);
    final generated = img.Image(width: 1, height: 1);
    final mask = img.Image(width: 1, height: 1, numChannels: 4);
    original.setPixelRgba(0, 0, 0, 0, 0, 255);
    generated.setPixelRgba(0, 0, 200, 100, 50, 255);
    mask.setPixelRgba(0, 0, 255, 255, 255, 128);

    final result = img.decodePng(AiMaskCompositor.composite(
      originalBytes: png(original),
      generatedBytes: png(generated),
      maskBytes: png(mask),
    ))!;
    final pixel = result.getPixel(0, 0);
    expect(pixel.r, closeTo(100, 1));
    expect(pixel.g, closeTo(50, 1));
    expect(pixel.b, closeTo(25, 1));
  });

  test('rejects a mask whose dimensions do not match the original', () {
    final original = img.Image(width: 2, height: 2);
    final generated = img.Image(width: 2, height: 2);
    final mask = img.Image(width: 1, height: 1);
    expect(
      () => AiMaskCompositor.composite(
        originalBytes: png(original),
        generatedBytes: png(generated),
        maskBytes: png(mask),
      ),
      throwsFormatException,
    );
  });

  test('resizes generated image to the original dimensions', () {
    final original = img.Image(width: 3, height: 2);
    final generated = img.Image(width: 1, height: 1);
    final mask = img.Image(width: 3, height: 2, numChannels: 4);
    for (var y = 0; y < 2; y++) {
      for (var x = 0; x < 3; x++) {
        original.setPixelRgba(x, y, 10, 20, 30, 255);
        mask.setPixelRgba(x, y, 0, 0, 0, 0);
      }
    }
    generated.setPixelRgba(0, 0, 200, 100, 50, 255);

    final result = img.decodePng(AiMaskCompositor.composite(
      originalBytes: png(original),
      generatedBytes: png(generated),
      maskBytes: png(mask),
    ))!;
    expect(result.width, 3);
    expect(result.height, 2);
  });
}
