import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:gal/gal.dart';
import 'package:http/http.dart' as http;
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';
import 'package:pro_image_editor/pro_image_editor.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const AIPhotoEditorApp());
}

class AIPhotoEditorApp extends StatelessWidget {
  const AIPhotoEditorApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
        debugShowCheckedModeBanner: false,
        title: 'AI Studio',
        theme: ThemeData(
          brightness: Brightness.dark,
          scaffoldBackgroundColor: const Color(0xFF111018),
          colorScheme: ColorScheme.fromSeed(
            seedColor: const Color(0xFF9B70FF),
            brightness: Brightness.dark,
          ),
          useMaterial3: true,
        ),
        home: const HomeEditorScreen(),
      );
}

class DesignPreset {
  const DesignPreset({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.start,
    required this.end,
    required this.heading,
    required this.caption,
  });
  final String title;
  final String subtitle;
  final IconData icon;
  final Color start;
  final Color end;
  final String heading;
  final String caption;
}

const _presets = <DesignPreset>[
  DesignPreset(
    title: 'منشور سوشيال ميديا',
    subtitle: 'مقاس 4:5',
    icon: Icons.grid_on_rounded,
    start: Color(0xFF30204D),
    end: Color(0xFF9B70FF),
    heading: 'فكرتك تستحق أن تُرى',
    caption: 'ابدأ تصميمك وعدّل كل التفاصيل',
  ),
  DesignPreset(
    title: 'قصة أو إعلان',
    subtitle: 'مقاس 9:16',
    icon: Icons.smartphone_rounded,
    start: Color(0xFF172B43),
    end: Color(0xFF3E9C9A),
    heading: 'اصنع لحظتك',
    caption: 'تصميمك يبدأ من هنا',
  ),
  DesignPreset(
    title: 'ملصق إعلاني',
    subtitle: 'مقاس عمودي',
    icon: Icons.campaign_rounded,
    start: Color(0xFF4B2429),
    end: Color(0xFFE19A52),
    heading: 'عرض مميز',
    caption: 'أضف صورتك ونصك الخاص',
  ),
];

class HomeEditorScreen extends StatefulWidget {
  const HomeEditorScreen({super.key});

  @override
  State<HomeEditorScreen> createState() => _HomeEditorScreenState();
}

class _HomeEditorScreenState extends State<HomeEditorScreen> {
  static const _purple = Color(0xFF9B70FF);
  static const _surface = Color(0xFF201D2B);
  static const _aiBackendUrl = String.fromEnvironment('AI_BACKEND_URL');

  final _picker = ImagePicker();
  final _promptController = TextEditingController();
  Uint8List? _currentImageBytes;
  Uint8List? _originalImageBytes;
  final List<Uint8List> _undoStack = <Uint8List>[];
  final List<Uint8List> _redoStack = <Uint8List>[];
  bool _busy = false;
  bool _saving = false;
  String _status = 'جاهز للإبداع';

  @override
  void dispose() {
    _promptController.dispose();
    super.dispose();
  }

  void _setEditedImage(Uint8List bytes, String status) {
    final previous = _currentImageBytes;
    if (previous != null) {
      _undoStack.add(previous);
      if (_undoStack.length > 20) _undoStack.removeAt(0);
    }
    _redoStack.clear();
    setState(() {
      _currentImageBytes = bytes;
      _status = status;
    });
  }

  void _undoEdit() {
    if (_undoStack.isEmpty || _currentImageBytes == null) {
      _message('لا توجد تعديلات للتراجع عنها');
      return;
    }
    _redoStack.add(_currentImageBytes!);
    setState(() {
      _currentImageBytes = _undoStack.removeLast();
      _status = 'تم التراجع عن آخر تعديل';
    });
  }

  void _redoEdit() {
    if (_redoStack.isEmpty || _currentImageBytes == null) {
      _message('لا توجد تعديلات لإعادتها');
      return;
    }
    _undoStack.add(_currentImageBytes!);
    setState(() {
      _currentImageBytes = _redoStack.removeLast();
      _status = 'تمت إعادة التعديل';
    });
  }

  Future<void> _pickImage({ImageSource source = ImageSource.gallery}) async {
    try {
      final picked = await _picker.pickImage(source: source, imageQuality: 100);
      if (picked == null) return;
      final bytes = await picked.readAsBytes();
      if (!mounted) return;
      setState(() {
        _currentImageBytes = bytes;
        _originalImageBytes = bytes;
        _undoStack.clear();
        _redoStack.clear();
        _status = 'تم تحميل الصورة';
      });
    } catch (_) {
      _message('تعذر فتح الصورة. تحقق من صلاحية الوصول للصور.');
    }
  }

