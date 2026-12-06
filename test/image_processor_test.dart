import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:ai_photo_editor/services/image_processor.dart';
import 'package:ai_photo_editor/services/project_storage.dart';

void main() {
  Uint8List fixture() {
    final image = img.Image(width: 12, height: 8);
    for (var y = 0; y < image.height; y++) {
      for (var x = 0; x < image.width; x++) {
        image.setPixelRgb(x, y, x * 18, y * 25, (x + y) * 10);
      }
    }
    return Uint8List.fromList(img.encodePng(image));
  }

  test('brightness operation returns a decodable image', () {
    final output = ImageProcessor.process(
      fixture(),
      <String, Object?>{'operation': 'brighten'},
    );
    expect(img.decodeImage(output), isNotNull);
  });

  test('rotate operation swaps landscape dimensions', () {
    final output = ImageProcessor.process(
      fixture(),
      <String, Object?>{'operation': 'rotate'},
    );
    final decoded = img.decodeImage(output);
    expect(decoded, isNotNull);
    expect(decoded!.width, 8);
    expect(decoded.height, 12);
  });

  test('unsupported operation is rejected', () {
    expect(
      () => ImageProcessor.process(
        fixture(),
        <String, Object?>{'operation': 'not-real'},
      ),
      throwsArgumentError,
    );
  });

  test('invalid image bytes are rejected', () {
    expect(
      () => ImageProcessor.process(
        Uint8List.fromList(<int>[1, 2, 3, 4]),
        <String, Object?>{'operation': 'grayscale'},
      ),
      throwsFormatException,
    );
  });

  test('saved project metadata serializes and restores', () {
    final date = DateTime.utc(2026, 12, 7, 10, 30);
    final project = SavedDesignProject(
      id: '12345',
      name: 'اختبار المشروع',
      updatedAt: date,
      imageFileName: 'project_12345.bin',
    );
    final restored = SavedDesignProject.fromJson(project.toJson());
    expect(restored.id, project.id);
    expect(restored.name, project.name);
    expect(restored.updatedAt, date);
    expect(restored.imageFileName, project.imageFileName);
  });
}
