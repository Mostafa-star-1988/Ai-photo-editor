// Copyright (c) 2026 Mostafa Mohamed. All rights reserved.
import 'dart:typed_data';
import 'dart:math' as math;
import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show compute, kReleaseMode;

import 'package:flutter/material.dart';
import 'package:gal/gal.dart';
import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';
import 'package:image_picker/image_picker.dart';
import 'package:image/image.dart' as img;
import 'package:pro_image_editor/pro_image_editor.dart';
import 'screens/ai_region_editor.dart';
import 'services/ai_auth_service.dart';
import 'services/project_storage.dart';
import 'services/image_processor.dart';
import 'services/ai_mask_compositor.dart';
import 'services/ai_full_image_mask.dart';
import 'services/design_layers.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const AIPhotoEditorApp());
}

class AIPhotoEditorApp extends StatelessWidget {
  const AIPhotoEditorApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
        debugShowCheckedModeBanner: false,
        title: 'AI Photo Editor',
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
    this.category = 'بوست',
    this.width = 1080,
    this.height = 1350,
  });
  final String title;
  final String subtitle;
  final IconData icon;
  final Color start;
  final Color end;
  final String heading;
  final String caption;
  final String category;
  final int width;
  final int height;
}

const _presets = <DesignPreset>[
  DesignPreset(
    title: 'منشور سوشيال ميديا', subtitle: 'بوست رأسي', category: 'بوست',
    icon: Icons.grid_on_rounded, start: Color(0xFF30204D), end: Color(0xFF9B70FF),
    heading: 'فكرتك تستحق أن تُرى', caption: 'ابدأ تصميمك وعدّل كل التفاصيل',
  ),
  DesignPreset(
    title: 'قصة أو إعلان', subtitle: 'ستوري', category: 'ستوري',
    icon: Icons.smartphone_rounded, start: Color(0xFF172B43), end: Color(0xFF3E9C9A),
    heading: 'اصنع لحظتك', caption: 'تصميمك يبدأ من هنا',
  ),
  DesignPreset(
    title: 'ملصق إعلاني', subtitle: 'بوستر', category: 'بوست',
    icon: Icons.campaign_rounded, start: Color(0xFF4B2429), end: Color(0xFFE19A52),
    heading: 'عرض مميز', caption: 'أضف صورتك ونصك الخاص',
  ),
  DesignPreset(
    title: 'غلاف فيديو', subtitle: 'غلاف أفقي', category: 'غلاف',
    icon: Icons.play_circle_outline_rounded, start: Color(0xFF18243E), end: Color(0xFF5969B8),
    heading: 'عنوان يجذب الانتباه', caption: 'غلاف احترافي لفيديو جديد',
  ),
  DesignPreset(
    title: 'بطاقة تهنئة', subtitle: 'كارد مربع', category: 'كارد',
    icon: Icons.card_giftcard_rounded, start: Color(0xFF4A263F), end: Color(0xFFCA7197),
    heading: 'لحظات جميلة تستحق الاحتفال', caption: 'اكتب تهنئتك وأضف صورتك',
  ),
  DesignPreset(
    title: 'إعلان منتج', subtitle: 'بوست رأسي', category: 'بوست',
    icon: Icons.shopping_bag_outlined, start: Color(0xFF203B37), end: Color(0xFF70A99A),
    heading: 'اكتشف الجديد', caption: 'اعرض منتجك بطريقة مميزة',
  ),
  DesignPreset(
    title: 'غلاف بودكاست', subtitle: 'كارد مربع', category: 'كارد',
    icon: Icons.headphones_rounded, start: Color(0xFF25223E), end: Color(0xFF7762B5),
    heading: 'مساحة للحوار', caption: 'أفكار تستحق الاستماع',
  ),
  DesignPreset(
    title: 'دعوة مناسبة', subtitle: 'كارد', category: 'كارد',
    icon: Icons.mail_outline_rounded, start: Color(0xFF4A3430), end: Color(0xFFB98A65),
    heading: 'يسعدنا حضوركم', caption: 'موعد يجمعنا على الخير',
  ),
  DesignPreset(
    title: 'قائمة طعام', subtitle: 'كارد رأسي', category: 'كارد',
    icon: Icons.restaurant_menu_rounded, start: Color(0xFF263C35), end: Color(0xFF789B79),
    heading: 'قائمة اليوم', caption: 'نكهات مختارة بعناية',
  ),
  DesignPreset(
    title: 'سيرة ذاتية', subtitle: 'A4 للطباعة', category: 'طباعة',
    icon: Icons.badge_outlined, start: Color(0xFF253044), end: Color(0xFF647C9D),
    heading: 'نبذة مهنية', caption: 'خبراتك ومهاراتك في تصميم واضح',
  ),
  DesignPreset(
    title: 'عرض تقديمي', subtitle: 'غلاف أفقي', category: 'غلاف',
    icon: Icons.slideshow_rounded, start: Color(0xFF35284C), end: Color(0xFF866BB0),
    heading: 'الفكرة تبدأ هنا', caption: 'عنوان عرضك التقديمي',
  ),
  DesignPreset(
    title: 'إعلان خصم', subtitle: 'بوست رأسي', category: 'بوست',
    icon: Icons.local_offer_outlined, start: Color(0xFF4B252B), end: Color(0xFFCB6B68),
    heading: 'عرض لفترة محدودة', caption: 'اكتب تفاصيل العرض هنا',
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
  static const _aiBackendUrl = String.fromEnvironment(
    'AI_BACKEND_URL',
    defaultValue: '',
  );

  final _picker = ImagePicker();
  final _promptController = TextEditingController();
  Uint8List? _currentImageBytes;
  Uint8List? _originalImageBytes;
  String? _currentProjectId;
  String _currentProjectName = 'تصميم جديد';
  List<TextDesignLayer> _textLayers = <TextDesignLayer>[];
  List<ImageDesignLayer> _imageLayers = <ImageDesignLayer>[];
  List<DesignLayerOrderEntry> _layerOrder = <DesignLayerOrderEntry>[];
  List<ShapeDesignLayer> _shapeLayers = <ShapeDesignLayer>[];
  String? _selectedLayerKey;
  final List<Uint8List> _undoStack = <Uint8List>[];
  final List<Uint8List> _redoStack = <Uint8List>[];
  bool _busy = false;
  bool _saving = false;
  bool _aiSignedIn = false;
  String _status = 'جاهز للإبداع';

  @override
  void initState() {
    super.initState();
    _restoreAiSignIn();
  }

  Future<void> _restoreAiSignIn() async {
    if (!AiAuthService.instance.isConfigured) return;
    try {
      final token = await AiAuthService.instance.getAccessToken();
      if (mounted) setState(() => _aiSignedIn = token != null);
    } catch (_) {
      if (mounted) setState(() => _aiSignedIn = false);
    }
  }

  Future<void> _signInForAi() async {
    if (!AiAuthService.instance.isConfigured) {
      _message('تسجيل دخول AI غير مُعدّ بعد. يلزم إعداد مزود الهوية أولًا.');
      return;
    }
    try {
      final signedIn = await AiAuthService.instance.signIn();
      if (!mounted) return;
      if (signedIn) {
        setState(() => _aiSignedIn = true);
        _message('تم تسجيل الدخول لخدمة AI بنجاح');
      }
    } catch (error) {
      if (mounted) _message('تعذر تسجيل الدخول: ' + error.toString());
    }
  }

  Future<void> _signOutFromAi() async {
    await AiAuthService.instance.signOut();
    if (mounted) {
      setState(() => _aiSignedIn = false);
      _message('تم مسح جلسة AI المحفوظة على الجهاز');
    }
  }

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
        _currentProjectId = null;
        _currentProjectName = 'تصميم جديد';
        _textLayers = <TextDesignLayer>[];
        _imageLayers = <ImageDesignLayer>[];
        _layerOrder = <DesignLayerOrderEntry>[];
        _shapeLayers = <ShapeDesignLayer>[];
        _selectedLayerKey = null;
        _undoStack.clear();
        _redoStack.clear();
        _status = 'تم تحميل الصورة';
      });
      await _openEditor();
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
      final output = await compute<Map<String, Object?>, Uint8List>(
        processImageInBackground,
        <String, Object?>{
          'source': source,
          'options': <String, Object?>{
            'operation': 'adjust',
            'brightness': settings.brightness,
            'contrast': settings.contrast,
            'saturation': settings.saturation,
            'exposure': settings.exposure,
            'hue': settings.hue,
          },
        },
      );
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

  Future<void> _saveProject() async {
    final bytes = _currentImageBytes;
    if (bytes == null || _saving || _busy) {
      if (bytes == null) _message('اختر صورة أو أنشئ تصميمًا أولًا');
      return;
    }
    final controller = TextEditingController(text: _currentProjectName);
    final name = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('حفظ المشروع'),
        content: TextField(
          controller: controller,
          autofocus: true,
          textDirection: TextDirection.rtl,
          decoration: const InputDecoration(labelText: 'اسم المشروع'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, controller.text.trim()),
            child: const Text('حفظ'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (name == null || !mounted) return;

    setState(() {
      _saving = true;
      _status = 'جاري حفظ المشروع...';
    });
    try {
      final project = await ProjectStorage.save(
        name: name,
        imageBytes: bytes,
        existingId: _currentProjectId,
        layersJson: LayerComposer.encode(_textLayers),
        imageLayersJson: LayerComposer.encodeImages(_imageLayers),
        layerOrderJson: LayerComposer.encodeOrder(_effectiveLayerOrder),
        shapeLayersJson: LayerComposer.encodeShapes(_shapeLayers),
      );
      if (!mounted) return;
      setState(() {
        _currentProjectId = project.id;
        _currentProjectName = project.name;
        _status = 'تم حفظ المشروع على الجهاز';
      });
      _message('تم حفظ المشروع ويمكنك فتحه لاحقًا من مشاريعي');
    } catch (error) {
      _message('تعذر حفظ المشروع: ' + error.toString());
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _openProjectLibrary() async {
    final selected = await Navigator.of(context).push<SavedDesignProject>(
      MaterialPageRoute<SavedDesignProject>(
        builder: (_) => const ProjectLibraryScreen(),
      ),
    );
    if (selected == null || !mounted) return;
    setState(() {
      _busy = true;
      _status = 'جاري فتح المشروع...';
    });
    try {
      final bytes = await ProjectStorage.readImage(selected);
      if (!mounted) return;
      setState(() {
        _currentImageBytes = bytes;
        _originalImageBytes = bytes;
        _currentProjectId = selected.id;
        _currentProjectName = selected.name;
        _textLayers = LayerComposer.decode(selected.layersJson);
        _imageLayers = LayerComposer.decodeImages(selected.imageLayersJson);
        _layerOrder = LayerComposer.decodeOrder(selected.layerOrderJson);
        _shapeLayers = LayerComposer.decodeShapes(selected.shapeLayersJson);
        _selectedLayerKey = null;
        _undoStack.clear();
        _redoStack.clear();
        _status = 'تم فتح المشروع: ' + selected.name;
      });
      _message('تم فتح المشروع');
    } catch (error) {
      _message('تعذر فتح المشروع: ' + error.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  List<DesignLayerOrderEntry> get _effectiveLayerOrder {
    final order = <DesignLayerOrderEntry>[];
    final seen = <String>{};
    for (final entry in _layerOrder) {
      final exists = switch (entry.kind) {
        DesignLayerKind.text => _textLayers.any((layer) => layer.id == entry.id),
        DesignLayerKind.image => _imageLayers.any((layer) => layer.id == entry.id),
        DesignLayerKind.shape => _shapeLayers.any((layer) => layer.id == entry.id),
      };
      final key = '${entry.kind.name}:${entry.id}';
      if (exists && seen.add(key)) order.add(entry);
    }
    for (final layer in _imageLayers) {
      final key = 'image:${layer.id}';
      if (seen.add(key)) {
        order.add(DesignLayerOrderEntry(kind: DesignLayerKind.image, id: layer.id));
      }
    }
    for (final layer in _textLayers) {
      final key = 'text:${layer.id}';
      if (seen.add(key)) {
        order.add(DesignLayerOrderEntry(kind: DesignLayerKind.text, id: layer.id));
      }
    }
    for (final layer in _shapeLayers) {
      final key = 'shape:${layer.id}';
      if (seen.add(key)) order.add(DesignLayerOrderEntry(kind: DesignLayerKind.shape, id: layer.id));
    }
    return order;
  }

  void _moveLayerOrder(DesignLayerKind kind, String id, int direction) {
    final order = _effectiveLayerOrder;
    final index = order.indexWhere((entry) => entry.kind == kind && entry.id == id);
    final next = index + direction;
    if (index < 0 || next < 0 || next >= order.length) return;
    final item = order.removeAt(index);
    order.insert(next, item);
    setState(() => _layerOrder = order);
  }

  Future<void> _addTextLayer({TextDesignLayer? existing}) async {
    final textController = TextEditingController(text: existing?.text ?? 'اكتب نصك هنا');
    double fontSize = existing?.fontSize ?? 42;
    double x = existing?.x ?? 0.08;
    double y = existing?.y ?? 0.42;
    String colorHex = existing?.color ?? '#FFFFFFFF';
    double rotation = existing?.rotation ?? 0;
    final result = await showDialog<TextDesignLayer>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(existing == null ? 'إضافة طبقة نص' : 'تعديل طبقة النص'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: textController,
                  autofocus: true,
                  maxLines: 3,
                  textDirection: TextDirection.rtl,
                  decoration: const InputDecoration(labelText: 'النص'),
                ),
                const SizedBox(height: 12),
                Text('الموقع الأفقي: ${(x * 100).round()}%'),
                Slider(value: x.clamp(0.0, 0.88).toDouble(), min: 0, max: 0.88, onChanged: (v) => setDialogState(() => x = v)),
                Text('الموقع الرأسي: ${(y * 100).round()}%'),
                Slider(value: y.clamp(0.0, 0.94).toDouble(), min: 0, max: 0.94, onChanged: (v) => setDialogState(() => y = v)),
                Row(
                  children: [
                    const Text('حجم النص'),
                    Expanded(
                      child: Slider(
                        value: fontSize,
                        min: 14,
                        max: 100,
                        onChanged: (v) => setDialogState(() => fontSize = v),
                      ),
                    ),
                    Text(fontSize.round().toString()),
                  ],
                ),
                Text('دوران النص: ${(rotation * 180 / 3.141592653589793).round()}°'),
                Slider(
                  value: rotation.clamp(-3.141592653589793, 3.141592653589793).toDouble(),
                  min: -3.141592653589793,
                  max: 3.141592653589793,
                  onChanged: (value) => setDialogState(() => rotation = value),
                ),
                Wrap(
                  spacing: 10,
                  children: [
                    for (final color in <String>['#FFFFFFFF','#FFFFD166','#FFFF6B6B','#FF75E0C1','#FF111111'])
                      GestureDetector(
                        onTap: () => setDialogState(() => colorHex = color),
                        child: Container(
                          width: 30,
                          height: 30,
                          decoration: BoxDecoration(
                            color: Color(int.parse(color.substring(1), radix: 16)),
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: colorHex == color ? _purple : Colors.white30,
                              width: colorHex == color ? 3 : 1,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('إلغاء')),
            FilledButton(
              onPressed: () {
                final value = textController.text.trim();
                if (value.isEmpty) return;
                Navigator.pop(
                  dialogContext,
                  TextDesignLayer(
                    id: existing?.id ?? DateTime.now().microsecondsSinceEpoch.toString(),
                    text: value,
                    x: x,
                    y: y,
                    fontSize: fontSize,
                    color: colorHex,
                    bold: existing?.bold ?? true,
                    rotation: rotation,
                  ),
                );
              },
              child: const Text('حفظ الطبقة'),
            ),
          ],
        ),
      ),
    );
    textController.dispose();
    if (result == null || !mounted) return;
    setState(() {
      final index = _textLayers.indexWhere((layer) => layer.id == result.id);
      if (index >= 0) {
        _textLayers[index] = result;
      } else {
        _textLayers = [..._textLayers, result];
        _layerOrder = [..._effectiveLayerOrder, DesignLayerOrderEntry(kind: DesignLayerKind.text, id: result.id)];
      }
      _selectedLayerKey = 'text:${result.id}';
      _status = 'تم تحديث طبقات التصميم';
    });
  }

  void _moveTextLayer(String id, double dx, double dy, Size canvasSize) {
    if (canvasSize.width <= 0 || canvasSize.height <= 0) return;
    setState(() {
      _textLayers = _textLayers.map((layer) {
        if (layer.id != id) return layer;
        return layer.copyWith(
          x: (layer.x + dx / canvasSize.width).clamp(0.0, 0.88).toDouble(),
          y: (layer.y + dy / canvasSize.height).clamp(0.0, 0.94).toDouble(),
        );
      }).toList();
    });
  }

  Future<void> _addImageLayer() async {
    final picked = await _picker.pickImage(source: ImageSource.gallery, imageQuality: 100);
    if (picked == null || !mounted) return;
    final bytes = await picked.readAsBytes();
    if (!mounted) return;
    final layer = ImageDesignLayer(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      assetKey: 'asset_${DateTime.now().microsecondsSinceEpoch}',
      assetBase64: base64Encode(bytes),
      x: 0.20,
      y: 0.20,
      width: 0.42,
      height: 0.42,
    );
    setState(() {
      _imageLayers = [..._imageLayers, layer];
      _layerOrder = [..._effectiveLayerOrder, DesignLayerOrderEntry(kind: DesignLayerKind.image, id: layer.id)];
      _selectedLayerKey = 'image:${layer.id}';
      _status = 'تمت إضافة طبقة صورة';
    });
  }

  Future<void> _editImageLayer(ImageDesignLayer layer) async {
    double x = layer.x;
    double y = layer.y;
    double width = layer.width;
    double height = layer.height;
    double rotation = layer.rotation;
    double opacity = layer.opacity;
    double frameWidth = layer.frameWidth;
    String mask = layer.mask;
    String frameColor = layer.frameColor;
    final updated = await showDialog<ImageDesignLayer>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('خصائص طبقة الصورة'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('الموقع الأفقي: ${(x * 100).round()}%'),
                Slider(value: x.clamp(0.0, 0.88).toDouble(), min: 0, max: 0.88, onChanged: (v) => setDialogState(() => x = v)),
                Text('الموقع الرأسي: ${(y * 100).round()}%'),
                Slider(value: y.clamp(0.0, 0.94).toDouble(), min: 0, max: 0.94, onChanged: (v) => setDialogState(() => y = v)),
                Text('العرض: ${(width * 100).round()}%'),
                Slider(
                  value: width.clamp(0.08, 1.0).toDouble(),
                  min: 0.08,
                  max: 1,
                  onChanged: (value) => setDialogState(() => width = value),
                ),
                Text('الارتفاع: ${(height * 100).round()}%'),
                Slider(
                  value: height.clamp(0.08, 1.0).toDouble(),
                  min: 0.08,
                  max: 1,
                  onChanged: (value) => setDialogState(() => height = value),
                ),
                Text('شكل الصورة'),
                SegmentedButton<String>(segments: const [ButtonSegment(value: 'rectangle', label: Text('مربع')), ButtonSegment(value: 'rounded', label: Text('مستدير')), ButtonSegment(value: 'circle', label: Text('دائري'))], selected: {mask}, onSelectionChanged: (values) => setDialogState(() => mask = values.first)),
                Text('شفافية: ${(opacity * 100).round()}%'),
                Slider(value: opacity.clamp(0.0, 1.0).toDouble(), min: 0, max: 1, onChanged: (v) => setDialogState(() => opacity = v)),
                Text('سُمك الإطار: ${frameWidth.round()} px'),
                Slider(value: frameWidth.clamp(0.0, 24.0).toDouble(), min: 0, max: 24, onChanged: (v) => setDialogState(() => frameWidth = v)),
                Wrap(spacing: 8, children: [for (final color in <String>['#FFFFFFFF', '#FFFFD166', '#FF9B70FF', '#FF111111']) GestureDetector(onTap: () => setDialogState(() => frameColor = color), child: Container(width: 28, height: 28, decoration: BoxDecoration(color: Color(int.parse(color.substring(1), radix: 16)), shape: BoxShape.circle, border: Border.all(color: frameColor == color ? Colors.white : Colors.white24, width: 2))))]),
                Text('الدوران: ${(rotation * 180 / 3.141592653589793).round()}°'),
                Slider(
                  value: rotation.clamp(-3.141592653589793, 3.141592653589793).toDouble(),
                  min: -3.141592653589793,
                  max: 3.141592653589793,
                  onChanged: (value) => setDialogState(() => rotation = value),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(
                dialogContext,
                layer.copyWith(x: x, y: y, width: width, height: height, rotation: rotation, opacity: opacity, mask: mask, frameWidth: frameWidth, frameColor: frameColor),
              ),
              child: const Text('تطبيق'),
            ),
          ],
        ),
      ),
    );
    if (updated == null || !mounted) return;
    setState(() {
      _imageLayers = _imageLayers
          .map((item) => item.id == updated.id ? updated : item)
          .toList();
      _selectedLayerKey = 'image:${updated.id}';
      _status = 'تم تحديث خصائص طبقة الصورة';
    });
  }

  Future<void> _addShapeLayer({ShapeDesignLayer? existing}) async {
    String shape = existing?.shape ?? 'rectangle';
    String fill = existing?.fillColor ?? '#669B70FF';
    String stroke = existing?.strokeColor ?? '#FFFFFFFF';
    double x = existing?.x ?? 0.12;
    double y = existing?.y ?? 0.18;
    double width = existing?.width ?? 0.48;
    double height = existing?.height ?? 0.24;
    double strokeWidth = existing?.strokeWidth ?? 0;
    double rotation = existing?.rotation ?? 0;
    final result = await showDialog<ShapeDesignLayer>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(existing == null ? 'إضافة شكل هندسي' : 'تعديل الشكل'),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              SegmentedButton<String>(
                segments: const [
                  ButtonSegment(value: 'rectangle', label: Text('مستطيل')),
                  ButtonSegment(value: 'rounded', label: Text('مستدير')),
                  ButtonSegment(value: 'circle', label: Text('دائرة')),
                  ButtonSegment(value: 'line', label: Text('خط')),
                ],
                selected: {shape},
                onSelectionChanged: (v) => setDialogState(() => shape = v.first),
              ),
              Text('الموقع الأفقي ${(x * 100).round()}%'),
              Slider(value: x, min: 0, max: 0.88, onChanged: (v) => setDialogState(() => x = v)),
              Text('الموقع الرأسي ${(y * 100).round()}%'),
              Slider(value: y, min: 0, max: 0.94, onChanged: (v) => setDialogState(() => y = v)),
              Text('العرض ${(width * 100).round()}%'),
              Slider(value: width, min: 0.08, max: 0.9, onChanged: (v) => setDialogState(() => width = v)),
              Text('الارتفاع ${(height * 100).round()}%'),
              Slider(value: height, min: 0.04, max: 0.8, onChanged: (v) => setDialogState(() => height = v)),
              Text('سُمك الحد ${strokeWidth.round()}'),
              Slider(value: strokeWidth, min: 0, max: 24, onChanged: (v) => setDialogState(() => strokeWidth = v)),
              Text('الدوران ${(rotation * 180 / 3.14159).round()}°'),
              Slider(value: rotation, min: -3.14159, max: 3.14159, onChanged: (v) => setDialogState(() => rotation = v)),
              const Align(alignment: Alignment.centerRight, child: Text('لون الشكل')),
              Wrap(spacing: 8, children: [for (final color in <String>['#669B70FF', '#66FFD166', '#66FF6B6B', '#66000000', '#66FFFFFF']) GestureDetector(onTap: () => setDialogState(() => fill = color), child: Container(width: 30, height: 30, decoration: BoxDecoration(color: Color(int.parse(color.substring(1), radix: 16)), shape: BoxShape.circle, border: Border.all(color: fill == color ? Colors.white : Colors.white24, width: 2))))]),
              const Align(alignment: Alignment.centerRight, child: Text('لون الحد')),
              Wrap(spacing: 8, children: [for (final color in <String>['#FFFFFFFF', '#FFFFD166', '#FF9B70FF', '#FF111111']) GestureDetector(onTap: () => setDialogState(() => stroke = color), child: Container(width: 28, height: 28, decoration: BoxDecoration(color: Color(int.parse(color.substring(1), radix: 16)), shape: BoxShape.circle, border: Border.all(color: stroke == color ? _purple : Colors.white24, width: 2))))]),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('إلغاء')),
            FilledButton(onPressed: () => Navigator.pop(dialogContext, ShapeDesignLayer(
              id: existing?.id ?? DateTime.now().microsecondsSinceEpoch.toString(),
              shape: shape, x: x, y: y, width: width, height: height,
              fillColor: fill, strokeColor: stroke, strokeWidth: strokeWidth, rotation: rotation,
            )), child: const Text('حفظ الشكل')),
          ],
        ),
      ),
    );
    if (result == null || !mounted) return;
    setState(() {
      final index = _shapeLayers.indexWhere((item) => item.id == result.id);
      if (index < 0) {
        _shapeLayers = [..._shapeLayers, result];
        _layerOrder = [..._effectiveLayerOrder, DesignLayerOrderEntry(kind: DesignLayerKind.shape, id: result.id)];
      } else {
        _shapeLayers[index] = result;
      }
      _selectedLayerKey = 'shape:${result.id}';
      _status = 'تم تحديث الأشكال الهندسية';
    });
  }

  void _moveShapeLayer(String id, double dx, double dy, Size canvasSize) {
    if (canvasSize.width <= 0 || canvasSize.height <= 0) return;
    setState(() {
      _shapeLayers = _shapeLayers.map((layer) => layer.id == id
        ? layer.copyWith(x: (layer.x + dx / canvasSize.width).clamp(0.0, 0.88).toDouble(), y: (layer.y + dy / canvasSize.height).clamp(0.0, 0.94).toDouble())
        : layer).toList();
    });
  }

  void _moveImageLayer(String id, double dx, double dy, Size canvasSize) {
    if (canvasSize.width <= 0 || canvasSize.height <= 0) return;
    setState(() {
      _imageLayers = _imageLayers.map((layer) {
        if (layer.id != id) return layer;
        return layer.copyWith(
          x: (layer.x + dx / canvasSize.width).clamp(0.0, 0.88).toDouble(),
          y: (layer.y + dy / canvasSize.height).clamp(0.0, 0.94).toDouble(),
        );
      }).toList();
    });
  }

  Future<void> _manageLayers() async {
    if (_currentImageBytes == null) {
      _message('اختر صورة أو قالبًا أولًا');
      return;
    }
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  const Expanded(
                    child: Text('طبقات التصميم',
                        style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                  ),
                  FilledButton.icon(
                    onPressed: () {
                      Navigator.pop(sheetContext);
                      _addTextLayer();
                    },
                    icon: const Icon(Icons.add),
                    label: const Text('إضافة نص'),
                  ),
                  const SizedBox(width: 8),
                  OutlinedButton.icon(
                    onPressed: () {
                      Navigator.pop(sheetContext);
                      _addImageLayer();
                    },
                    icon: const Icon(Icons.add_photo_alternate_outlined),
                    label: const Text('إضافة صورة'),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              if (_textLayers.isEmpty && _imageLayers.isEmpty && _shapeLayers.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(20),
                  child: Text('لا توجد طبقات بعد. أضف نصًا أو صورة مستقلة إلى التصميم.'),
                ),
              ..._textLayers.map((layer) => ListTile(
                  leading: const Icon(Icons.title),
                  title: Text(layer.text, maxLines: 1, overflow: TextOverflow.ellipsis),
                  subtitle: Text('X: ${layer.x.toStringAsFixed(2)} • Y: ${layer.y.toStringAsFixed(2)}'),
                  onTap: () {
                    Navigator.pop(sheetContext);
                    _addTextLayer(existing: layer);
                  },
                  trailing: Wrap(
                    spacing: 0,
                    children: [
                      IconButton(
                        tooltip: 'رفع الطبقة',
                        icon: const Icon(Icons.arrow_upward_rounded),
                        onPressed: () {
                          _moveLayerOrder(DesignLayerKind.text, layer.id, 1);
                          Navigator.pop(sheetContext);
                          _manageLayers();
                        },
                      ),
                      IconButton(
                        tooltip: 'خفض الطبقة',
                        icon: const Icon(Icons.arrow_downward_rounded),
                        onPressed: () {
                          _moveLayerOrder(DesignLayerKind.text, layer.id, -1);
                          Navigator.pop(sheetContext);
                          _manageLayers();
                        },
                      ),
                      IconButton(
                        icon: const Icon(Icons.delete_outline, color: Colors.redAccent),
                        onPressed: () {
                          setState(() => _textLayers = _textLayers.where((item) => item.id != layer.id).toList());
                          Navigator.pop(sheetContext);
                          _manageLayers();
                        },
                      ),
                    ],
                  ),
                )),
              ..._shapeLayers.map((layer) => ListTile(
                leading: const Icon(Icons.category_outlined),
                title: Text('شكل: ${layer.shape}'),
                subtitle: Text('الموقع ${(layer.x * 100).round()}% • العرض ${(layer.width * 100).round()}%'),
                onTap: () { Navigator.pop(sheetContext); _addShapeLayer(existing: layer); },
                trailing: Wrap(spacing: 0, children: [
                  IconButton(tooltip: 'رفع الطبقة', icon: const Icon(Icons.arrow_upward_rounded), onPressed: () { _moveLayerOrder(DesignLayerKind.shape, layer.id, 1); Navigator.pop(sheetContext); _manageLayers(); }),
                  IconButton(tooltip: 'خفض الطبقة', icon: const Icon(Icons.arrow_downward_rounded), onPressed: () { _moveLayerOrder(DesignLayerKind.shape, layer.id, -1); Navigator.pop(sheetContext); _manageLayers(); }),
                  IconButton(icon: const Icon(Icons.delete_outline, color: Colors.redAccent), onPressed: () { setState(() => _shapeLayers = _shapeLayers.where((item) => item.id != layer.id).toList()); Navigator.pop(sheetContext); _manageLayers(); }),
                ]),
              )),
              ..._imageLayers.map((layer) => ListTile(
                leading: const Icon(Icons.image_outlined),
                title: const Text('طبقة صورة'),
                subtitle: Text('العرض: ${(layer.width * 100).round()}% • اضغط لتغيير الحجم والدوران'),
                onTap: () {
                  Navigator.pop(sheetContext);
                  _editImageLayer(layer);
                },
                trailing: Wrap(
                  spacing: 0,
                  children: [
                    IconButton(
                      tooltip: 'رفع الطبقة',
                      icon: const Icon(Icons.arrow_upward_rounded),
                      onPressed: () {
                        _moveLayerOrder(DesignLayerKind.image, layer.id, 1);
                        Navigator.pop(sheetContext);
                        _manageLayers();
                      },
                    ),
                    IconButton(
                      tooltip: 'خفض الطبقة',
                      icon: const Icon(Icons.arrow_downward_rounded),
                      onPressed: () {
                        _moveLayerOrder(DesignLayerKind.image, layer.id, -1);
                        Navigator.pop(sheetContext);
                        _manageLayers();
                      },
                    ),
                    IconButton(
                      icon: const Icon(Icons.delete_outline, color: Colors.redAccent),
                      onPressed: () {
                        setState(() => _imageLayers = _imageLayers.where((item) => item.id != layer.id).toList());
                        Navigator.pop(sheetContext);
                        _manageLayers();
                      },
                    ),
                  ],
                ),
              )),
              const SizedBox(height: 10),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _saveImage() async {
    final bytes = _currentImageBytes;
    if (bytes == null || _saving || _busy) {
      if (bytes == null) _message('لا توجد صورة لحفظها');
      return;
    }
    setState(() => _saving = true);
    try {
      final exportBytes = await LayerComposer.compose(bytes, _textLayers, imageLayers: _imageLayers, shapeLayers: _shapeLayers, layerOrder: _effectiveLayerOrder);
      await Gal.putImageBytes(
        exportBytes,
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

  Future<void> _runAiCommand({bool selectRegion = false}) async {
    final prompt = _promptController.text.trim();
    if (_busy) return;
    if (prompt.isEmpty) {
      _message('اكتب وصف التعديل أولًا، مثل: غيّر الخلفية إلى شاطئ وقت الغروب.');
      return;
    }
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
    final configuredEndpoint = Uri.tryParse(_aiBackendUrl.trim());
    if (_aiBackendUrl.trim().isEmpty ||
        configuredEndpoint == null ||
        configuredEndpoint.scheme != 'https' ||
        configuredEndpoint.host.isEmpty ||
        !configuredEndpoint.path.endsWith('/image-edit')) {
      _message(
        'خدمة AI غير متصلة بالخادم بعد. يلزم نشر خادم AI وضبط '
        'AI_BACKEND_URL بعنوان HTTPS ينتهي بـ /image-edit في إعدادات البناء. '
        'لن يعمل الوصف قبل اكتمال هذا الربط.',
      );
      return;
    }
    final currentToken = await AiAuthService.instance.getAccessToken();
    if (currentToken == null) {
      await _signInForAi();
      if (!mounted || await AiAuthService.instance.getAccessToken() == null) {
        return;
      }
    }
    final decodedForAi = img.decodeImage(_currentImageBytes!);
    if (decodedForAi == null) {
      _message('صيغة الصورة غير مدعومة');
      return;
    }
    var normalizedForAi = img.bakeOrientation(decodedForAi);
    if (normalizedForAi.width * normalizedForAi.height > 16000000 ||
        normalizedForAi.width > 4096 ||
        normalizedForAi.height > 4096) {
      normalizedForAi = img.copyResize(
        normalizedForAi,
        width: normalizedForAi.width >= normalizedForAi.height ? 4096 : null,
        height: normalizedForAi.height > normalizedForAi.width ? 4096 : null,
        interpolation: img.Interpolation.average,
      );
    }
    final normalizedBytes = Uint8List.fromList(img.encodePng(normalizedForAi));
    final composedImage = await LayerComposer.compose(
      normalizedBytes,
      _textLayers,
      imageLayers: _imageLayers,
      shapeLayers: _shapeLayers,
      layerOrder: _effectiveLayerOrder,
    );
    if (selectRegion) {
      final selection = await Navigator.of(context).push<AiRegionEditResult>(
        MaterialPageRoute<AiRegionEditResult>(
          builder: (_) => AiRegionEditorScreen(
            imageBytes: composedImage,
            initialPrompt: prompt,
          ),
        ),
      );
      if (selection == null || !mounted) return;
      await _sendPromptToBackend(
        selection.prompt,
        maskBytes: selection.maskBytes,
        sourceImageBytes: composedImage,
      );
      return;
    }

    // A fully transparent mask marks the complete image as editable.
    // The compositor then applies the generated result to the full canvas.
    final fullMaskBytes = AiFullImageMask.createPng(
      width: normalizedForAi.width,
      height: normalizedForAi.height,
    );
    await _sendPromptToBackend(
      prompt,
      maskBytes: fullMaskBytes,
      sourceImageBytes: composedImage,
    );
  }

  Future<void> _runAiObjectRemoval() async {
    if (_currentImageBytes == null) {
      _message('افتح صورة أولًا ثم اختر العنصر الذي تريد حذفه');
      return;
    }
    _promptController.text =
        'أزل العنصر المحدد بالكامل، وأعد بناء الخلفية خلفه بشكل طبيعي وواقعي مع الحفاظ على بقية الصورة كما هي.';
    await _runAiCommand(selectRegion: true);
  }

  Future<bool> _applyLocalImageCommand(String command) async {
    final source = _currentImageBytes;
    if (source == null) return false;

    String? operation;
    String? completedLabel;

    if (_hasAny(command, ['تفتيح', 'افتح الصورة', 'زود الإضاءة', 'أكثر سطوع', 'brighten', 'brighter'])) {
      operation = 'brighten';
      completedLabel = 'تم تفتيح الصورة';
    } else if (_hasAny(command, ['تغميق', 'قلل الإضاءة', 'أغمق', 'darken', 'darker'])) {
      operation = 'darken';
      completedLabel = 'تم تغميق الصورة';
    } else if (_hasAny(command, ['التباين', 'زود التباين', 'contrast'])) {
      operation = 'contrast';
      completedLabel = 'تم تحسين التباين';
    } else if (_hasAny(command, ['التشبع', 'تشبع الألوان', 'زود تشبع', 'الألوان أقوى', 'زود الألوان', 'saturation'])) {
      operation = 'saturation';
      completedLabel = 'تم تعزيز تشبع الألوان';
    } else if (_hasAny(command, ['أبيض وأسود', 'ابيض واسود', 'رمادي', 'grayscale', 'black and white'])) {
      operation = 'grayscale';
      completedLabel = 'تم تحويل الصورة إلى أبيض وأسود';
    } else if (_hasAny(command, ['سيبيا', 'sepia'])) {
      operation = 'sepia';
      completedLabel = 'تم تطبيق تأثير سيبيا';
    } else if (_hasAny(command, ['اعكس الصورة', 'اقلب أفقي', 'انعكاس أفقي', 'flip horizontal', 'mirror'])) {
      operation = 'flip';
      completedLabel = 'تم عكس الصورة أفقيًا';
    } else if (_hasAny(command, ['لف الصورة', 'تدوير 90', 'دور الصورة', 'rotate 90'])) {
      operation = 'rotate';
      completedLabel = 'تم تدوير الصورة 90 درجة';
    } else if (_hasAny(command, ['تدوير 180', 'rotate 180'])) {
      operation = 'rotate180';
      completedLabel = 'تم تدوير الصورة 180 درجة';
    } else if (_hasAny(command, ['تدوير 270', 'rotate 270'])) {
      operation = 'rotate270';
      completedLabel = 'تم تدوير الصورة 270 درجة';
    } else if (_hasAny(command, ['اقلب رأسيًا', 'انعكاس رأسي', 'flip vertical'])) {
      operation = 'flipVertical';
      completedLabel = 'تم عكس الصورة رأسيًا';
    } else if (_hasAny(command, ['اعكس الألوان', 'عكس الألوان', 'invert'])) {
      operation = 'invert';
      completedLabel = 'تم عكس ألوان الصورة';
    } else if (_hasAny(command, ['تمويه', 'blur'])) {
      operation = 'blur';
      completedLabel = 'تم تطبيق تمويه ناعم على الصورة';
    } else if (_hasAny(command, ['تظليل الأطراف', 'تظليل', 'vignette'])) {
      operation = 'vignette';
      completedLabel = 'تم إضافة تظليل احترافي للأطراف';
    } else if (_hasAny(command, ['فسيفساء', 'pixelate', 'بكسلة'])) {
      operation = 'pixelate';
      completedLabel = 'تم تطبيق تأثير الفسيفساء';
    } else if (_hasAny(command, ['تأثير بارز', 'بارز', 'emboss'])) {
      operation = 'emboss';
      completedLabel = 'تم تطبيق التأثير البارز';
    } else if (_hasAny(command, ['رسم بالقلم', 'رسم', 'sketch'])) {
      operation = 'sketch';
      completedLabel = 'تم تحويل الصورة إلى رسم بالقلم';
    } else if (_hasAny(command, ['أبرز حواف', 'الحواف', 'edges'])) {
      operation = 'edges';
      completedLabel = 'تم إبراز حواف الصورة';
    } else if (_hasAny(command, ['gamma bright', 'جاما فاتح'])) {
      operation = 'gammaBright';
      completedLabel = 'تم تفتيح الدرجات المتوسطة';
    } else if (_hasAny(command, ['gamma dark', 'جاما داكن'])) {
      operation = 'gammaDark';
      completedLabel = 'تم تعميق الدرجات اللونية';
    } else if (_hasAny(command, ['exposure up', 'تعريض +'])) {
      operation = 'exposureUp';
      completedLabel = 'تم رفع التعريض';
    } else if (_hasAny(command, ['exposure down', 'تعريض −'])) {
      operation = 'exposureDown';
      completedLabel = 'تم خفض التعريض';
    } else if (_hasAny(command, ['hue warm', 'دفء اللون'])) {
      operation = 'hueWarm';
      completedLabel = 'تم إضافة دفء لوني';
    } else if (_hasAny(command, ['hue cool', 'برودة اللون'])) {
      operation = 'hueCool';
      completedLabel = 'تم إضافة برودة لونية';
    } else if (_hasAny(command, ['bleach'])) {
      operation = 'bleach';
      completedLabel = 'تم تطبيق تأثير Bleach Film';
    } else if (_hasAny(command, ['solarize'])) {
      operation = 'solarize';
      completedLabel = 'تم تطبيق تأثير Solarize';
    } else if (_hasAny(command, ['normalize', 'توازن تلقائي'])) {
      operation = 'normalize';
      completedLabel = 'تم تحسين توزيع درجات الإضاءة';
    }

    if (operation == null || completedLabel == null) return false;

    setState(() {
      _busy = true;
      _status = 'جاري تطبيق التعديل محليًا...';
    });
    try {
      final output = await compute<Map<String, Object?>, Uint8List>(
        processImageInBackground,
        <String, Object?>{
          'source': source,
          'options': <String, Object?>{'operation': operation},
        },
      );
      if (!mounted) return true;
      _setEditedImage(output, completedLabel);
      _promptController.clear();
      _message(completedLabel);
    } catch (error) {
      _message('تعذر تطبيق التعديل المحلي: ' + error.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    return true;
  }

  Future<void> _runQuickOperation(String command) async {
    if (_currentImageBytes == null) {
      _message('اختر صورة أولًا لاستخدام أدوات التعديل');
      return;
    }
    await _applyLocalImageCommand(command);
  }

  Future<void> _openFilters() async {
    if (_currentImageBytes == null) {
      _message('اختر صورة أولًا لاستخدام التأثيرات');
      return;
    }
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF1C1926),
      builder: (sheetContext) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(18, 10, 18, 26),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: const [
                        Text('التأثيرات الاحترافية',
                          style: TextStyle(fontSize: 21, fontWeight: FontWeight.bold)),
                        SizedBox(height: 5),
                        Text(
                          'اختر تأثيرًا لتطبيقه على الصورة. المعالجة تتم محليًا على الجهاز.',
                          textDirection: TextDirection.rtl,
                          style: TextStyle(color: Colors.white60, fontSize: 12)),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'إغلاق الأدوات',
                    onPressed: () => Navigator.of(sheetContext).pop(),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              const Text('الألوان والإضاءة',
                style: TextStyle(fontWeight: FontWeight.bold, color: Color(0xFFD7C4FF))),
              const SizedBox(height: 9),
              _effectGrid(sheetContext, <({String label, String command, IconData icon})>[
                (label: 'أبيض وأسود', command: 'حوّل الصورة إلى أبيض وأسود', icon: Icons.tonality_rounded),
                (label: 'سيبيا', command: 'طبّق سيبيا', icon: Icons.filter_vintage_rounded),
                (label: 'ألوان أقوى', command: 'زود تشبع الألوان', icon: Icons.palette_outlined),
                (label: 'تباين', command: 'زود التباين', icon: Icons.contrast_rounded),
                (label: 'تفتيح', command: 'زود الإضاءة', icon: Icons.wb_sunny_outlined),
                (label: 'تغميق', command: 'قلل الإضاءة', icon: Icons.nightlight_outlined),
                (label: 'عكس الألوان', command: 'اعكس الألوان', icon: Icons.invert_colors_outlined),
              ]),
              const SizedBox(height: 18),
              const Text('التأثيرات الإبداعية',
                style: TextStyle(fontWeight: FontWeight.bold, color: Color(0xFFD7C4FF))),
              const SizedBox(height: 9),
              _effectGrid(sheetContext, <({String label, String command, IconData icon})>[
                (label: 'تمويه ناعم', command: 'طبّق تمويه على الصورة', icon: Icons.blur_on_rounded),
                (label: 'تظليل الأطراف', command: 'أضف تظليلًا للأطراف', icon: Icons.lens_blur_rounded),
                (label: 'فسيفساء', command: 'طبّق تأثير الفسيفساء', icon: Icons.grid_on_rounded),
                (label: 'بارز', command: 'طبّق تأثير بارز', icon: Icons.texture_rounded),
                (label: 'رسم بالقلم', command: 'حوّل الصورة إلى رسم بالقلم', icon: Icons.draw_rounded),
                (label: 'إبراز الحواف', command: 'أبرز حواف الصورة', icon: Icons.auto_fix_high_rounded),
              ]),
              const SizedBox(height: 18),
              const Text('التحكم اللوني المتقدم',
                style: TextStyle(fontWeight: FontWeight.bold, color: Color(0xFFD7C4FF))),
              const SizedBox(height: 9),
              _effectGrid(sheetContext, <({String label, String command, IconData icon})>[
                (label: 'جاما فاتح', command: 'gamma bright', icon: Icons.light_mode_outlined),
                (label: 'جاما داكن', command: 'gamma dark', icon: Icons.dark_mode_outlined),
                (label: 'تعريض +', command: 'exposure up', icon: Icons.exposure_plus_1_rounded),
                (label: 'تعريض −', command: 'exposure down', icon: Icons.exposure_minus_1_rounded),
                (label: 'دفء اللون', command: 'hue warm', icon: Icons.wb_twilight_rounded),
                (label: 'برودة اللون', command: 'hue cool', icon: Icons.ac_unit_rounded),
                (label: 'Bleach Film', command: 'bleach', icon: Icons.movie_filter_outlined),
                (label: 'Solarize', command: 'solarize', icon: Icons.sunny_snowing),
                (label: 'توازن تلقائي', command: 'normalize', icon: Icons.auto_fix_high_rounded),
              ]),
              const SizedBox(height: 18),
              const Text('التحويل والاتجاه',
                style: TextStyle(fontWeight: FontWeight.bold, color: Color(0xFFD7C4FF))),
              const SizedBox(height: 9),
              _effectGrid(sheetContext, <({String label, String command, IconData icon})>[
                (label: 'انعكاس أفقي', command: 'اعكس الصورة أفقيًا', icon: Icons.flip_rounded),
                (label: 'انعكاس رأسي', command: 'اقلب رأسيًا', icon: Icons.flip_camera_android_rounded),
                (label: 'دوران 90°', command: 'دور الصورة 90 درجة', icon: Icons.rotate_right_rounded),
                (label: 'دوران 180°', command: 'دوران 180', icon: Icons.sync_rounded),
                (label: 'دوران 270°', command: 'دوران 270', icon: Icons.rotate_left_rounded),
              ]),
            ],
          ),
        ),
      ),
    );
  }

  Widget _effectGrid(
    BuildContext sheetContext,
    List<({String label, String command, IconData icon})> items,
  ) {
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: items.length,
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        crossAxisSpacing: 9,
        mainAxisSpacing: 9,
        childAspectRatio: 1.05,
      ),
      itemBuilder: (context, index) {
        final item = items[index];
        return Material(
          color: const Color(0xFF292435),
          borderRadius: BorderRadius.circular(16),
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: () {
              Navigator.pop(sheetContext);
              _runQuickOperation(item.command);
            },
            child: Padding(
              padding: const EdgeInsets.all(8),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(item.icon, color: _purple, size: 25),
                  const SizedBox(height: 8),
                  Text(item.label, textAlign: TextAlign.center,
                    textDirection: TextDirection.rtl,
                    style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600)),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Future<void> _sendPromptToBackend(String prompt, {required Uint8List maskBytes, required Uint8List sourceImageBytes}) async {
    final imageBytes = sourceImageBytes;
    if (imageBytes == null) return;
    final endpoint = Uri.tryParse(_aiBackendUrl);
    final isLoopback = endpoint != null &&
        (endpoint.host == 'localhost' ||
            endpoint.host == '127.0.0.1' ||
            endpoint.host == '::1');
    final isSecureEndpoint = endpoint != null &&
        endpoint.scheme == 'https' &&
        endpoint.userInfo.isEmpty &&
        endpoint.fragment.isEmpty;
    final isLocalDevelopmentEndpoint = !kReleaseMode &&
        isLoopback &&
        endpoint != null &&
        endpoint.scheme == 'http' &&
        endpoint.userInfo.isEmpty &&
        endpoint.fragment.isEmpty;
    if (endpoint == null ||
        !endpoint.hasAuthority ||
        endpoint.host.isEmpty ||
        endpoint.query.isNotEmpty ||
        (!isSecureEndpoint && !isLocalDevelopmentEndpoint)) {
      _message(
        'عنوان خادم AI غير آمن أو غير صالح. استخدم HTTPS، '
        'أو localhost أثناء التطوير فقط.',
      );
      return;
    }

    setState(() {
      _busy = true;
      _status = 'جاري تنفيذ أمر الذكاء الاصطناعي...';
    });
    try {
      // Keep the full-resolution image and mask on-device. Only send a
      // small PNG reference to FLUX.2 Klein (reference dimensions < 512px).
      final decodedReference = img.decodeImage(aiInputBytes);
      if (decodedReference == null) {
        throw Exception('تعذر تجهيز الصورة لإرسالها إلى نموذج AI');
      }
      final orientedReference = img.bakeOrientation(decodedReference);
      final referenceScale = math.min(
        1.0,
        511.0 / math.max(orientedReference.width, orientedReference.height),
      );
      final referenceWidth = math.max(
        1,
        (orientedReference.width * referenceScale).round(),
      ).toInt();
      final referenceHeight = math.max(
        1,
        (orientedReference.height * referenceScale).round(),
      ).toInt();
      final referenceImage = referenceScale < 1.0
          ? img.copyResize(
              orientedReference,
              width: referenceWidth,
              height: referenceHeight,
              interpolation: img.Interpolation.average,
            )
          : orientedReference;
      final referenceBytes = Uint8List.fromList(img.encodePng(referenceImage));

      final accessToken = await AiAuthService.instance.getAccessToken();
      if (accessToken == null || accessToken.isEmpty) {
        if (mounted) {
          setState(() => _aiSignedIn = false);
          _message('سجّل الدخول أولًا لاستخدام تعديل AI.');
        }
        return;
      }
      final request = http.MultipartRequest('POST', endpoint)
        ..headers['Authorization'] = 'Bearer $accessToken'
        ..fields['prompt'] = prompt
        ..files.add(
          http.MultipartFile.fromBytes(
            'image',
            referenceBytes,
            filename: 'reference.png',
            contentType: MediaType('image', 'png'),
          ),
        );
      final response = await request.send().timeout(const Duration(seconds: 120));
      final result = await response.stream.toBytes();
      if (!mounted) return;
      if (response.statusCode == 401 || response.statusCode == 403) {
        await AiAuthService.instance.signOut();
        if (mounted) setState(() => _aiSignedIn = false);
        throw Exception(
          'انتهت صلاحية تسجيل الدخول أو تم رفضه. سجّل الدخول مرة أخرى.',
        );
      }
      if (response.statusCode < 200 || response.statusCode >= 300) {
        final body = String.fromCharCodes(result);
        throw Exception(
          'خادم AI أعاد ' + response.statusCode.toString() + ': ' +
          (body.length > 180 ? body.substring(0, 180) : body),
        );
      }
      if (result.isEmpty) throw Exception('الخادم أعاد صورة فارغة');
      if (result.length > 20 * 1024 * 1024) {
        throw Exception('الصورة الناتجة أكبر من الحد المسموح به');
      }
      final contentType = (response.headers['content-type'] ?? '').toLowerCase();
      final isPng = contentType.startsWith('image/png') &&
          result.length >= 8 &&
          const <int>[137, 80, 78, 71, 13, 10, 26, 10]
              .asMap()
              .entries
              .every((entry) => result[entry.key] == entry.value);
      final isJpeg = contentType.startsWith('image/jpeg') &&
          result.length >= 3 &&
          result[0] == 0xff &&
          result[1] == 0xd8 &&
          result[2] == 0xff;
      if (!isPng && !isJpeg) {
        throw Exception('الخادم أعاد صورة بصيغة غير مدعومة أو ملفًا غير صالح');
      }
      // Undo should restore the exact flattened image sent to the AI service.
      final compositedResult = AiMaskCompositor.composite(
        originalBytes: aiInputBytes,
        generatedBytes: result,
        maskBytes: maskBytes,
      );
      _currentImageBytes = aiInputBytes;
      _setEditedImage(compositedResult, 'اكتمل تعديل AI');
      setState(() {
        _textLayers = <TextDesignLayer>[];
        _imageLayers = <ImageDesignLayer>[];
        _layerOrder = <DesignLayerOrderEntry>[];
        _shapeLayers = <ShapeDesignLayer>[];
      });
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
    const designWidth = 1080.0;
    const designHeight = 1350.0;
    final dimensions = (width: preset.width, height: preset.height);
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder, Rect.fromLTWH(
      0, 0, dimensions.width.toDouble(), dimensions.height.toDouble(),
    ));
    final background = Paint()
      ..shader = ui.Gradient.linear(
        Offset.zero,
        Offset(dimensions.width.toDouble(), dimensions.height.toDouble()),
        [preset.start, preset.end],
      );
    canvas.drawRect(
      Rect.fromLTWH(0, 0, dimensions.width.toDouble(), dimensions.height.toDouble()),
      background,
    );
    // Keep the artwork proportional. The selected export dimensions define
    // the output canvas; the template content is uniformly fitted inside it.
    final scale = math.min(
      dimensions.width / designWidth,
      dimensions.height / designHeight,
    );
    canvas.save();
    canvas.translate(
      (dimensions.width - designWidth * scale) / 2,
      (dimensions.height - designHeight * scale) / 2,
    );
    canvas.scale(scale);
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
    _drawText(canvas, preset.heading,
      const Rect.fromLTWH(105, 785, 870, 180),
      fontSize: 76, color: Colors.white, weight: FontWeight.bold);
    _drawText(canvas, preset.caption,
      const Rect.fromLTWH(105, 985, 870, 110),
      fontSize: 42, color: Colors.white.withValues(alpha: 0.90),
      weight: FontWeight.w500);
    _drawText(canvas, 'AI PHOTO EDITOR  •  YOUR CREATIVE SPACE',
      const Rect.fromLTWH(105, 1150, 870, 55),
      fontSize: 24, color: Colors.white.withValues(alpha: 0.75),
      weight: FontWeight.w600, direction: TextDirection.ltr);
    canvas.restore();
    final picture = recorder.endRecording();
    final image = await picture.toImage(dimensions.width, dimensions.height);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    picture.dispose();
    if (data == null) throw Exception('تعذر إنشاء صورة القالب');
    final bytes = data.buffer.asUint8List();
    if (img.decodeImage(bytes) == null) {
      throw Exception('ملف القالب الناتج غير صالح');
    }
    return bytes;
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
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (galleryContext) => TemplateGalleryScreen(
          onSelect: (preset) {
            Navigator.of(galleryContext).pop();
            _createFromPreset(preset);
          },
        ),
      ),
    );
  }

  Future<void> _createFromPreset(DesignPreset preset) async {
    if (mounted) {
      setState(() {
        _busy = true;
        _status = 'جاري إنشاء القالب: ' + preset.title;
      });
    }
    try {
      final bytes = await _renderPreset(preset);
      if (!mounted) return;
      _undoStack.clear();
      _redoStack.clear();
      setState(() {
        _currentImageBytes = bytes;
        _originalImageBytes = bytes;
        _currentProjectId = null;
        _currentProjectName = preset.title;
        _textLayers = <TextDesignLayer>[];
        _imageLayers = <ImageDesignLayer>[];
        _layerOrder = <DesignLayerOrderEntry>[];
        _shapeLayers = <ShapeDesignLayer>[];
        _selectedLayerKey = null;
        _busy = false;
        _status = 'قالب جاهز: ' + preset.title;
      });
      _message('تم إنشاء القالب بنجاح. يمكنك الآن تعديل النصوص وإضافة الصور.');
      await _openEditor();
    } catch (error) {
      if (mounted) {
        setState(() => _busy = false);
        _message('تعذر إنشاء القالب: ' + error.toString());
      }
    }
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
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: _busy || _currentImageBytes == null
                    ? null
                    : () => _runAiCommand(selectRegion: true),
                icon: const Icon(Icons.brush_rounded, size: 17),
                label: const Text('أريد تعديل جزء محدد بالفرشاة'),
                style: TextButton.styleFrom(
                  foregroundColor: Colors.white70,
                  visualDensity: VisualDensity.compact,
                ),
              ),
            ),
            Text(
              'اكتب طلبك واضغط إرسال لتعديل الصورة مباشرة، أو اختر الفرشاة لتحديد جزء فقط. يدعم العربية والإنجليزية.',
              textDirection: TextDirection.rtl,
              style: TextStyle(color: Colors.white.withValues(alpha: 0.48),
                  fontSize: 10),
            ),
          ],
        ),
      );

  Widget _layerSelectionFrame({required String key, required Widget child, required VoidCallback onSelect, required ValueChanged<Offset> onResize}) {
    final selected = _selectedLayerKey == key;
    return Stack(clipBehavior: Clip.none, children: [
      Positioned.fill(child: GestureDetector(onTap: onSelect, child: child)),
      if (selected) ...[
        Positioned.fill(child: IgnorePointer(child: DecoratedBox(decoration: BoxDecoration(border: Border.all(color: _purple, width: 2))))),
        Positioned(right: -9, bottom: -9, child: GestureDetector(
          onPanUpdate: (details) => onResize(details.delta),
          child: Container(width: 20, height: 20, decoration: BoxDecoration(color: _purple, border: Border.all(color: Colors.white, width: 2), shape: BoxShape.circle)),
        )),
      ],
    ]);
  }

  void _resizeLayer(DesignLayerKind kind, String id, double dx, double dy, Size canvasSize) {
    if (canvasSize.width <= 0 || canvasSize.height <= 0) return;
    setState(() {
      if (kind == DesignLayerKind.image) {
        _imageLayers = _imageLayers.map((layer) => layer.id == id ? layer.copyWith(width: (layer.width + dx / canvasSize.width).clamp(0.08, 1.0).toDouble(), height: (layer.height + dy / canvasSize.height).clamp(0.08, 1.0).toDouble()) : layer).toList();
      } else if (kind == DesignLayerKind.shape) {
        _shapeLayers = _shapeLayers.map((layer) => layer.id == id ? layer.copyWith(width: (layer.width + dx / canvasSize.width).clamp(0.08, 0.95).toDouble(), height: (layer.height + dy / canvasSize.height).clamp(0.04, 0.9).toDouble()) : layer).toList();
      } else {
        _textLayers = _textLayers.map((layer) => layer.id == id ? layer.copyWith(fontSize: (layer.fontSize + dy * 0.35).clamp(12.0, 180.0).toDouble()) : layer).toList();
      }
    });
  }

  T? _findLayer<T>(Iterable<T> layers, bool Function(T layer) matches) {
    for (final layer in layers) {
      if (matches(layer)) return layer;
    }
    return null;
  }

  void _duplicateSelectedLayer() {
    final key = _selectedLayerKey;
    if (key == null) return;
    final id = DateTime.now().microsecondsSinceEpoch.toString();
    setState(() {
      if (key.startsWith('text:')) {
        final source = _findLayer(_textLayers, (item) => item.id == key.substring(5));
        if (source == null) return;
        final copy = TextDesignLayer(id: id, text: source.text, x: (source.x + 0.03).clamp(0.0, 0.88).toDouble(), y: (source.y + 0.03).clamp(0.0, 0.94).toDouble(), fontSize: source.fontSize, color: source.color, bold: source.bold, alignment: source.alignment, rotation: source.rotation);
        _textLayers = [..._textLayers, copy];
        _layerOrder = [..._effectiveLayerOrder, DesignLayerOrderEntry(kind: DesignLayerKind.text, id: id)];
        _selectedLayerKey = 'text:$id';
      } else if (key.startsWith('image:')) {
        final source = _findLayer(_imageLayers, (item) => item.id == key.substring(6));
        if (source == null) return;
        final copy = ImageDesignLayer(id: id, assetKey: 'asset_$id', assetBase64: source.assetBase64, x: (source.x + 0.03).clamp(0.0, 0.88).toDouble(), y: (source.y + 0.03).clamp(0.0, 0.94).toDouble(), width: source.width, height: source.height, rotation: source.rotation, mask: source.mask, frameColor: source.frameColor, frameWidth: source.frameWidth, opacity: source.opacity);
        _imageLayers = [..._imageLayers, copy];
        _layerOrder = [..._effectiveLayerOrder, DesignLayerOrderEntry(kind: DesignLayerKind.image, id: id)];
        _selectedLayerKey = 'image:$id';
      } else if (key.startsWith('shape:')) {
        final source = _findLayer(_shapeLayers, (item) => item.id == key.substring(6));
        if (source == null) return;
        final copy = ShapeDesignLayer(id: id, shape: source.shape, x: (source.x + 0.03).clamp(0.0, 0.88).toDouble(), y: (source.y + 0.03).clamp(0.0, 0.94).toDouble(), width: source.width, height: source.height, fillColor: source.fillColor, strokeColor: source.strokeColor, strokeWidth: source.strokeWidth, rotation: source.rotation);
        _shapeLayers = [..._shapeLayers, copy];
        _layerOrder = [..._effectiveLayerOrder, DesignLayerOrderEntry(kind: DesignLayerKind.shape, id: id)];
        _selectedLayerKey = 'shape:$id';
      }
    });
  }

  void _deleteSelectedLayer() {
    final key = _selectedLayerKey;
    if (key == null) return;
    setState(() {
      if (key.startsWith('text:')) _textLayers = _textLayers.where((item) => item.id != key.substring(5)).toList();
      if (key.startsWith('image:')) _imageLayers = _imageLayers.where((item) => item.id != key.substring(6)).toList();
      if (key.startsWith('shape:')) _shapeLayers = _shapeLayers.where((item) => item.id != key.substring(6)).toList();
      _layerOrder = _effectiveLayerOrder.where((entry) => '${entry.kind.name}:${entry.id}' != key).toList();
      _selectedLayerKey = null;
    });
  }

  void _centerSelectedLayer() {
    final key = _selectedLayerKey;
    if (key == null) return;
    setState(() {
      if (key.startsWith('text:')) _textLayers = _textLayers.map((item) => item.id == key.substring(5) ? item.copyWith(x: 0.5, y: 0.5) : item).toList();
      if (key.startsWith('image:')) _imageLayers = _imageLayers.map((item) => item.id == key.substring(6) ? item.copyWith(x: (1 - item.width) / 2, y: (1 - item.height) / 2) : item).toList();
      if (key.startsWith('shape:')) _shapeLayers = _shapeLayers.map((item) => item.id == key.substring(6) ? item.copyWith(x: (1 - item.width) / 2, y: (1 - item.height) / 2) : item).toList();
    });
  }

  Widget _selectedLayerToolbar() => Positioned(
    right: 10, bottom: 10,
    child: Material(
      color: const Color(0xEE211D32),
      borderRadius: BorderRadius.circular(14),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          IconButton(tooltip: 'توسيط', visualDensity: VisualDensity.compact, onPressed: _centerSelectedLayer, icon: const Icon(Icons.center_focus_strong, color: Colors.white, size: 19)),
          IconButton(tooltip: 'نسخ الطبقة', visualDensity: VisualDensity.compact, onPressed: _duplicateSelectedLayer, icon: const Icon(Icons.copy_rounded, color: Colors.white, size: 19)),
          IconButton(tooltip: 'حذف الطبقة', visualDensity: VisualDensity.compact, onPressed: _deleteSelectedLayer, icon: const Icon(Icons.delete_outline_rounded, color: Colors.redAccent, size: 19)),
          IconButton(tooltip: 'إلغاء التحديد', visualDensity: VisualDensity.compact, onPressed: () => setState(() => _selectedLayerKey = null), icon: const Icon(Icons.close_rounded, color: Colors.white70, size: 19)),
        ]),
      ),
    ),
  );

  Widget _buildLayerPreview(
    DesignLayerOrderEntry entry,
    Size canvasSize,
    Offset canvasOrigin,
  ) {
    if (entry.kind == DesignLayerKind.shape) {
      ShapeDesignLayer? layer;
      for (final item in _shapeLayers) { if (item.id == entry.id) { layer = item; break; } }
      final selected = layer;
      if (selected == null) return const SizedBox.shrink();
      return Positioned(
        left: canvasOrigin.dx + selected.x * canvasSize.width,
        top: canvasOrigin.dy + selected.y * canvasSize.height,
        width: selected.width * canvasSize.width,
        height: selected.height * canvasSize.height,
        child: GestureDetector(
          onTap: () => setState(() => _selectedLayerKey = 'shape:${selected.id}'),
          onPanUpdate: (details) => _moveShapeLayer(
            selected.id, details.delta.dx, details.delta.dy, canvasSize),
          onDoubleTap: () => _addShapeLayer(existing: selected),
          child: _layerSelectionFrame(
            key: 'shape:${selected.id}',
            onSelect: () => setState(() => _selectedLayerKey = 'shape:${selected.id}'),
            onResize: (delta) => _resizeLayer(
              DesignLayerKind.shape, selected.id, delta.dx, delta.dy, canvasSize),
            child: Transform.rotate(
              angle: selected.rotation,
              child: CustomPaint(
                painter: _ShapeLayerPreviewPainter(
                  shape: selected.shape,
                  fill: Color(int.parse(selected.fillColor.substring(1), radix: 16)),
                  stroke: Color(int.parse(selected.strokeColor.substring(1), radix: 16)),
                  strokeWidth: selected.strokeWidth,
                ),
              ),
            ),
          ),
        ),
      );
    }
    if (entry.kind == DesignLayerKind.image) {
      ImageDesignLayer? layer;
      for (final item in _imageLayers) {
        if (item.id == entry.id) {
          layer = item;
          break;
        }
      }
      final selectedLayer = layer;
      if (selectedLayer == null) return const SizedBox.shrink();
      final maskRadius = Radius.circular((selectedLayer.width * canvasSize.width).clamp(0.0, 9999.0) * 0.12);
      final frameColor = Color(int.parse(selectedLayer.frameColor.substring(1), radix: 16));
      Widget imagePreview = Image.memory(base64Decode(selectedLayer.assetBase64), fit: BoxFit.cover, width: double.infinity, height: double.infinity);
      imagePreview = Opacity(opacity: selectedLayer.opacity.clamp(0.0, 1.0).toDouble(), child: selectedLayer.mask == 'circle' ? ClipOval(child: imagePreview) : selectedLayer.mask == 'rounded' ? ClipRRect(borderRadius: BorderRadius.all(maskRadius), child: imagePreview) : ClipRect(child: imagePreview));
      return Positioned(
        left: canvasOrigin.dx + selectedLayer.x * canvasSize.width,
        top: canvasOrigin.dy + selectedLayer.y * canvasSize.height,
        width: selectedLayer.width * canvasSize.width,
        height: selectedLayer.height * canvasSize.height,
        child: GestureDetector(
          onPanUpdate: (details) => _moveImageLayer(
            selectedLayer.id, details.delta.dx, details.delta.dy, canvasSize),
          child: _layerSelectionFrame(
            key: 'image:${selectedLayer.id}',
            onSelect: () => setState(() => _selectedLayerKey = 'image:${selectedLayer.id}'),
            onResize: (delta) => _resizeLayer(DesignLayerKind.image, selectedLayer.id, delta.dx, delta.dy, canvasSize),
            child: DecoratedBox(
            decoration: BoxDecoration(
              border: _selectedLayerKey == 'image:${selectedLayer.id}' ? Border.all(color: _purple, width: 2) : null,
            ),
            child: Transform.rotate(
              angle: selectedLayer.rotation,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  shape: selectedLayer.mask == 'circle' ? BoxShape.circle : BoxShape.rectangle,
                  borderRadius: selectedLayer.mask == 'rounded' ? BorderRadius.all(maskRadius) : null,
                  border: selectedLayer.frameWidth > 0 ? Border.all(color: frameColor, width: selectedLayer.frameWidth.clamp(0.0, 24.0)) : null,
                ),
                child: imagePreview,
              ),
            ),
            ),
          ),
        ),
      );
    }

    TextDesignLayer? layer;
    for (final item in _textLayers) {
      if (item.id == entry.id) {
        layer = item;
        break;
      }
    }
    final selectedLayer = layer;
    if (selectedLayer == null) return const SizedBox.shrink();
    return Positioned(
      left: canvasOrigin.dx + selectedLayer.x * canvasSize.width,
      top: canvasOrigin.dy + selectedLayer.y * canvasSize.height,
      child: GestureDetector(
        onTap: () => setState(() => _selectedLayerKey = 'text:${selectedLayer.id}'),
        onPanUpdate: (details) => _moveTextLayer(selectedLayer.id, details.delta.dx, details.delta.dy, canvasSize),
        onDoubleTap: () => _addTextLayer(existing: selectedLayer),
        child: Transform.rotate(
          angle: selectedLayer.rotation,
          child: _layerSelectionFrame(
            key: 'text:${selectedLayer.id}',
            onSelect: () => setState(() => _selectedLayerKey = 'text:${selectedLayer.id}'),
            onResize: (delta) => _resizeLayer(DesignLayerKind.text, selectedLayer.id, delta.dx, delta.dy, canvasSize),
            child: Container(
              constraints: BoxConstraints(maxWidth: canvasSize.width * 0.82),
              padding: const EdgeInsets.all(5),
              decoration: BoxDecoration(
                border: Border.all(color: _selectedLayerKey == 'text:${selectedLayer.id}' ? _purple : _purple.withValues(alpha: 0.65), width: _selectedLayerKey == 'text:${selectedLayer.id}' ? 2 : 1),
                color: Colors.black.withValues(alpha: 0.12),
              ),
              child: Text(
                selectedLayer.text,
                textDirection: TextDirection.rtl,
                style: TextStyle(
                  color: Color(int.parse(selectedLayer.color.substring(1), radix: 16)),
                  fontSize: selectedLayer.fontSize.clamp(12, 180).toDouble(),
                  fontWeight: selectedLayer.bold ? FontWeight.bold : FontWeight.normal,
                  shadows: const [Shadow(color: Colors.black87, blurRadius: 5)],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }


  Future<void> _clearSelectedImage() async {
    if (_currentImageBytes == null) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('إغلاق الصورة'),
        content: const Text(
          'سيتم إغلاق الصورة من مساحة العمل فقط. لن يتم حذفها من جهازك.',
          textDirection: TextDirection.rtl,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('إغلاق الصورة'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() {
      _currentImageBytes = null;
      _originalImageBytes = null;
      _currentProjectId = null;
      _currentProjectName = 'تصميم جديد';
      _textLayers = <TextDesignLayer>[];
      _imageLayers = <ImageDesignLayer>[];
      _layerOrder = <DesignLayerOrderEntry>[];
      _shapeLayers = <ShapeDesignLayer>[];
      _selectedLayerKey = null;
      _undoStack.clear();
      _redoStack.clear();
      _status = 'تم إغلاق الصورة';
    });
  }

  Widget _buildBottomTools() {
    final tools = <({IconData icon, String label, VoidCallback action})>[
      (icon: Icons.crop_rotate_rounded, label: 'تحرير', action: _openEditor),
      (icon: Icons.auto_awesome_rounded, label: 'تأثيرات', action: _openFilters),
      (icon: Icons.tune_rounded, label: 'ضبط', action: _openAdjustments),
      (icon: Icons.auto_fix_high_rounded, label: 'AI إزالة عنصر', action: _runAiObjectRemoval),
      (icon: Icons.select_all_rounded, label: 'AI تحديد', action: () {
        if (_promptController.text.trim().isEmpty) {
          _message('اكتب وصف التعديل في مربع AI أولًا');
          return;
        }
        _runAiCommand(selectRegion: true);
      }),
      (icon: Icons.text_fields_rounded, label: 'نص', action: _addTextLayer),
      (icon: Icons.add_photo_alternate_outlined, label: 'إضافة صورة', action: _addImageLayer),
      (icon: Icons.category_outlined, label: 'أشكال', action: _addShapeLayer),
      (icon: Icons.layers_rounded, label: 'طبقات', action: _manageLayers),
      (icon: Icons.dashboard_customize_rounded, label: 'قوالب', action: _openTemplates),
    ];
    return Container(
      margin: const EdgeInsets.only(top: 12, bottom: 8),
      padding: const EdgeInsets.symmetric(vertical: 11),
      decoration: BoxDecoration(
        color: _surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white.withValues(alpha: 0.07)),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        reverse: true,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: Row(
          children: tools.map((tool) => Padding(
            padding: const EdgeInsets.symmetric(horizontal: 5),
            child: InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: _busy || _saving || _currentImageBytes == null
                  ? (tool.label == 'قوالب' ? tool.action : null)
                  : tool.action,
              child: SizedBox(
                width: 70,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 43,
                      height: 43,
                      decoration: BoxDecoration(
                        color: _purple.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Icon(tool.icon, color: _purple, size: 22),
                    ),
                    const SizedBox(height: 6),
                    Text(tool.label, textAlign: TextAlign.center,
                      maxLines: 1, overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 10.5,
                        fontWeight: FontWeight.w600)),
                  ],
                ),
              ),
            ),
          )).toList(),
        ),
      ),
    );
  }

  Future<void> _openToolbox() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF1C1926),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (sheetContext) {
        Widget section(String title, List<Widget> children) => Padding(
          padding: const EdgeInsets.only(bottom: 18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 8, 4, 10),
                child: Text(title, textDirection: TextDirection.rtl,
                  style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold,
                    color: Color(0xFFD7C4FF))),
              ),
              ...children,
            ],
          ),
        );
        Widget item(IconData icon, String title, String subtitle,
            Future<void> Function() action) => ListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 8),
          leading: Container(
            width: 42, height: 42,
            decoration: BoxDecoration(
              color: _purple.withValues(alpha: 0.13),
              borderRadius: BorderRadius.circular(13),
            ),
            child: Icon(icon, color: _purple),
          ),
          title: Text(title, textDirection: TextDirection.rtl,
            style: const TextStyle(fontWeight: FontWeight.w600)),
          subtitle: Text(subtitle, textDirection: TextDirection.rtl,
            style: const TextStyle(fontSize: 11, color: Colors.white54)),
          onTap: () {
            Navigator.of(sheetContext).pop();
            action();
          },
        );
        return SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(18, 12, 18, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(child: Container(width: 42, height: 4,
                  decoration: BoxDecoration(color: Colors.white24,
                    borderRadius: BorderRadius.circular(8)))),
                const SizedBox(height: 16),
                Row(
                  children: [
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('كل أدوات التحرير', textDirection: TextDirection.rtl,
                            style: TextStyle(fontSize: 21, fontWeight: FontWeight.bold)),
                          SizedBox(height: 5),
                          Text('كل وظيفة في مكان واحد بدون أدوات مكررة',
                            textDirection: TextDirection.rtl,
                            style: TextStyle(color: Colors.white54, fontSize: 12)),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'إغلاق الأدوات',
                      onPressed: () => Navigator.of(sheetContext).pop(),
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                section('تحرير الصورة', [
                  item(Icons.tune_rounded, 'المحرر اليدوي',
                    'قص وتدوير ورسم ونصوص وملصقات', _openEditor),
                  item(Icons.auto_awesome_mosaic_rounded, 'الفلاتر',
                    'تأثيرات جاهزة ومظهر الصورة', _openFilters),
                  item(Icons.wb_sunny_outlined, 'الإضاءة والألوان',
                    'السطوع والتباين والتشبع', _openAdjustments),
                ]),
                section('التصميم والطبقات', [
                  item(Icons.text_fields_rounded, 'إضافة نص',
                    'كتابة عنوان أو تعليق على الصورة', _addTextLayer),
                  item(Icons.add_photo_alternate_outlined, 'تركيب صورة',
                    'إضافة صورة كطبقة مستقلة', _addImageLayer),
                  item(Icons.category_outlined, 'الأشكال',
                    'إضافة أشكال قابلة للتحرير', _addShapeLayer),
                  item(Icons.layers_rounded, 'إدارة الطبقات',
                    'ترتيب العناصر وتحديدها', _manageLayers),
                  item(Icons.dashboard_customize_rounded, 'قوالب التصميم',
                    'ابدأ من مقاسات وتصميمات جاهزة', _openTemplates),
                ]),
                section('المشاريع والملفات', [
                  item(Icons.save_rounded, 'حفظ المشروع',
                    'احفظ التصميم وتابع العمل لاحقًا', _saveProject),
                  item(Icons.folder_open_rounded, 'مشاريعي',
                    'فتح أو حذف مشروع محفوظ', _openProjectLibrary),
                  item(Icons.download_rounded, 'تصدير الصورة',
                    'حفظ النتيجة في مكتبة الصور', _saveImage),
                  item(Icons.photo_library_outlined, 'فتح صورة',
                    'اختيار صورة من الجهاز', _pickImage),
                  item(Icons.camera_alt_outlined, 'التقاط صورة',
                    'استخدام كاميرا الجهاز',
                    () => _pickImage(source: ImageSource.camera)),
                ]),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _previewActionButton({
    required IconData icon,
    required String tooltip,
    required VoidCallback? onPressed,
  }) => Tooltip(
    message: tooltip,
    child: Material(
      color: Colors.black.withValues(alpha: 0.68),
      shape: const CircleBorder(),
      child: IconButton(
        onPressed: onPressed,
        tooltip: tooltip,
        icon: Icon(icon, color: Colors.white, size: 21),
      ),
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

    final decoded = img.decodeImage(bytes);
    return Container(
      height: MediaQuery.sizeOf(context).height * 0.48,
      width: double.infinity,
      decoration: BoxDecoration(
        color: _surface,
        borderRadius: BorderRadius.circular(24),
      ),
      clipBehavior: Clip.antiAlias,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final availableWidth = constraints.maxWidth;
          final availableHeight = constraints.maxHeight;
          final imageWidth = decoded?.width.toDouble() ?? availableWidth;
          final imageHeight = decoded?.height.toDouble() ?? availableHeight;
          final scale = (availableWidth / imageWidth)
              .clamp(0.0, availableHeight / imageHeight)
              .toDouble();
          final fittedWidth = imageWidth * scale;
          final fittedHeight = imageHeight * scale;
          final canvasSize = Size(fittedWidth, fittedHeight);
          final canvasOrigin = Offset(
            (availableWidth - fittedWidth) / 2,
            (availableHeight - fittedHeight) / 2,
          );

          return Stack(
            fit: StackFit.expand,
            children: [
              Positioned(
                left: canvasOrigin.dx,
                top: canvasOrigin.dy,
                width: canvasSize.width,
                height: canvasSize.height,
                child: Image.memory(bytes, fit: BoxFit.fill,
                  errorBuilder: (_, __, ___) =>
                      const Center(child: Text('تعذر عرض الصورة'))),
              ),
              for (final entry in _effectiveLayerOrder)
                _buildLayerPreview(entry, canvasSize, canvasOrigin),
              Positioned(
                top: 10,
                left: 10,
                child: _previewActionButton(
                  icon: Icons.photo_library_outlined,
                  tooltip: 'فتح صورة أخرى',
                  onPressed: _busy || _saving ? null : _pickImage,
                ),
              ),
              Positioned(
                top: 10,
                right: 10,
                child: _previewActionButton(
                  icon: Icons.close_rounded,
                  tooltip: 'إغلاق الصورة',
                  onPressed: _busy || _saving ? null : _clearSelectedImage,
                ),
              ),
              if (_selectedLayerKey != null) _selectedLayerToolbar(),
            ],
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Row(children: [
        Image.asset('assets/app_icon.png', width: 30, height: 30, fit: BoxFit.contain),
        const SizedBox(width: 9),
        const Text('AI Photo Editor',
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17)),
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
            tooltip: 'حفظ الصورة',
            onPressed: _busy || _saving ? null : _saveImage,
            icon: const Icon(Icons.download_rounded),
          ),
        ],
        IconButton(
          tooltip: 'مشاريعي',
          onPressed: _busy || _saving ? null : _openProjectLibrary,
          icon: const Icon(Icons.folder_open_rounded),
        ),
        PopupMenuButton<String>(
          tooltip: 'الحساب',
          onSelected: (value) {
            if (value == 'auth') {
              _aiSignedIn ? _signOutFromAi() : _signInForAi();
            } else if (value == 'templates') {
              _openTemplates();
            } else if (value == 'project') {
              _saveProject();
            }
          },
          itemBuilder: (context) => [
            PopupMenuItem(
              value: 'auth',
              child: Text(_aiSignedIn ? 'تسجيل الخروج من AI' : 'تسجيل الدخول إلى AI'),
            ),
            const PopupMenuItem(value: 'templates', child: Text('قوالب التصميم')),
            const PopupMenuItem(value: 'project', child: Text('حفظ المشروع')),
          ],
        ),
        const SizedBox(width: 4),
      ],
    ),
    body: SafeArea(
      child: Column(
        children: [
          Expanded(
            child: Stack(
              children: [
                ListView(
            // Build the complete home content so key sections are available
            // to accessibility and widget tests even when below the fold.
            cacheExtent: 2000,
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
            children: [
              if (_currentImageBytes == null) ...[
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      begin: Alignment.topRight,
                      end: Alignment.bottomLeft,
                      colors: [Color(0xFF39265D), Color(0xFF211D32), Color(0xFF17151F)],
                    ),
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(color: _purple.withValues(alpha: 0.28)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('استوديو الصور الذكي',
                        textDirection: TextDirection.rtl,
                        style: TextStyle(fontSize: 23, fontWeight: FontWeight.bold)),
                      const SizedBox(height: 8),
                      Text('افتح صورة وابدأ تحريرها في مساحة عمل واسعة، أو أنشئ تصميمًا من قالب.',
                        textDirection: TextDirection.rtl,
                        style: TextStyle(color: Colors.white.withValues(alpha: 0.7),
                          height: 1.5, fontSize: 13)),
                      const SizedBox(height: 18),
                      Row(children: [
                        Expanded(child: FilledButton.icon(
                          onPressed: _busy || _saving ? null : _pickImage,
                          icon: const Icon(Icons.add_photo_alternate_outlined),
                          label: const Text('فتح صورة'),
                          style: FilledButton.styleFrom(backgroundColor: _purple,
                            padding: const EdgeInsets.symmetric(vertical: 13)),
                        )),
                        const SizedBox(width: 10),
                        Expanded(child: OutlinedButton.icon(
                          onPressed: _busy || _saving ? null : _openTemplates,
                          icon: const Icon(Icons.dashboard_customize_outlined),
                          label: const Text('القوالب'),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: Colors.white,
                            side: BorderSide(color: Colors.white.withValues(alpha: 0.25)),
                            padding: const EdgeInsets.symmetric(vertical: 13)),
                        )),
                      ]),
                    ],
                  ),
                ),
                const SizedBox(height: 18),
                _featureTile(
                  icon: Icons.folder_open_rounded,
                  title: 'مشاريعي المحفوظة',
                  subtitle: 'تابع تصميماتك السابقة',
                  onTap: _openProjectLibrary,
                ),
                const SizedBox(height: 18),
                _buildPreview(),
              ] else ...[
                Row(
                  textDirection: TextDirection.rtl,
                  children: [
                    const Expanded(child: Text('مساحة التحرير',
                      textDirection: TextDirection.rtl,
                      style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold))),
                    Text(_currentProjectName,
                      style: const TextStyle(color: Colors.white54, fontSize: 11),
                      maxLines: 1, overflow: TextOverflow.ellipsis),
                  ],
                ),
                const SizedBox(height: 10),
                _buildPreview(),
                const SizedBox(height: 9),
                _buildBottomTools(),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    TextButton.icon(
                      onPressed: _busy || _saving ? null : _saveProject,
                      icon: const Icon(Icons.save_outlined, size: 18),
                      label: const Text('حفظ المشروع'),
                    ),
                    TextButton.icon(
                      onPressed: _busy || _saving ? null : _saveImage,
                      icon: const Icon(Icons.download_rounded, size: 18),
                      label: const Text('تصدير الصورة'),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                _buildPromptBox(),
                const SizedBox(height: 10),
                Text(_status, textDirection: TextDirection.rtl,
                  style: TextStyle(color: Colors.white.withValues(alpha: 0.48),
                    fontSize: 11)),
              ],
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
              ],
            ),
          ),
          const Padding(
            padding: EdgeInsets.fromLTRB(12, 8, 12, 12),
            child: Text(
              'تصميم التطبيق بواسطة Mostafa Mohamed',
              textDirection: TextDirection.rtl,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Colors.white38,
                fontSize: 11,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    ),
  );

}


class _ShapeLayerPreviewPainter extends CustomPainter {
  const _ShapeLayerPreviewPainter({required this.shape, required this.fill, required this.stroke, required this.strokeWidth});
  final String shape;
  final Color fill;
  final Color stroke;
  final double strokeWidth;
  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final fillPaint = Paint()..color = fill;
    final strokePaint = Paint()..color = stroke..style = PaintingStyle.stroke..strokeWidth = strokeWidth;
    if (shape == 'circle') {
      canvas.drawOval(rect, fillPaint);
      if (strokeWidth > 0) canvas.drawOval(rect, strokePaint);
    } else if (shape == 'line') {
      canvas.drawLine(Offset(0, size.height / 2), Offset(size.width, size.height / 2), strokePaint..strokeWidth = strokeWidth.clamp(1.0, 80.0));
    } else if (shape == 'rounded') {
      final r = RRect.fromRectAndRadius(rect, Radius.circular(size.shortestSide * 0.12));
      canvas.drawRRect(r, fillPaint);
      if (strokeWidth > 0) canvas.drawRRect(r, strokePaint);
    } else {
      canvas.drawRect(rect, fillPaint);
      if (strokeWidth > 0) canvas.drawRect(rect, strokePaint);
    }
  }
  @override
  bool shouldRepaint(covariant _ShapeLayerPreviewPainter old) => shape != old.shape || fill != old.fill || stroke != old.stroke || strokeWidth != old.strokeWidth;
}

class ProjectLibraryScreen extends StatefulWidget {
  const ProjectLibraryScreen({super.key});

  @override
  State<ProjectLibraryScreen> createState() => _ProjectLibraryScreenState();
}

class _ProjectLibraryScreenState extends State<ProjectLibraryScreen> {
  late Future<List<SavedDesignProject>> _projects;

  @override
  void initState() {
    super.initState();
    _projects = ProjectStorage.list();
  }

  void _refresh() => setState(() => _projects = ProjectStorage.list());

  Future<void> _delete(SavedDesignProject project) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('حذف المشروع؟'),
        content: Text('سيتم حذف «${project.name}» من مشاريعي على هذا الجهاز.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false),
              child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(context, true),
              child: const Text('حذف')),
        ],
      ),
    );
    if (confirmed != true) return;
    await ProjectStorage.delete(project);
    if (mounted) _refresh();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('مشاريعي')),
    body: FutureBuilder<List<SavedDesignProject>>(
      future: _projects,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return const Center(child: Text('تعذر قراءة المشاريع المحفوظة'));
        }
        final projects = snapshot.data ?? const <SavedDesignProject>[];
        if (projects.isEmpty) {
          return const Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.folder_open_outlined, size: 54, color: Colors.white54),
                SizedBox(height: 12),
                Text('لا توجد مشاريع محفوظة بعد'),
                SizedBox(height: 6),
                Text('احفظ تصميمك ليظهر هنا',
                    style: TextStyle(color: Colors.white54)),
              ],
            ),
          );
        }
        return ListView.separated(
          padding: const EdgeInsets.all(16),
          itemCount: projects.length,
          separatorBuilder: (_, __) => const SizedBox(height: 10),
          itemBuilder: (context, index) {
            final project = projects[index];
            return FutureBuilder<Uint8List>(
              future: ProjectStorage.readImage(project),
              builder: (context, imageSnapshot) => ListTile(
                tileColor: const Color(0xFF201D2B),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16)),
                leading: ClipRRect(
                  borderRadius: BorderRadius.circular(9),
                  child: SizedBox(
                    width: 54,
                    height: 54,
                    child: imageSnapshot.hasData
                        ? Image.memory(imageSnapshot.data!, fit: BoxFit.cover)
                        : const ColoredBox(
                            color: Color(0xFF302B40),
                            child: Icon(Icons.image_outlined),
                          ),
                  ),
                ),
                title: Text(project.name, maxLines: 1,
                    overflow: TextOverflow.ellipsis),
                subtitle: Text(
                  '${project.updatedAt.toLocal().toString().substring(0, 16)}',
                  style: const TextStyle(color: Colors.white54, fontSize: 11),
                ),
                onTap: () => Navigator.pop(context, project),
                trailing: IconButton(
                  tooltip: 'حذف',
                  icon: const Icon(Icons.delete_outline, color: Colors.redAccent),
                  onPressed: () => _delete(project),
                ),
              ),
            );
          },
        );
      },
    ),
  );
}

