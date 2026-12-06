import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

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
    this.rotation = 0,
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
  final double rotation;

  TextDesignLayer copyWith({
    String? text,
    double? x,
    double? y,
    double? fontSize,
    String? color,
    bool? bold,
    String? alignment,
    double? rotation,
  }) => TextDesignLayer(
        id: id,
        text: text ?? this.text,
        x: x ?? this.x,
        y: y ?? this.y,
        fontSize: fontSize ?? this.fontSize,
        color: color ?? this.color,
        bold: bold ?? this.bold,
        alignment: alignment ?? this.alignment,
        rotation: rotation ?? this.rotation,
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
        'rotation': rotation,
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
        rotation: (json['rotation'] as num?)?.toDouble() ?? 0,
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

  ImageDesignLayer copyWith({
    double? x,
    double? y,
    double? width,
    double? height,
    double? rotation,
  }) =>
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

  factory ImageDesignLayer.fromJson(Map<String, dynamic> json) =>
      ImageDesignLayer(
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

enum DesignLayerKind { text, image }

class DesignLayerOrderEntry {
  const DesignLayerOrderEntry({required this.kind, required this.id});
  final DesignLayerKind kind;
  final String id;

  Map<String, Object?> toJson() => <String, Object?>{
        'kind': kind.name,
        'id': id,
      };

  factory DesignLayerOrderEntry.fromJson(Map<String, dynamic> json) =>
      DesignLayerOrderEntry(
        kind: json['kind'] == 'image'
            ? DesignLayerKind.image
            : DesignLayerKind.text,
        id: json['id'] as String,
      );
}

class LayerComposer {
  LayerComposer._();

  static T? _findById<T>(
    Iterable<T> items,
    bool Function(T item) matches,
  ) {
    for (final item in items) {
      if (matches(item)) return item;
    }
    return null;
  }

  static Future<Uint8List> compose(
    Uint8List backgroundBytes,
    List<TextDesignLayer> layers, {
    List<ImageDesignLayer> imageLayers = const <ImageDesignLayer>[],
    List<DesignLayerOrderEntry>? layerOrder,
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

    final ordered = layerOrder ??
        <DesignLayerOrderEntry>[
          ...imageLayers.map((layer) => DesignLayerOrderEntry(
              kind: DesignLayerKind.image, id: layer.id)),
          ...layers.map((layer) => DesignLayerOrderEntry(
              kind: DesignLayerKind.text, id: layer.id)),
        ];
    final drawn = <String>{};

    for (final entry in ordered) {
      final uniqueKey = '${entry.kind.name}:${entry.id}';
      if (!drawn.add(uniqueKey)) continue;

      if (entry.kind == DesignLayerKind.image) {
        final layer = _findById(imageLayers, (item) => item.id == entry.id);
        if (layer == null) continue;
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
      } else {
        final layer = _findById(layers, (item) => item.id == entry.id);
        if (layer == null) continue;
        final colorValue = int.tryParse(
              layer.color.replaceFirst('#', ''),
              radix: 16,
            ) ??
            0xFFFFFFFF;
        final alignment = layer.alignment == 'right'
            ? TextAlign.right
            : layer.alignment == 'left'
                ? TextAlign.left
                : TextAlign.center;
        final painter = TextPainter(
          text: TextSpan(
            text: layer.text,
            style: TextStyle(
              color: Color(colorValue),
              fontSize: layer.fontSize,
              fontWeight: layer.bold ? FontWeight.bold : FontWeight.normal,
              shadows: const <Shadow>[
                Shadow(color: Color(0x99000000), blurRadius: 5, offset: Offset(1, 2)),
              ],
            ),
          ),
          textDirection: TextDirection.rtl,
          textAlign: alignment,
          maxLines: 8,
        )..layout(maxWidth: image.width * 0.88);
        canvas.save();
        final offset = ui.Offset(
          (layer.x.clamp(0.0, 1.0) * image.width).toDouble(),
          (layer.y.clamp(0.0, 1.0) * image.height).toDouble(),
        );
        canvas.translate(offset.dx, offset.dy);
        canvas.rotate(layer.rotation);
        painter.paint(canvas, ui.Offset.zero);
        painter.dispose();
        canvas.restore();
      }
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

  static String encodeOrder(List<DesignLayerOrderEntry> order) =>
      jsonEncode(order.map((entry) => entry.toJson()).toList());

  static List<DesignLayerOrderEntry> decodeOrder(Object? value) {
    if (value is! List) return <DesignLayerOrderEntry>[];
    return value
        .whereType<Map<String, dynamic>>()
        .map(DesignLayerOrderEntry.fromJson)
        .toList();
  }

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
