import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:image/image.dart' as img;

class AiRegionEditResult {
  const AiRegionEditResult({required this.prompt, required this.maskBytes});

  final String prompt;
  final Uint8List maskBytes;
}

/// Simple brush-based regional selection for AI inpainting.
/// Fully transparent pixels in the exported PNG are the selected area.
class AiRegionEditorScreen extends StatefulWidget {
  const AiRegionEditorScreen({super.key, required this.imageBytes, this.initialPrompt = ''});

  final Uint8List imageBytes;
  final String initialPrompt;

  @override
  State<AiRegionEditorScreen> createState() => _AiRegionEditorScreenState();
}

class _AiRegionEditorScreenState extends State<AiRegionEditorScreen> {
  static const _accent = Color(0xFF9B70FF);
  final _promptController = TextEditingController();
  final List<List<Offset>> _strokes = <List<Offset>>[];
  // true means this stroke marks pixels for editing; false restores them.
  final List<bool> _strokeSelectModes = <bool>[];
  double _previewWidth = 1;
  double _brushSize = 28;
  bool _selectMode = true;
  bool _panMode = false;
  bool _creatingMask = false;
  final Set<int> _activePointers = <int>{};
  int? _drawingPointer;

  @override
  void initState() {
    super.initState();
    _promptController.text = widget.initialPrompt;
  }

  // Decode once: this screen rebuilds on every brush movement, so decoding
  // the full-resolution source inside build would cause avoidable UI jank.
  late final img.Image _decoded = _decodeSource();

  img.Image _decodeSource() {
    final image = img.decodeImage(widget.imageBytes);
    if (image == null) {
      throw const FormatException('صيغة الصورة غير مدعومة');
    }
    return image;
  }

  @override
  void dispose() {
    _promptController.dispose();
    super.dispose();
  }

  void _addPoint(Offset point, Size size, {required bool start}) {
    if (size.width <= 0 || size.height <= 0) return;
    final normalized = Offset(
      (point.dx / size.width).clamp(0.0, 1.0),
      (point.dy / size.height).clamp(0.0, 1.0),
    );
    setState(() {
      if (start || _strokes.isEmpty) {
        _strokes.add(<Offset>[normalized]);
        _strokeSelectModes.add(_selectMode);
      } else {
        _strokes.last.add(normalized);
      }
    });
  }

  Future<Uint8List> _createMask({bool fullImage = false}) async {
    final source = _decoded;
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(
      recorder,
      ui.Rect.fromLTWH(0, 0, source.width.toDouble(), source.height.toDouble()),
    );

    if (fullImage) {
      // A fully transparent mask means the entire image is editable.
      canvas.drawColor(const ui.Color(0x00000000), ui.BlendMode.src);
    } else {
      // Opaque pixels are preserved; transparent brush strokes are edited.
      canvas.drawRect(
        ui.Rect.fromLTWH(0, 0, source.width.toDouble(), source.height.toDouble()),
        ui.Paint()..color = const ui.Color(0xFFFFFFFF),
      );
    }

    final strokeWidth = _brushSize * source.width / _previewWidth;
    for (var index = 0; !fullImage && index < _strokes.length; index++) {
      final stroke = _strokes[index];
      if (stroke.isEmpty) continue;
      final selectsPixels = _strokeSelectModes[index];
      final paint = ui.Paint()
        ..blendMode = selectsPixels ? ui.BlendMode.clear : ui.BlendMode.src
        ..color = const ui.Color(0xFFFFFFFF)
        ..style = ui.PaintingStyle.stroke
        ..strokeCap = ui.StrokeCap.round
        ..strokeJoin = ui.StrokeJoin.round
        ..strokeWidth = strokeWidth;
      if (stroke.length == 1) {
        canvas.drawCircle(
          ui.Offset(stroke.first.dx * source.width, stroke.first.dy * source.height),
          strokeWidth / 2,
          ui.Paint()
            ..blendMode = selectsPixels ? ui.BlendMode.clear : ui.BlendMode.src
            ..color = const ui.Color(0xFFFFFFFF),
        );
        continue;
      }
      final path = ui.Path()
        ..moveTo(stroke.first.dx * source.width, stroke.first.dy * source.height);
      for (final point in stroke.skip(1)) {
        path.lineTo(point.dx * source.width, point.dy * source.height);
      }
      canvas.drawPath(path, paint);
    }

    final picture = recorder.endRecording();
    final maskImage = await picture.toImage(source.width, source.height);
    final data = await maskImage.toByteData(format: ui.ImageByteFormat.png);
    maskImage.dispose();
    picture.dispose();
    if (data == null) throw Exception('تعذر إنشاء قناع التحديد');
    return data.buffer.asUint8List();
  }

