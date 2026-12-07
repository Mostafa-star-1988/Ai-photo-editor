import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:ai_photo_editor/services/ai_full_image_mask.dart';

void main() {
  test('creates a transparent PNG mask matching the requested dimensions', () {
    final bytes = AiFullImageMask.createPng(width: 7, height: 5);
    final decoded = img.decodePng(bytes);

    expect(decoded, isNotNull);
    expect(decoded!.width, 7);
    expect(decoded.height, 5);
    for (var y = 0; y < decoded.height; y++) {
      for (var x = 0; x < decoded.width; x++) {
        expect(decoded.getPixel(x, y).a, 0);
      }
    }
  });

  test('rejects invalid or oversized dimensions', () {
    expect(
      () => AiFullImageMask.createPng(width: 0, height: 5),
      throwsArgumentError,
    );
    expect(
      () => AiFullImageMask.createPng(width: 4097, height: 4097),
      throwsArgumentError,
    );
  });
}