class _TemplateSize {
  const _TemplateSize(this.label, this.width, this.height);
  final String label;
  final int width;
  final int height;
}

class TemplateGalleryScreen extends StatefulWidget {
  const TemplateGalleryScreen({super.key, required this.onSelect});
  final ValueChanged<DesignPreset> onSelect;

  @override
  State<TemplateGalleryScreen> createState() => _TemplateGalleryScreenState();
}

class _TemplateGalleryScreenState extends State<TemplateGalleryScreen> {
  static const _categories = <String>['بوست', 'كارد', 'ستوري', 'غلاف', 'طباعة'];
  static const Map<String, List<_TemplateSize>> _sizeOptions = {
    'بوست': [
      _TemplateSize('مربع — 1080 × 1080 px', 1080, 1080),
      _TemplateSize('رأسي — 1080 × 1350 px', 1080, 1350),
      _TemplateSize('أفقي — 1080 × 566 px', 1080, 566),
    ],
    'كارد': [
      _TemplateSize('مربع — 1080 × 1080 px', 1080, 1080),
      _TemplateSize('كارد أفقي — 1200 × 628 px', 1200, 628),
      _TemplateSize('كارد رأسي — 1080 × 1350 px', 1080, 1350),
    ],
    'ستوري': [
      _TemplateSize('ستوري — 1080 × 1920 px', 1080, 1920),
    ],
    'غلاف': [
      _TemplateSize('Full HD — 1920 × 1080 px', 1920, 1080),
      _TemplateSize('HD — 1280 × 720 px', 1280, 720),
      _TemplateSize('مربع — 1080 × 1080 px', 1080, 1080),
    ],
    'طباعة': [
      _TemplateSize('A4 — 2480 × 3508 px (300 DPI)', 2480, 3508),
      _TemplateSize('A5 — 1748 × 2480 px (300 DPI)', 1748, 2480),
    ],
  };