  Future<void> _openAdjustments() async {
    final source = _currentImageBytes;
    if (source == null) {
      _message('اختر صورة أولًا');
      return;
    }
    final settings = await Navigator.of(context).push<ImageAdjustmentSettings>(
      MaterialPageRoute<ImageAdjustmentSettings>(
        builder: (_) => ImageAdjustmentsScreen(imageBytes: source),
      ),
    );
    if (settings == null || !mounted) return;

    setState(() {
      _busy = true;
      _status = 'جاري تطبيق ضبط الصورة...';
    });
    try {
      final decoded = img.decodeImage(source);
      if (decoded == null) throw Exception('صيغة الصورة غير مدعومة');
      final adjusted = img.adjustColor(
        decoded,
        brightness: settings.brightness,
        contrast: settings.contrast,
        saturation: settings.saturation,
      );
      final output = Uint8List.fromList(img.encodeJpg(adjusted, quality: 96));
      if (!mounted) return;
      _setEditedImage(output, 'تم تطبيق ضبط الإضاءة والألوان');
      _message('تم تطبيق التعديلات اليدوية');
    } catch (error) {
      _message('تعذر تطبيق التعديلات: ' + error.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openEditor() async {
    final bytes = _currentImageBytes;
    if (bytes == null) {
      _message('اختر صورة أو أنشئ تصميمًا أولًا');
      return;
    }
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (editorContext) => ProImageEditor.memory(
          bytes,
          callbacks: ProImageEditorCallbacks(
            onImageEditingComplete: (Uint8List editedBytes) async {
              if (!mounted) return;
              _setEditedImage(editedBytes, 'تم تطبيق التعديلات');
              Navigator.of(editorContext).pop();
            },
          ),
        ),
      ),
    );
  }

  void _resetToOriginal() {
    final original = _originalImageBytes;
    if (original == null || _currentImageBytes == null) {
      _message('لا توجد صورة أصلية للرجوع إليها');
      return;
    }
    _setEditedImage(original, 'تمت استعادة الصورة الأصلية');
    _message('رجعت للصورة الأصلية، ويمكنك التراجع عن ذلك');
  }

  Future<void> _saveImage() async {
    final bytes = _currentImageBytes;
    if (bytes == null || _saving || _busy) {
      if (bytes == null) _message('لا توجد صورة لحفظها');
      return;
    }
    setState(() => _saving = true);
    try {
      await Gal.putImageBytes(
        bytes,
        name: 'AI_Studio_' + DateTime.now().millisecondsSinceEpoch.toString(),
      );
      if (!mounted) return;
      setState(() => _status = 'تم حفظ التصميم في الصور');
      _message('تم حفظ التصميم في مكتبة الصور');
    } catch (_) {
      _message('تعذر الحفظ. راجع إذن إضافة الصور في إعدادات iPhone.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  bool _hasAny(String value, List<String> words) =>
      words.any((word) => value.contains(word));

  Future<void> _runAiCommand() async {
    final prompt = _promptController.text.trim();
    if (prompt.isEmpty || _busy) return;
    final normalized = prompt.toLowerCase();

    if (_hasAny(normalized, ['اختار صورة', 'اختر صورة', 'افتح الصور', 'صورة جديدة', 'gallery'])) {
      await _pickImage();
      return;
    }
    if (_hasAny(normalized, ['احفظ', 'حفظ', 'نزّل', 'تنزيل', 'save', 'download'])) {
      await _saveImage();
      return;
    }
    if (_hasAny(normalized, ['افتح المحرر', 'التعديل اليدوي', 'محرر الصور', 'قص الصورة', 'crop', 'edit manually'])) {
      await _openEditor();
      return;
    }
    if (_hasAny(normalized, ['ضبط الصورة', 'ظبط الصورة', 'الإضاءة', 'السطوع', 'التباين', 'تشبع الألوان', 'adjustments'])) {
      await _openAdjustments();
      return;
    }
    if (_hasAny(normalized, ['قالب', 'تصميم جاهز', 'template', 'بوستر', 'ملصق'])) {
      await _openTemplates();
      return;
    }
    if (_currentImageBytes == null) {
      _message('ارفع صورة أولًا، أو اختر قالبًا من استوديو التصميم.');
      return;
    }
    if (await _applyLocalImageCommand(normalized)) {
      return;
    }
    if (_aiBackendUrl.isEmpty) {
      _message(
        'تنفيذ تعديل AI يحتاج ربط خادم آمن. لا تضع مفتاح API داخل التطبيق. '
        'الأوامر المحلية مثل فتح المحرر والقوالب والحفظ تعمل بالفعل.',
      );
      return;
    }
    await _sendPromptToBackend(prompt);
  }


  Future<bool> _applyLocalImageCommand(String command) async {
    final source = _currentImageBytes;
    if (source == null) return false;

    img.Image? decoded;
    String? completedLabel;

    try {
      if (_hasAny(command, ['تفتيح', 'افتح الصورة', 'زود الإضاءة', 'أكثر سطوع', 'brighten', 'brighter'])) {
        decoded = img.decodeImage(source);
        if (decoded != null) {
          decoded = img.adjustColor(decoded, brightness: 1.18);
          completedLabel = 'تم تفتيح الصورة';
        }
      } else if (_hasAny(command, ['تغميق', 'قلل الإضاءة', 'أغمق', 'darken', 'darker'])) {
        decoded = img.decodeImage(source);
        if (decoded != null) {
          decoded = img.adjustColor(decoded, brightness: 0.82);
          completedLabel = 'تم تغميق الصورة';
        }
      } else if (_hasAny(command, ['التباين', 'زود التباين', 'contrast'])) {
        decoded = img.decodeImage(source);
        if (decoded != null) {
          decoded = img.adjustColor(decoded, contrast: 1.22);
          completedLabel = 'تم تحسين التباين';
        }
      } else if (_hasAny(command, ['التشبع', 'الألوان أقوى', 'زود الألوان', 'saturation'])) {
        decoded = img.decodeImage(source);
        if (decoded != null) {
          decoded = img.adjustColor(decoded, saturation: 1.25);
          completedLabel = 'تم تعزيز تشبع الألوان';
        }
      } else if (_hasAny(command, ['أبيض وأسود', 'ابيض واسود', 'رمادي', 'grayscale', 'black and white'])) {
        decoded = img.decodeImage(source);
        if (decoded != null) {
          decoded = img.grayscale(decoded);
          completedLabel = 'تم تحويل الصورة إلى أبيض وأسود';
        }
      } else if (_hasAny(command, ['سيبيا', 'sepia'])) {
        decoded = img.decodeImage(source);
        if (decoded != null) {
          decoded = img.sepia(decoded);
          completedLabel = 'تم تطبيق تأثير سيبيا';
        }
      } else if (_hasAny(command, ['اعكس الصورة', 'اقلب أفقي', 'انعكاس أفقي', 'flip horizontal', 'mirror'])) {
        decoded = img.decodeImage(source);
        if (decoded != null) {
          decoded = img.flipHorizontal(decoded);
          completedLabel = 'تم عكس الصورة أفقيًا';
        }
      } else if (_hasAny(command, ['لف الصورة', 'تدوير 90', 'دور الصورة', 'rotate 90'])) {
        decoded = img.decodeImage(source);
        if (decoded != null) {
          decoded = img.copyRotate(decoded, angle: 90);
          completedLabel = 'تم تدوير الصورة 90 درجة';
        }
      }

      if (completedLabel == null || decoded == null) return false;

      setState(() {
        _busy = true;
        _status = 'جاري تطبيق التعديل محليًا...';
      });
      await Future<void>.delayed(Duration.zero);
      final output = Uint8List.fromList(img.encodeJpg(decoded, quality: 94));
      if (!mounted) return true;
      _setEditedImage(output, completedLabel!);
      _promptController.clear();
      _message(completedLabel);
      return true;
    } catch (error) {
      _message('تعذر تطبيق التعديل المحلي: ' + error.toString());
      return true;
    } finally {
      if (mounted && _busy) setState(() => _busy = false);
    }
  }

  Future<void> _sendPromptToBackend(String prompt) async {
    final imageBytes = _currentImageBytes;
    if (imageBytes == null) return;
    final endpoint = Uri.tryParse(_aiBackendUrl);
    if (endpoint == null ||
        !endpoint.hasScheme ||
        (endpoint.scheme != 'https' && endpoint.scheme != 'http')) {
      _message('عنوان خادم AI غير صالح. راجع إعداد AI_BACKEND_URL.');
      return;
    }

    setState(() {
      _busy = true;
      _status = 'جاري تنفيذ أمر الذكاء الاصطناعي...';
    });
    try {
      final request = http.MultipartRequest('POST', endpoint)
        ..fields['prompt'] = prompt
        ..files.add(
          http.MultipartFile.fromBytes(
            'image',
            imageBytes,
            filename: 'source-image.jpg',
          ),
        );
      final response = await request.send().timeout(const Duration(seconds: 120));
      final result = await response.stream.toBytes();
      if (!mounted) return;
      if (response.statusCode < 200 || response.statusCode >= 300) {
        final body = String.fromCharCodes(result);
        throw Exception(
          'خادم AI أعاد ' + response.statusCode.toString() + ': ' +
          (body.length > 180 ? body.substring(0, 180) : body),
        );
      }
      if (result.isEmpty) throw Exception('الخادم أعاد صورة فارغة');
      final contentType = response.headers['content-type'] ?? '';
      if (!contentType.startsWith('image/')) {
        throw Exception('استجابة الخادم يجب أن تكون ملف صورة مباشرًا');
      }
      _setEditedImage(result, 'اكتمل تعديل AI');
      _promptController.clear();
      _message('تم تنفيذ التعديل واستلام الصورة الجديدة');
    } catch (error) {
      _message('تعذر تنفيذ الأمر: ' + error.toString());
      if (mounted) setState(() => _status = 'تعذر تنفيذ الأمر');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<Uint8List> _renderPreset(DesignPreset preset) async {
    const width = 1080.0;
    final height = preset.title == 'قصة أو إعلان' ? 1920.0 : 1350.0;
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder, Rect.fromLTWH(0, 0, width, height));
    canvas.scale(1, height / 1350.0);
    final background = Paint()
      ..shader = ui.Gradient.linear(
        const Offset(0, 0),
        const Offset(width, height),
        [preset.start, preset.end],
      );
    canvas.drawRect(const Rect.fromLTWH(0, 0, width, height), background);
    final accent = Paint()..color = Colors.white.withValues(alpha: 0.10);
    canvas.drawCircle(const Offset(930, 180), 260, accent);
    canvas.drawCircle(const Offset(80, 1120), 330, accent);
    final panel = Paint()..color = Colors.black.withValues(alpha: 0.16);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(70, 690, 940, 500),
        const Radius.circular(48),
      ),
      panel,
    );
    _drawText(canvas, preset.heading, const Rect.fromLTWH(105, 785, 870, 180),
        fontSize: 76, color: Colors.white, weight: FontWeight.bold);
    _drawText(canvas, preset.caption, const Rect.fromLTWH(105, 985, 870, 110),
        fontSize: 42, color: Colors.white.withValues(alpha: 0.90),
        weight: FontWeight.w500);
    _drawText(canvas, 'AI STUDIO  •  YOUR CREATIVE SPACE',
        const Rect.fromLTWH(105, 1150, 870, 55),
        fontSize: 24, color: Colors.white.withValues(alpha: 0.75),
        weight: FontWeight.w600, direction: TextDirection.ltr);
    final picture = recorder.endRecording();
    final image = await picture.toImage(width.toInt(), height.toInt());
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    if (data == null) throw Exception('تعذر إنشاء القالب');
    return data.buffer.asUint8List();
  }

  void _drawText(Canvas canvas, String text, Rect rect, {
    required double fontSize,
    required Color color,
    required FontWeight weight,
    TextDirection direction = TextDirection.rtl,
  }) {
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          color: color,
          fontSize: fontSize,
          fontWeight: weight,
          height: 1.25,
        ),
      ),
      textDirection: direction,
      textAlign: TextAlign.center,
      maxLines: 3,
    )..layout(maxWidth: rect.width);
    painter.paint(canvas,
        Offset(rect.left, rect.top + (rect.height - painter.height) / 2));
  }

