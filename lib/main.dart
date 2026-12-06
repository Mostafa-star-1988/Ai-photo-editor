
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:pro_image_editor/pro_image_editor.dart';
import 'package:http/http.dart' as http;
import 'package:gal/gal.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const AIPhotoEditorApp());
}

class AIPhotoEditorApp extends StatelessWidget {
  const AIPhotoEditorApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'AI Photo Editor',
      theme: ThemeData(
        brightness: Brightness.dark,
        scaffoldBackgroundColor: const Color(0xFF101014),
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF9B5CFF),
          brightness: Brightness.dark,
        ),
        useMaterial3: true,
      ),
      home: const HomeEditorScreen(),
    );
  }
}

class HomeEditorScreen extends StatefulWidget {
  const HomeEditorScreen({super.key});

  @override
  State<HomeEditorScreen> createState() => _HomeEditorScreenState();
}

class _HomeEditorScreenState extends State<HomeEditorScreen> {
  Uint8List? _currentImageBytes;

  bool _isProcessingAI = false;
  bool _isSaving = false;

  final ImagePicker _picker = ImagePicker();

  // للاختبار فقط.
  // لا تضع مفتاح API حقيقيًا داخل تطبيق الإنتاج.
  static const String _aiApiKey =
      String.fromEnvironment('AI_API_KEY');

  static const Color _purple = Color(0xFF9B5CFF);
  static const Color _background = Color(0xFF101014);
  static const Color _surface = Color(0xFF1D1B25);