  String _selectedCategory = 'بوست';
  String _selectedSizeLabel = 'رأسي — 1080 × 1350 px';

  List<_TemplateSize> get _availableSizes => _sizeOptions[_selectedCategory]!;
  _TemplateSize get _selectedSize => _availableSizes.firstWhere(
        (size) => size.label == _selectedSizeLabel,
        orElse: () => _availableSizes.first,
      );

  @override
  Widget build(BuildContext context) {
    final presets = _presets
        .where((preset) => preset.category == _selectedCategory)
        .toList(growable: false);
    final size = _selectedSize;

    return Scaffold(
      appBar: AppBar(title: const Text('قوالب التصميم')),
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: Text(
                'اختر نوع التصميم أولًا، ثم حدد المقاس الدقيق قبل فتح القالب.',
                textDirection: TextDirection.rtl,
                style: TextStyle(color: Colors.white70, height: 1.4),
              ),
            ),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              reverse: true,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              child: Row(
                children: _categories.map((category) => Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: ChoiceChip(
                    label: Text(category),
                    selected: _selectedCategory == category,
                    onSelected: (_) => setState(() {
                      _selectedCategory = category;
                      _selectedSizeLabel = _sizeOptions[category]!.first.label;
                    }),
                  ),
                )).toList(),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
              child: DropdownButtonFormField<String>(
                value: _selectedSizeLabel,
                isExpanded: true,
                decoration: InputDecoration(
                  labelText: 'مقاس التصميم',
                  filled: true,
                  fillColor: const Color(0xFF201D2B),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide.none,
                  ),
                ),
                items: _availableSizes.map((option) => DropdownMenuItem<String>(
                  value: option.label,
                  child: Text(option.label, textDirection: TextDirection.rtl),
                )).toList(),
                onChanged: (value) {
                  if (value != null) setState(() => _selectedSizeLabel = value);
                },
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Text(
                'المقاس المختار: ${size.width} × ${size.height} بكسل',
                textDirection: TextDirection.rtl,
                style: const TextStyle(color: Colors.white54, fontSize: 12),
              ),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: ListView.separated(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
                itemCount: presets.length,
                separatorBuilder: (_, __) => const SizedBox(height: 12),
                itemBuilder: (context, index) {
                  final preset = presets[index];
                  return InkWell(
                    onTap: () => widget.onSelect(DesignPreset(
                      title: preset.title,
                      subtitle: '${size.width} × ${size.height} px',
                      icon: preset.icon,
                      start: preset.start,
                      end: preset.end,
                      heading: preset.heading,
                      caption: preset.caption,
                      category: preset.category,
                      width: size.width,
                      height: size.height,
                    )),
                    borderRadius: BorderRadius.circular(20),
                    child: Container(
                      height: 156,
                      padding: const EdgeInsets.all(18),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [preset.start, preset.end],
                        ),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 76,
                            height: 108,
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.18),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: Colors.white24),
                            ),
                            child: Icon(preset.icon, color: Colors.white, size: 30),
                          ),
                          const SizedBox(width: 16),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Text(preset.title,
                                  textDirection: TextDirection.rtl,
                                  style: const TextStyle(
                                    color: Colors.white, fontSize: 18,
                                    fontWeight: FontWeight.bold,
                                  )),
                                const SizedBox(height: 7),
                                Text(preset.heading,
                                  textDirection: TextDirection.rtl,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(color: Colors.white70)),
                                const SizedBox(height: 7),
                                Text('${size.width} × ${size.height} px',
                                  textDirection: TextDirection.ltr,
                                  style: const TextStyle(color: Colors.white70, fontSize: 11)),
                              ],
                            ),
                          ),
                          const Icon(Icons.arrow_forward_rounded, color: Colors.white),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class ImageAdjustmentSettings {
  const ImageAdjustmentSettings({
    required this.brightness,
    required this.contrast,
    required this.saturation,
    required this.exposure,
    required this.hue,
  });

  final double brightness;
  final double contrast;
  final double saturation;
  final double exposure;
  final double hue;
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
  double _exposure = 0;
  double _hue = 0;

  void _reset() {
    setState(() {
      _brightness = 1;
      _contrast = 1;
      _saturation = 1;
      _exposure = 0;
      _hue = 0;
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
    final effectiveBrightness =
        (_brightness * math.pow(2, _exposure)).toDouble();
    final offset = (128 * (1 - c) + (effectiveBrightness - 1) * 255)
        .toDouble();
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

  List<double> _huePreviewMatrix() {
    final radians = _hue * math.pi / 180;
    final cosA = math.cos(radians);
    final sinA = math.sin(radians);
    return <double>[
      0.213 + cosA * 0.787 - sinA * 0.213,
      0.715 - cosA * 0.715 - sinA * 0.715,
      0.072 - cosA * 0.072 + sinA * 0.928,
      0, 0,
      0.213 - cosA * 0.213 + sinA * 0.143,
      0.715 + cosA * 0.285 + sinA * 0.140,
      0.072 - cosA * 0.072 - sinA * 0.283,
      0, 0,
      0.213 - cosA * 0.213 - sinA * 0.787,
      0.715 - cosA * 0.715 + sinA * 0.715,
      0.072 + cosA * 0.928 + sinA * 0.072,
      0, 0,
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
                      colorFilter: ColorFilter.matrix(_huePreviewMatrix()),
                      child: ColorFiltered(
                        colorFilter: ColorFilter.matrix(_previewColorMatrix()),
                        child: Image.memory(widget.imageBytes, fit: BoxFit.contain),
                      ),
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
                  _adjustmentSlider(
                    title: 'التعريض',
                    value: _exposure,
                    min: -1,
                    max: 1,
                    onChanged: (v) => setState(() => _exposure = v),
                  ),
                  _adjustmentSlider(
                    title: 'درجة اللون (Hue)',
                    value: _hue,
                    min: -90,
                    max: 90,
                    onChanged: (v) => setState(() => _hue = v),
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
                          exposure: _exposure,
                          hue: _hue,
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