  Future<void> _openTemplates() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (context) => TemplateGalleryScreen(
          onSelect: (preset) async {
            Navigator.of(context).pop();
            try {
              final bytes = await _renderPreset(preset);
              if (!mounted) return;
              _undoStack.clear();
              _redoStack.clear();
              setState(() {
                _currentImageBytes = bytes;
                _originalImageBytes = bytes;
                _status = 'قالب جديد: ' + preset.title;
              });
              _message('تم إنشاء القالب. افتح المحرر لتغيير النصوص وإضافة الصور.');
              await _openEditor();
            } catch (_) {
              _message('تعذر إنشاء القالب');
            }
          },
        ),
      ),
    );
  }

  void _message(String value) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(value, textAlign: TextAlign.center),
          behavior: SnackBarBehavior.floating,
          backgroundColor: _surface,
        ),
      );
  }

  Widget _featureTile({
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) =>
      InkWell(
        onTap: _busy || _saving ? null : onTap,
        borderRadius: BorderRadius.circular(20),
        child: Container(
          padding: const EdgeInsets.all(15),
          decoration: BoxDecoration(
            color: _surface,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: Colors.white.withValues(alpha: 0.06)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, color: _purple, size: 27),
              const SizedBox(height: 13),
              Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
              const SizedBox(height: 4),
              Text(subtitle, style: TextStyle(
                color: Colors.white.withValues(alpha: 0.58), fontSize: 11)),
            ],
          ),
        ),
      );

  Widget _buildPromptBox() => Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: _surface,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: _purple.withValues(alpha: 0.35)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(children: [
              Icon(Icons.auto_awesome, color: _purple),
              SizedBox(width: 8),
              Text('مساعد الذكاء الاصطناعي',
                  style: TextStyle(fontWeight: FontWeight.bold)),
            ]),
            const SizedBox(height: 10),
            TextField(
              controller: _promptController,
              minLines: 1,
              maxLines: 3,
              textDirection: TextDirection.rtl,
              textInputAction: TextInputAction.send,
              onSubmitted: (_) => _runAiCommand(),
              decoration: InputDecoration(
                hintText: 'اكتب أمرًا... مثال: اجعل الصورة إعلانًا احترافيًا',
                hintStyle: TextStyle(
                    color: Colors.white.withValues(alpha: 0.42), fontSize: 13),
                filled: true,
                fillColor: const Color(0xFF17151F),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide.none,
                ),
                suffixIcon: IconButton(
                  onPressed: _busy ? null : _runAiCommand,
                  icon: const Icon(Icons.send_rounded, color: _purple),
                ),
              ),
            ),
            const SizedBox(height: 7),
            Text(
              'أوامر المحرر والقوالب والحفظ تعمل محليًا. تعديلات AI تحتاج خادمًا آمنًا.',
              textDirection: TextDirection.rtl,
              style: TextStyle(color: Colors.white.withValues(alpha: 0.48),
                  fontSize: 10),
            ),
          ],
        ),
      );

  Widget _buildPreview() {
    final bytes = _currentImageBytes;
    if (bytes == null) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(vertical: 34, horizontal: 22),
        decoration: BoxDecoration(
          color: _surface,
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: Colors.white.withValues(alpha: 0.06)),
        ),
        child: Column(children: [
          Container(
            width: 82,
            height: 82,
            decoration: BoxDecoration(
              color: _purple.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(25),
            ),
            child: const Icon(Icons.add_photo_alternate_outlined,
                color: _purple, size: 42),
          ),
          const SizedBox(height: 15),
          const Text('ابدأ مشروعك الإبداعي',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
          const SizedBox(height: 7),
          Text('اختر صورة من جهازك أو ابدأ بقالب تصميم جاهز.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.white.withValues(alpha: 0.55))),
          const SizedBox(height: 18),
          FilledButton.icon(
            onPressed: _pickImage,
            icon: const Icon(Icons.photo_library_outlined),
            label: const Text('اختيار صورة'),
            style: FilledButton.styleFrom(backgroundColor: _purple),
          ),
        ]),
      );
    }
    return Container(
      height: 310,
      width: double.infinity,
      decoration: BoxDecoration(
        color: _surface,
        borderRadius: BorderRadius.circular(24),
      ),
      clipBehavior: Clip.antiAlias,
      child: Image.memory(bytes, fit: BoxFit.contain,
          errorBuilder: (_, __, ___) =>
              const Center(child: Text('تعذر عرض الصورة'))),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          title: const Row(children: [
            Icon(Icons.auto_awesome, color: _purple),
            SizedBox(width: 9),
            Text('AI Studio', style: TextStyle(fontWeight: FontWeight.bold)),
          ]),
          actions: [
            if (_currentImageBytes != null) ...[
              IconButton(
                tooltip: 'تراجع',
                onPressed: _undoStack.isEmpty ? null : _undoEdit,
                icon: const Icon(Icons.undo_rounded),
              ),
              IconButton(
                tooltip: 'إعادة',
                onPressed: _redoStack.isEmpty ? null : _redoEdit,
                icon: const Icon(Icons.redo_rounded),
              ),
              IconButton(
                tooltip: 'استعادة الأصل',
                onPressed: _resetToOriginal,
                icon: const Icon(Icons.restart_alt_rounded),
              ),
              IconButton(
                tooltip: 'حفظ',
                onPressed: _saveImage,
                icon: const Icon(Icons.download_rounded),
              ),
            ],
            const SizedBox(width: 6),
          ],
        ),
        body: SafeArea(
          child: Stack(children: [
            ListView(
              padding: const EdgeInsets.fromLTRB(16, 6, 16, 28),
              children: [
                Text('مساحة واحدة لكل أفكارك',
                    textDirection: TextDirection.rtl,
                    style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.bold)),
                const SizedBox(height: 5),
                Text('حرّر يدويًا، صمّم من القوالب، أو استخدم أوامر AI.',
                    textDirection: TextDirection.rtl,
                    style: TextStyle(color: Colors.white.withValues(alpha: 0.58))),
                const SizedBox(height: 18),
                _buildPromptBox(),
                const SizedBox(height: 16),
                _buildPreview(),
                const SizedBox(height: 10),
                Text(_status, textDirection: TextDirection.rtl,
                    style: TextStyle(color: Colors.white.withValues(alpha: 0.48),
                        fontSize: 11)),
                const SizedBox(height: 18),
                const Text('أدوات الاستوديو', textDirection: TextDirection.rtl,
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
                const SizedBox(height: 11),
                GridView.count(
                  crossAxisCount: 2,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  mainAxisSpacing: 10,
                  crossAxisSpacing: 10,
                  childAspectRatio: 1.35,
                  children: [
                    _featureTile(icon: Icons.tune_rounded, title: 'محرر الصور',
                        subtitle: 'قص، نصوص، رسم، فلاتر وعناصر',
                        onTap: _openEditor),
                    _featureTile(icon: Icons.dashboard_customize_rounded,
                        title: 'قوالب التصميم',
                        subtitle: 'منشورات وقصص وملصقات',
                        onTap: _openTemplates),
                    _featureTile(icon: Icons.tune_rounded,
                        title: 'ضبط الصورة',
                        subtitle: 'إضاءة وتباين وتشبع الألوان',
                        onTap: _openAdjustments),
                    _featureTile(icon: Icons.photo_library_outlined,
                        title: 'اختيار صورة',
                        subtitle: 'استيراد من مكتبة الصور',
                        onTap: _pickImage),
                    _featureTile(icon: Icons.save_alt_rounded,
                        title: 'حفظ وتصدير',
                        subtitle: 'حفظ النتيجة في الصور',
                        onTap: _saveImage),
                  ],
                ),
                const SizedBox(height: 16),
                OutlinedButton.icon(
                  onPressed: () => _pickImage(source: ImageSource.camera),
                  icon: const Icon(Icons.camera_alt_outlined),
                  label: const Text('التقاط صورة بالكاميرا'),
                ),
              ],
            ),
            if (_busy || _saving)
              Positioned.fill(
                child: ColoredBox(
                  color: Colors.black.withValues(alpha: 0.72),
                  child: Center(child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const CircularProgressIndicator(color: _purple),
                      const SizedBox(height: 14),
                      Text(_saving ? 'جاري حفظ الصورة...' : 'جاري تنفيذ الأمر...'),
                    ],
                  )),
                ),
              ),
          ]),
        ),
      );
}

