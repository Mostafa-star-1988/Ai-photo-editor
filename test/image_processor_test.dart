import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:ai_photo_editor/services/image_processor.dart';
import 'package:ai_photo_editor/services/project_storage.dart';
import 'package:ai_photo_editor/services/design_layers.dart';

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

  test('manual adjustment supports exposure and hue', () {
    final output = ImageProcessor.process(
      fixture(),
      <String, Object?>{
        'operation': 'adjust',
        'brightness': 1.1,
        'contrast': 1.15,
        'saturation': 1.2,
        'exposure': 0.35,
        'hue': 18,
      },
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

  test('new offline transforms return valid images', () {
    for (final operation in <String>[
      'rotate180', 'rotate270', 'flipVertical', 'invert',
      'blur', 'vignette', 'pixelate', 'emboss', 'edges', 'sketch',
      'gammaBright', 'gammaDark', 'exposureUp', 'exposureDown',
      'hueWarm', 'hueCool', 'bleach', 'solarize', 'normalize',
    ]) {
      final output = ImageProcessor.process(
        fixture(),
        <String, Object?>{'operation': operation},
      );
      expect(img.decodeImage(output), isNotNull, reason: operation);
    }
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

  test('text layers preserve editable properties through JSON', () {
    final layer = TextDesignLayer(
      id: 'text-1',
      text: 'عنوان تجريبي',
      x: 0.2,
      y: 0.4,
      fontSize: 38,
      color: '#FFFFD166',
      bold: true,
    );
    final restored = LayerComposer.decode(
      <Object?>[layer.toJson()],
    );
    expect(restored, hasLength(1));
    expect(restored.single.text, layer.text);
    expect(restored.single.x, layer.x);
    expect(restored.single.color, layer.color);
  });

  test('image layers preserve their embedded image and geometry', () {
    final layer = ImageDesignLayer(
      id: 'image-1',
      assetKey: 'asset-1',
      assetBase64: 'cG5n',
      x: 0.1,
      y: 0.2,
      width: 0.3,
      height: 0.4,
    );
    final restored = LayerComposer.decodeImages(
      <Object?>[layer.toJson()],
    );
    expect(restored, hasLength(1));
    expect(restored.single.assetBase64, 'cG5n');
    expect(restored.single.width, 0.3);
    expect(restored.single.height, 0.4);
  });

  test('layer order serializes and restores mixed layer kinds', () {
    final order = <DesignLayerOrderEntry>[
      const DesignLayerOrderEntry(kind: DesignLayerKind.image, id: 'image-1'),
      const DesignLayerOrderEntry(kind: DesignLayerKind.text, id: 'text-1'),
    ];
    final restored = LayerComposer.decodeOrder(
      jsonDecode(LayerComposer.encodeOrder(order)),
    );
    expect(restored, hasLength(2));
    expect(restored[0].kind, DesignLayerKind.image);
    expect(restored[1].kind, DesignLayerKind.text);
    expect(restored[1].id, 'text-1');
  });

  test('shape layers preserve editable geometry and style through JSON', () {
    const shape = ShapeDesignLayer(id: 'shape-1', shape: 'circle', x: 0.12, y: 0.18, width: 0.4, height: 0.3, fillColor: '#669B70FF', strokeColor: '#FFFFFFFF', strokeWidth: 4, rotation: 0.5);
    final restored = LayerComposer.decodeShapes(jsonDecode(LayerComposer.encodeShapes(<ShapeDesignLayer>[shape]))).single;
    expect(restored.shape, 'circle');
    expect(restored.width, 0.4);
    expect(restored.strokeWidth, 4);
    expect(restored.rotation, 0.5);
  });

  test('image masks, frame and opacity survive JSON round trip', () {
    const image = ImageDesignLayer(id: 'masked', assetKey: 'asset', assetBase64: 'cG5n', x: 0.1, y: 0.2, width: 0.3, height: 0.4, mask: 'circle', frameColor: '#FFFFD166', frameWidth: 5, opacity: 0.6);
    final restored = LayerComposer.decodeImages(<Object?>[jsonDecode(jsonEncode(image.toJson()))]).single;
    expect(restored.mask, 'circle');
    expect(restored.frameWidth, 5);
    expect(restored.opacity, 0.6);
  });

  test('shape kind is preserved in layer order', () {
    const entry = DesignLayerOrderEntry(kind: DesignLayerKind.shape, id: 'shape-1');
    final restored = LayerComposer.decodeOrder(jsonDecode(jsonEncode(<Map<String, Object?>>[entry.toJson()]))).single;
    expect(restored.kind, DesignLayerKind.shape);
  });

  test('text and image layer rotation survive JSON round trip', () {
    const text = TextDesignLayer(
      id: 't',
      text: 'Rotate',
      x: 0.1,
      y: 0.2,
      fontSize: 30,
      color: '#FFFFFFFF',
      rotation: 0.5,
    );
    const image = ImageDesignLayer(
      id: 'i',
      assetKey: 'asset',
      assetBase64: 'cG5n',
      x: 0.2,
      y: 0.3,
      width: 0.4,
      height: 0.5,
      rotation: 1.2,
    );
    final decodedText = LayerComposer.decode(
      <Object?>[jsonDecode(jsonEncode(text.toJson()))],
    ).single;
    final decodedImage = LayerComposer.decodeImages(
      <Object?>[jsonDecode(jsonEncode(image.toJson()))],
    ).single;
    expect(decodedText.rotation, 0.5);
    expect(decodedImage.rotation, 1.2);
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