  Future<void> _finish({bool fullImage = false}) async {
    final prompt = _promptController.text.trim();
    if ((!fullImage && _strokes.isEmpty) ||
        prompt.isEmpty ||
        _creatingMask) {
      return;
    }
    setState(() => _creatingMask = true);
    try {
      final mask = await _createMask(fullImage: fullImage);
      final decodedMask = img.decodePng(mask);
      if (decodedMask == null) {
        throw const FormatException('تعذر قراءة قناع التحديد');
      }
      var hasSelectedPixel = false;
      for (var y = 0; y < decodedMask.height && !hasSelectedPixel; y++) {
        for (var x = 0; x < decodedMask.width; x++) {
          if (decodedMask.getPixel(x, y).a < 255) {
            hasSelectedPixel = true;
            break;
          }
        }
      }
      if (!hasSelectedPixel) {
        throw Exception('لم يتم إنشاء منطقة قابلة للتعديل. حاول مرة أخرى.');
      }
      if (!mounted) return;
      Navigator.of(context).pop(
        AiRegionEditResult(prompt: prompt, maskBytes: mask),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('تعذر تجهيز التحديد: $error')),
      );
    } finally {
      if (mounted) setState(() => _creatingMask = false);
    }
  }

  Widget _promptChip(String prompt, IconData icon) => ActionChip(
        avatar: Icon(icon, size: 16, color: _accent),
        label: Text(prompt, style: const TextStyle(fontSize: 11)),
        onPressed: _creatingMask
            ? null
            : () {
                setState(() {
                  _promptController.text = prompt;
                  _promptController.selection = TextSelection.collapsed(
                    offset: _promptController.text.length,
                  );
                });
              },
        backgroundColor: const Color(0xFF17151F),
        side: BorderSide(color: _accent.withValues(alpha: 0.25)),
        visualDensity: VisualDensity.compact,
      );

  @override
  Widget build(BuildContext context) {
    final dimensions = _decoded;
    return Scaffold(
      appBar: AppBar(
        title: const Text('حدد الجزء المطلوب تعديله'),
        actions: [
          IconButton(
            tooltip: _panMode ? 'العودة إلى وضع الرسم' : 'تحريك الصورة المكبرة',
            onPressed: _creatingMask
                ? null
                : () => setState(() => _panMode = !_panMode),
            icon: Icon(_panMode ? Icons.brush_rounded : Icons.pan_tool_alt_rounded),
          ),
          IconButton(
            tooltip: 'تراجع عن آخر تحديد',
            onPressed: _strokes.isEmpty || _creatingMask
                ? null
                : () => setState(() {
                    _strokes.removeLast();
                    _strokeSelectModes.removeLast();
                  }),
            icon: const Icon(Icons.undo_rounded),
          ),
          IconButton(
            tooltip: 'مسح التحديد',
            onPressed: _strokes.isEmpty || _creatingMask
                ? null
                : () => setState(() {
                    _strokes.clear();
                    _strokeSelectModes.clear();
                  }),
            icon: const Icon(Icons.delete_outline_rounded),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final scale = (constraints.maxWidth / dimensions.width)
                        .clamp(0.0, constraints.maxHeight / dimensions.height)
                        .toDouble();
                    final displaySize = Size(
                      dimensions.width * scale,
                      dimensions.height * scale,
                    );
                    _previewWidth = displaySize.width;
                    return Center(
                      child: InteractiveViewer(
                        // Disable one-finger panning so raw pointer painting
                        // remains stable; pinch gestures still control zoom.
                        panEnabled: _panMode,
                        scaleEnabled: true,
                        constrained: false,
                        minScale: 1,
                        maxScale: 5,
                        boundaryMargin: const EdgeInsets.all(120),
                        child: SizedBox.fromSize(
                          size: displaySize,
                          child: Listener(
                            behavior: HitTestBehavior.opaque,
                            onPointerDown: (event) {
                              _activePointers.add(event.pointer);
                              if (_panMode) {
                                _drawingPointer = null;
                                return;
                              }
                              if (_activePointers.length == 1) {
                                _drawingPointer = event.pointer;
                                _addPoint(event.localPosition, displaySize, start: true);
                              } else {
                                // A second pointer belongs to pinch zoom, not painting.
                                _drawingPointer = null;
                              }
                            },
                            onPointerMove: (event) {
                              if (!_panMode && _activePointers.length == 1 &&
                                  _drawingPointer == event.pointer) {
                                _addPoint(event.localPosition, displaySize, start: false);
                              }
                            },
                            onPointerUp: (event) {
                              _activePointers.remove(event.pointer);
                              if (_drawingPointer == event.pointer) {
                                _drawingPointer = null;
                              }
                            },
                            onPointerCancel: (event) {
                              _activePointers.remove(event.pointer);
                              if (_drawingPointer == event.pointer) {
                                _drawingPointer = null;
                              }
                            },
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                Image.memory(widget.imageBytes, fit: BoxFit.fill),
                                CustomPaint(
                                  painter: _RegionSelectionPainter(
                                    strokes: _strokes
                                        .map((stroke) => List<Offset>.of(stroke))
                                        .toList(growable: false),
                                    strokeSelectModes: List<bool>.of(_strokeSelectModes),
                                    brushSize: _brushSize,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
              decoration: const BoxDecoration(
                color: Color(0xFF201D2B),
                borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    'ارسم على الجزء المطلوب تغييره، أو اكتب طلبك واختر تعديل الصورة بالكامل. يدعم العربية والإنجليزية.',
                    textDirection: TextDirection.rtl,
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 7,
                    runSpacing: 6,
                    children: [
                      _promptChip('إزالة العنصر المحدد', Icons.auto_fix_high_rounded),
                      _promptChip('تغيير اللون', Icons.palette_outlined),
                      _promptChip('استبدال الخلفية', Icons.wallpaper_outlined),
                      _promptChip('إضافة تفاصيل واقعية', Icons.add_photo_alternate_outlined),
                    ],
                  ),
                  const SizedBox(height: 10),
                  SegmentedButton<bool>(
                    segments: const [
                      ButtonSegment(
                        value: true,
                        icon: Icon(Icons.brush_rounded),
                        label: Text('تحديد'),
                      ),
                      ButtonSegment(
                        value: false,
                        icon: Icon(Icons.auto_fix_normal_rounded),
                        label: Text('استبعاد'),
                      ),
                    ],
                    selected: <bool>{_selectMode},
                    onSelectionChanged: _creatingMask
                        ? null
                        : (values) => setState(() => _selectMode = values.first),
                    style: SegmentedButton.styleFrom(
                      selectedBackgroundColor: _accent.withValues(alpha: 0.25),
                    ),
                  ),
                  Row(
                    children: [
                      const Icon(Icons.brush_outlined, size: 18),
                      Expanded(
                        child: Slider(
                          value: _brushSize,
                          min: 8,
                          max: 64,
                          activeColor: _accent,
                          onChanged: _creatingMask
                              ? null
                              : (value) => setState(() => _brushSize = value),
                        ),
                      ),
                      Text('${_brushSize.round()}'),
                    ],
                  ),
                  const Text(
                    'عند الضغط على تنفيذ، سيتم إرسال الصورة والتحديد والوصف إلى خادم AI لمعالجتها.',
                    textDirection: TextDirection.rtl,
                    style: TextStyle(color: Colors.white54, fontSize: 11),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _promptController,
                    minLines: 1,
                    maxLines: 2,
                    textDirection: TextDirection.rtl,
                    onChanged: (_) => setState(() {}),
                    decoration: InputDecoration(
                      hintText: 'اكتب طلبك بالعربي أو English... مثال: غيّر الملابس إلى بدلة أنيقة',
                      filled: true,
                      fillColor: const Color(0xFF17151F),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: _strokes.isEmpty ||
                                  _promptController.text.trim().isEmpty ||
                                  _creatingMask
                              ? null
                              : () => _finish(),
                          icon: const Icon(Icons.brush_rounded),
                          label: const Text('تعديل الجزء المحدد'),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 14),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: _promptController.text.trim().isEmpty ||
                                  _creatingMask
                              ? null
                              : () => _finish(fullImage: true),
                          icon: _creatingMask
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(strokeWidth: 2),
                                )
                              : const Icon(Icons.auto_awesome_rounded),
                          label: const Text('تعديل الصورة بالكامل'),
                          style: FilledButton.styleFrom(
                            backgroundColor: _accent,
                            padding: const EdgeInsets.symmetric(vertical: 14),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RegionSelectionPainter extends CustomPainter {
  const _RegionSelectionPainter({
    required this.strokes,
    required this.strokeSelectModes,
    required this.brushSize,
  });

  final List<List<Offset>> strokes;
  final List<bool> strokeSelectModes;
  final double brushSize;

  @override
  void paint(Canvas canvas, Size size) {
    final outline = ui.Paint()
      ..color = const ui.Color(0xFFFFD6FF)
      ..style = ui.PaintingStyle.stroke
      ..strokeWidth = 1.4
      ..strokeCap = ui.StrokeCap.round
      ..strokeJoin = ui.StrokeJoin.round;

    for (var index = 0; index < strokes.length; index++) {
      final stroke = strokes[index];
      if (stroke.isEmpty) continue;
      final selectsPixels = strokeSelectModes[index];
      // Parentheses are required around each cascade expression in the
      // conditional operator; without them Dart parses the cascade outside
      // the selected branch and fails compilation.
      final paint = selectsPixels
          ? (ui.Paint()
            ..color = const ui.Color(0x889B70FF)
            ..style = ui.PaintingStyle.stroke
            ..strokeWidth = brushSize
            ..strokeCap = ui.StrokeCap.round
            ..strokeJoin = ui.StrokeJoin.round)
          : (ui.Paint()
            ..color = const ui.Color(0x886B7280)
            ..style = ui.PaintingStyle.stroke
            ..strokeWidth = brushSize
            ..strokeCap = ui.StrokeCap.round
            ..strokeJoin = ui.StrokeJoin.round);
      final points = stroke
          .map((point) => ui.Offset(point.dx * size.width, point.dy * size.height))
          .toList();
      if (points.length == 1) {
        canvas.drawCircle(points.first, brushSize / 2, paint);
        canvas.drawCircle(points.first, brushSize / 2, outline);
        continue;
      }
      final path = ui.Path()..moveTo(points.first.dx, points.first.dy);
      for (final point in points.skip(1)) {
        path.lineTo(point.dx, point.dy);
      }
      canvas.drawPath(path, paint);
      canvas.drawPath(path, outline);
    }
  }

  @override
  bool shouldRepaint(covariant _RegionSelectionPainter oldDelegate) =>
      oldDelegate.strokes != strokes ||
      oldDelegate.strokeSelectModes != strokeSelectModes ||
      oldDelegate.brushSize != brushSize;
}