class TemplateGalleryScreen extends StatelessWidget {
  const TemplateGalleryScreen({super.key, required this.onSelect});
  final ValueChanged<DesignPreset> onSelect;

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('قوالب التصميم')),
        body: ListView.separated(
          padding: const EdgeInsets.all(16),
          itemCount: _presets.length,
          separatorBuilder: (_, __) => const SizedBox(height: 14),
          itemBuilder: (context, index) {
            final preset = _presets[index];
            return InkWell(
              onTap: () => onSelect(preset),
              borderRadius: BorderRadius.circular(22),
              child: Container(
                height: 190,
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [preset.start, preset.end],
                  ),
                  borderRadius: BorderRadius.circular(22),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Icon(preset.icon, color: Colors.white, size: 30),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(preset.heading, textDirection: TextDirection.rtl,
                            style: const TextStyle(color: Colors.white,
                                fontSize: 23, fontWeight: FontWeight.bold)),
                        const SizedBox(height: 5),
                        Text(preset.title + ' • ' + preset.subtitle,
                            textDirection: TextDirection.rtl,
                            style: TextStyle(
                                color: Colors.white.withValues(alpha: 0.8))),
                      ],
                    ),
                    const Align(
                      alignment: Alignment.centerLeft,
                      child: Icon(Icons.arrow_forward_rounded,
                          color: Colors.white),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      );
}

