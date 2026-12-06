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

class LayerComposer {
  LayerComposer._();

  static Future<Uint8List> compose(
    Uint8List backgroundBytes,
    List<TextDesignLayer> layers,
  ) async {
    if (layers.isEmpty) return backgroundBytes;
    final codec = await ui.instantiateImageCodec(backgroundBytes);
    final frame = await codec.getNextFrame();
    final image = frame.image;
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(
      recorder,
      ui.Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
    );
    canvas.drawImage(image, ui.Offset.zero, ui.Paint());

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
          layer.x.clamp(0.0, 1.0) * image.width,
          layer.y.clamp(0.0, 1.0) * image.height,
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

  static List<TextDesignLayer> decode(Object? value) {
    if (value is! List) return <TextDesignLayer>[];
    return value
        .whereType<Map<String, dynamic>>()
        .map(TextDesignLayer.fromJson)
        .toList();
  }
}
