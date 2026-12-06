import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;

class TextDesignLayer {
  const TextDesignLayer({
    required this.id,
    required this.text,
    required this.x,
    required this.y,
    required this.fontSize,
    required this.color,
    this.bold = true,
    this.alignment = 'center',
  });

  final String id;
  final String text;
  /// Normalized top-left position (0..1) on the design canvas.
  final double x;
  final double y;
  final double fontSize;
  /// ARGB hex, for example #FFFFFFFF.
  final String color;
  final bool bold;
  final String alignment;

  TextDesignLayer copyWith({
    String? text,
    double? x,
    double? y,
    double? fontSize,
    String? color,
    bool? bold,
    String? alignment,
  }) => TextDesignLayer(
        id: id,
        text: text ?? this.text,
        x: x ?? this.x,
        y: y ?? this.y,
        fontSize: fontSize ?? this.fontSize,
        color: color ?? this.color,
        bold: bold ?? this.bold,
        alignment: alignment ?? this.alignment,
      );

  Map<String, Object?> toJson() => <String, Object?>{
        'id': id,
        'text': text,
        'x': x,
        'y': y,
        'fontSize': fontSize,
        'color': color,
        'bold': bold,
        'alignment': alignment,
      };

  factory TextDesignLayer.fromJson(Map<String, dynamic> json) =>
      TextDesignLayer(
        id: json['id'] as String,
        text: json['text'] as String,
        x: (json['x'] as num).toDouble(),
        y: (json['y'] as num).toDouble(),
        fontSize: (json['fontSize'] as num).toDouble(),
        color: json['color'] as String? ?? '#FFFFFFFF',
        bold: json['bold'] as bool? ?? true,
        alignment: json['alignment'] as String? ?? 'center',
      );
}


class ImageDesignLayer {
  const ImageDesignLayer({
    required this.id,
    required this.assetKey,
    required this.x,
    required this.y,
    required this.width,
    required this.height,
    required this.assetBase64,
    this.rotation = 0,
  });

  final String id;
  final String assetKey;
  final String assetBase64;
  final double rotation;
  final double x;
  final double y;
  final double width;
  final double height;

  ImageDesignLayer copyWith({double? x, double? y, double? width, double? height, double? rotation}) =>
      ImageDesignLayer(
        id: id,
        assetKey: assetKey,
        assetBase64: assetBase64,
        rotation: rotation ?? this.rotation,
        x: x ?? this.x,
        y: y ?? this.y,
        width: width ?? this.width,
        height: height ?? this.height,
      );

  Map<String, Object?> toJson() => <String, Object?>{
        'id': id,
        'assetKey': assetKey,
        'assetBase64': assetBase64,
        'rotation': rotation,
        'x': x,
        'y': y,
        'width': width,
        'height': height,
      };

  factory ImageDesignLayer.fromJson(Map<String, dynamic> json) => ImageDesignLayer(
        id: json['id'] as String,
        assetKey: json['assetKey'] as String,
        assetBase64: json['assetBase64'] as String,
        rotation: (json['rotation'] as num?)?.toDouble() ?? 0,
        x: (json['x'] as num).toDouble(),
        y: (json['y'] as num).toDouble(),
        width: (json['width'] as num).toDouble(),
        height: (json['height'] as num).toDouble(),
      );
}

class LayerComposer {
  LayerComposer._();