  // اختيار صورة
  Future<void> _pickImage() async {
    try {
      final XFile? image = await _picker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 100,
      );

      if (image == null || !mounted) return;

      final bytes = await image.readAsBytes();

      if (!mounted) return;

      setState(() {
        _currentImageBytes = bytes;
      });

      _showMessage('تم تحميل الصورة بنجاح');
    } catch (e) {
      _showMessage('تعذر تحميل الصورة');
    }
  }

  // فتح محرر الصور
  Future<void> _openProEditor() async {
    final imageBytes = _currentImageBytes;

    if (imageBytes == null || !mounted) return;

    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (editorContext) {
          return ProImageEditor.memory(
            imageBytes,
            callbacks: ProImageEditorCallbacks(
              onImageEditingComplete: (Uint8List editedBytes) async {
                if (!mounted) return;

                setState(() {
                  _currentImageBytes = editedBytes;
                });

                Navigator.of(editorContext).pop();
              },
            ),
          );
        },
      ),
    );
  }

  // إزالة الخلفية بالذكاء الاصطناعي
  Future<void> _removeBackgroundAI() async {
    if (_currentImageBytes == null || _isProcessingAI) return;

    if (_aiApiKey.isEmpty || _aiApiKey == 'YOUR_API_KEY') {
      _showMessage(
        'خدمة إزالة الخلفية تحتاج إلى إعداد مفتاح API على خادم آمن',
      );
      return;
    }

    setState(() {
      _isProcessingAI = true;
    });

    try {
      final request = http.MultipartRequest(
        'POST',
        Uri.parse('https://api.remove.bg/v1.0/removebg'),
      );

      request.headers['X-Api-Key'] = _aiApiKey;

      request.fields['size'] = 'auto';

      request.files.add(
        http.MultipartFile.fromBytes(
          'image_file',
          _currentImageBytes!,
          filename: 'photo.png',
        ),
      );

      final response = await request.send().timeout(
        const Duration(seconds: 90),
      );

      if (!mounted) return;

      if (response.statusCode == 200) {
        final resultBytes = await response.stream.toBytes();

        if (resultBytes.isEmpty) {
          throw Exception('Empty image response');
        }

        setState(() {
          _currentImageBytes = resultBytes;
        });

        _showMessage('تمت إزالة الخلفية بنجاح');
      } else {
        final error = await response.stream.bytesToString();

        _showMessage(
          'فشلت المعالجة (${response.statusCode}): '
          '${error.length > 150 ? error.substring(0, 150) : error}',
        );
      }
    } catch (e) {
      _showMessage('حدث خطأ أثناء معالجة الصورة');
    } finally {
      if (mounted) {
        setState(() {
          _isProcessingAI = false;
        });
      }
    }
  }

  // حفظ الصورة في مكتبة الصور
  Future<void> _saveImage() async {
    if (_currentImageBytes == null || _isSaving) return;

    setState(() {
      _isSaving = true;
    });

    try {
      await Gal.putImageBytes(
        _currentImageBytes!,
        name: 'AI_Photo_Editor_${DateTime.now().millisecondsSinceEpoch}',
      );

      if (!mounted) return;

      _showMessage('تم حفظ الصورة في مكتبة الصور بنجاح');
    } catch (e) {
      _showMessage('تعذر حفظ الصورة. تحقق من صلاحية الوصول للصور.');
    } finally {
      if (mounted) {
        setState(() {
          _isSaving = false;
        });
      }
    }
  }

  void _showMessage(String message) {
    if (!mounted) return;

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            message,
            textAlign: TextAlign.center,
          ),
          backgroundColor: _surface,
          behavior: SnackBarBehavior.floating,
        ),
      );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 125,
              height: 125,
              decoration: BoxDecoration(
                color: _purple.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(35),
                border: Border.all(
                  color: _purple.withValues(alpha: 0.35),
                ),
              ),
              child: const Icon(
                Icons.auto_awesome,
                size: 65,
                color: _purple,
              ),
            ),
            const SizedBox(height: 28),
            const Text(
              'Create Something Amazing',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 25,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              'اختر صورة وابدأ الإبداع باستخدام أدوات تعديل الصور والذكاء الاصطناعي',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 15,
                height: 1.8,
                color: Colors.white.withValues(alpha: 0.6),
              ),
            ),
            const SizedBox(height: 32),
            SizedBox(
              width: double.infinity,
              height: 55,
              child: ElevatedButton.icon(
                onPressed: _pickImage,
                icon: const Icon(Icons.add_photo_alternate),
                label: const Text(
                  'اختر صورة للبدء',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: _purple,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildImagePreview() {
    return Container(
      margin: const EdgeInsets.all(16),
      width: double.infinity,
      decoration: BoxDecoration(
        color: _surface,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.08),
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Image.memory(
        _currentImageBytes!,
        fit: BoxFit.contain,
        errorBuilder: (context, error, stackTrace) {
          return const Center(
            child: Text('تعذر عرض الصورة'),
          );
        },
      ),
    );
  }

  Widget _toolButton({
    required IconData icon,
    required String title,
    required VoidCallback onTap,
    Color color = _purple,
  }) {
    return Expanded(
      child: InkWell(
        onTap: _isProcessingAI || _isSaving ? null : onTap,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            vertical: 12,
            horizontal: 3,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                color: color,
                size: 27,
              ),
              const SizedBox(height: 8),
              Text(
                title,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTools() {
    return Container(
      padding: const EdgeInsets.fromLTRB(8, 12, 8, 18),
      decoration: const BoxDecoration(
        color: _surface,
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(24),
        ),
      ),
      child: SafeArea(
        top: false,
        child: Row(
          children: [
            _toolButton(
              icon: Icons.tune,
              title: 'تعديل',
              onTap: _openProEditor,
            ),
            _toolButton(
              icon: Icons.auto_fix_high,
              title: 'إزالة الخلفية',
              onTap: _removeBackgroundAI,
            ),
            _toolButton(
              icon: Icons.save_alt,
              title: 'حفظ',
              onTap: _saveImage,
            ),
            _toolButton(
              icon: Icons.photo_library_outlined,
              title: 'صورة جديدة',
              onTap: _pickImage,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLoading() {
    return Container(
      color: Colors.black.withValues(alpha: 0.85),
      child: const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircularProgressIndicator(
              color: _purple,
            ),
            SizedBox(height: 20),
            Text(
              'جاري معالجة الصورة...',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
              ),
            ),
            SizedBox(height: 8),
            Text(
              'يرجى الانتظار',
              style: TextStyle(color: Colors.white60),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _background,
      appBar: AppBar(
        backgroundColor: _background,
        elevation: 0,
        title: const Row(
          children: [
            Icon(
              Icons.auto_awesome,
              color: _purple,
            ),
            SizedBox(width: 10),
            Text(
              'AI Studio',
              style: TextStyle(
                fontWeight: FontWeight.bold,
                letterSpacing: 0.5,
              ),
            ),
          ],
        ),
        actions: [
          if (_currentImageBytes != null)
            IconButton(
              onPressed: _isProcessingAI ? null : _saveImage,
              icon: const Icon(Icons.download_rounded),
              tooltip: 'حفظ الصورة',
            ),
          const SizedBox(width: 8),
        ],
      ),
      body: Stack(
        children: [
          Column(
            children: [
              Expanded(
                child: _currentImageBytes == null
                    ? _buildEmptyState()
                    : _buildImagePreview(),
              ),
              if (_currentImageBytes != null) _buildTools(),
            ],
          ),
          if (_isProcessingAI) _buildLoading(),
          if (_isSaving)
            _buildLoading(),
        ],
      ),
    );
  }
}