class ImageAdjustmentSettings {
  const ImageAdjustmentSettings({
    required this.brightness,
    required this.contrast,
    required this.saturation,
  });

  final double brightness;
  final double contrast;
  final double saturation;
}

class ImageAdjustmentsScreen extends StatefulWidget {
  const ImageAdjustmentsScreen({super.key, required this.imageBytes});

  final Uint8List imageBytes;

  @override
  State<ImageAdjustmentsScreen> createState() => _ImageAdjustmentsScreenState();
}

class _ImageAdjustmentsScreenState extends State<ImageAdjustmentsScreen> {
  double _brightness = 1;
  double _contrast = 1;
  double _saturation = 1;

  void _reset() {
    setState(() {
      _brightness = 1;
      _contrast = 1;
      _saturation = 1;
    });
  }

  Widget _adjustmentSlider({
    required String title,
    required double value,
    required double min,
    required double max,
    required ValueChanged<double> onChanged,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
            Text(value.toStringAsFixed(2),
                style: const TextStyle(color: Color(0xFFB99AFF))),
          ],
        ),
        Slider(
          value: value,
          min: min,
          max: max,
          onChanged: onChanged,
          activeColor: const Color(0xFF9B70FF),
        ),
      ],
    );
  }

  List<double> _previewColorMatrix() {
    final s = _saturation;
    final c = _contrast;
    final offset = 128 * (1 - c) + (_brightness - 1) * 255;
    return <double>[
      (0.213 + 0.787 * s) * c,
      (0.715 - 0.715 * s) * c,
      (0.072 - 0.072 * s) * c,
      0,
      offset,
      (0.213 - 0.213 * s) * c,
      (0.715 + 0.285 * s) * c,
      (0.072 - 0.072 * s) * c,
      0,
      offset,
      (0.213 - 0.213 * s) * c,
      (0.715 - 0.715 * s) * c,
      (0.072 + 0.928 * s) * c,
      0,
      offset,
      0, 0, 0, 1, 0,
    ];
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('ضبط الصورة'),
        actions: [
          TextButton(onPressed: _reset, child: const Text('إعادة ضبط')),
          const SizedBox(width: 8),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(20),
                  child: Container(
                    width: double.infinity,
                    color: const Color(0xFF201D2B),
                    alignment: Alignment.center,
                    child: ColorFiltered(
                      colorFilter: ColorFilter.matrix(_previewColorMatrix()),
                      child: Image.memory(widget.imageBytes, fit: BoxFit.contain),
                    ),
                  ),
                ),
              ),
            ),
            Container(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 12),
              decoration: const BoxDecoration(
                color: Color(0xFF201D2B),
                borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
              ),
              child: Column(
                children: [
                  _adjustmentSlider(
                    title: 'الإضاءة',
                    value: _brightness,
                    min: 0.4,
                    max: 1.8,
                    onChanged: (v) => setState(() => _brightness = v),
                  ),
                  _adjustmentSlider(
                    title: 'التباين',
                    value: _contrast,
                    min: 0.4,
                    max: 1.8,
                    onChanged: (v) => setState(() => _contrast = v),
                  ),
                  _adjustmentSlider(
                    title: 'تشبع الألوان',
                    value: _saturation,
                    min: 0,
                    max: 2,
                    onChanged: (v) => setState(() => _saturation = v),
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: () => Navigator.of(context).pop(
                        ImageAdjustmentSettings(
                          brightness: _brightness,
                          contrast: _contrast,
                          saturation: _saturation,
                        ),
                      ),
                      icon: const Icon(Icons.check_rounded),
                      label: const Text('تطبيق التعديلات'),
                      style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xFF9B70FF),
                        padding: const EdgeInsets.symmetric(vertical: 14),
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