  static Future<Uint8List> compose(
    Uint8List backgroundBytes,
    List<TextDesignLayer> layers, {
    List<ImageDesignLayer> imageLayers = const <ImageDesignLayer>[],
    Map<String, Uint8List> imageAssets = const <String, Uint8List>{},
  }) async {
    if (layers.isEmpty && imageLayers.isEmpty) return backgroundBytes;
    final resolvedAssets = <String, Uint8List>{...imageAssets};
    for (final layer in imageLayers) {
      resolvedAssets.putIfAbsent(layer.assetKey, () => base64Decode(layer.assetBase64));
    }
    final codec = await ui.instantiateImageCodec(backgroundBytes);
    final frame = await codec.getNextFrame();
    final image = frame.image;
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(
      recorder,
      ui.Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
    );
    canvas.drawImage(image, ui.Offset.zero, ui.Paint());

    for (final layer in imageLayers) {
      final assetBytes = resolvedAssets[layer.assetKey];
      if (assetBytes == null) continue;
      final assetCodec = await ui.instantiateImageCodec(assetBytes);
      final assetFrame = await assetCodec.getNextFrame();
      final assetImage = assetFrame.image;
      final destination = ui.Rect.fromLTWH(
        (layer.x.clamp(0.0, 1.0) * image.width).toDouble(),
        (layer.y.clamp(0.0, 1.0) * image.height).toDouble(),
        (layer.width.clamp(0.02, 1.0) * image.width).toDouble(),
        (layer.height.clamp(0.02, 1.0) * image.height).toDouble(),
      );
      canvas.save();
      canvas.translate(destination.center.dx, destination.center.dy);
      canvas.rotate(layer.rotation);
      canvas.drawImageRect(
        assetImage,
        ui.Rect.fromLTWH(0, 0, assetImage.width.toDouble(), assetImage.height.toDouble()),
        ui.Rect.fromCenter(
          center: ui.Offset.zero,
          width: destination.width,
          height: destination.height,
        ),
        ui.Paint(),
      );
      canvas.restore();
      assetImage.dispose();
      assetCodec.dispose();
    }

    for (final layer in layers) {
      final colorValue = int.tryParse(
            layer.color.replaceFirst('#', ''),
            radix: 16,
          ) ??
          0xFFFFFFFF;
      final color = ui.Color(colorValue);
      final alignment = layer.alignment == 'right'
          ? ui.TextAlign.right
          : layer.alignment == 'left'
              ? ui.TextAlign.left
              : ui.TextAlign.center;
      final painter = ui.TextPainter(
        text: ui.TextSpan(
          text: layer.text,
          style: ui.TextStyle(
            color: color,
            fontSize: layer.fontSize,
            fontWeight: layer.bold ? ui.FontWeight.bold : ui.FontWeight.normal,
            shadows: const <ui.Shadow>[
              ui.Shadow(color: ui.Color(0x99000000), blurRadius: 5, offset: ui.Offset(1, 2)),
            ],
          ),
        ),
        textDirection: ui.TextDirection.rtl,
        textAlign: alignment,
        maxLines: 8,
      )..layout(maxWidth: image.width * 0.88);
      painter.paint(
        canvas,
        ui.Offset(
          (layer.x.clamp(0.0, 1.0) * image.width).toDouble(),
          (layer.y.clamp(0.0, 1.0) * image.height).toDouble(),
        ),
      );
    }

    final picture = recorder.endRecording();
    final rendered = await picture.toImage(image.width, image.height);
    final data = await rendered.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    rendered.dispose();
    picture.dispose();
    codec.dispose();
    if (data == null) throw StateError('تعذر دمج طبقات التصميم');
    return data.buffer.asUint8List();
  }

  static String encode(List<TextDesignLayer> layers) =>
      jsonEncode(layers.map((layer) => layer.toJson()).toList());

  static String encodeImages(List<ImageDesignLayer> layers) =>
      jsonEncode(layers.map((layer) => layer.toJson()).toList());

  static List<ImageDesignLayer> decodeImages(Object? value) {
    if (value is! List) return <ImageDesignLayer>[];
    return value
        .whereType<Map<String, dynamic>>()
        .map(ImageDesignLayer.fromJson)
        .toList();
  }

  static List<TextDesignLayer> decode(Object? value) {
    if (value is! List) return <TextDesignLayer>[];
    return value
        .whereType<Map<String, dynamic>>()
        .map(TextDesignLayer.fromJson)
        .toList();
  }
}
