import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:pro_image_editor/pro_image_editor.dart';
import 'package:http/http.dart' as http;

void main() {
  runApp(const MaterialApp(
    debugShowCheckedModeBanner: false,
    home: HomeEditorScreen(),
  ));
}

class HomeEditorScreen extends StatefulWidget {
  const HomeEditorScreen({super.key});

  @override
  State<HomeEditorScreen> createState() => _HomeEditorScreenState();
}

class _HomeEditorScreenState extends State<HomeEditorScreen> {
  Uint8List? _currentImageBytes;
  bool _isProcessingAI = false;

  // ضع مفتاح Remove.bg أو أي API ذكاء اصطناعي هنا أو مرره عبر Codemagic
  final String _aiApiKey = const String.fromEnvironment('AI_API_KEY', defaultValue: 'YOUR_API_KEY');

  Future<void> _pickImage() async {
    final picker = ImagePicker();
    final XFile? image = await picker.pickImage(source: ImageSource.gallery);
    if (image != null) {
      final bytes = await image.readAsBytes();
      setState(() {
        _currentImageBytes = bytes;
      });
      _openProEditor(bytes);
    }
  }

  // فتح محرر الصور المتكامل (فلاتر، قص، رسم، نصوص، ملصقات)
  void _openProEditor(Uint8List imageBytes) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => ProImageEditor.memory(
          imageBytes,
          callbacks: ProImageEditorCallbacks(
            onImageEditingComplete: (Uint8List editedBytes) async {
              setState(() {
                _currentImageBytes = editedBytes;
              });
              Navigator.pop(context);
            },
          ),
        ),
      ),
    );
  }

  // ميزة الذكاء الاصطناعي: إزالة الخلفية
  Future<void> _removeBackgroundAI() async {
    if (_currentImageBytes == null) return;
    setState(() => _isProcessingAI = true);

    try {
      var request = http.MultipartRequest(
        'POST',
        Uri.parse('https://api.remove.bg/v1.0/removebg'),
      );
      request.headers['X-Api-Key'] = _aiApiKey;
      request.files.add(
        http.MultipartFile.fromBytes(
          'image_file',
          _currentImageBytes!,
          filename: 'upload.png',
        ),
      );
      request.fields['size'] = 'auto';

      var response = await request.send();
      if (response.statusCode == 200) {
        final resultBytes = await response.stream.toBytes();
        setState(() {
          _currentImageBytes = resultBytes;
        });
      } else {
        _showMessage('خطأ من السيرفر: تأكد من مفتاح الـ API');
      }
    } catch (e) {
      _showMessage('حدث خطأ أثناء الاتصال بالذكاء الاصطناعي: $e');
    } finally {
      setState(() => _isProcessingAI = false);
    }
  }

  void _showMessage(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF121212),
      appBar: AppBar(
        title: const Text('AI Studio Editor', style: TextStyle(color: Colors.white)),
        backgroundColor: const Color(0xFF1E1E1E),
      ),
      body: Center(
        child: _isProcessingAI
            ? const Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  CircularProgressIndicator(color: Colors.purpleAccent),
                  SizedBox(height: 16),
                  Text('جاري المعالجة بالذكاء الاصطناعي...', style: TextStyle(color: Colors.white)),
                ],
              )
            : _currentImageBytes == null
                ? ElevatedButton.icon(
                    onPressed: _pickImage,
                    icon: const Icon(Icons.add_photo_alternate),
                    label: const Text('اختر صورة للبدء'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.purpleAccent,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
                    ),
                  )
                : Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.all(16.0),
                          child: Image.memory(_currentImageBytes!),
                        ),
                      ),
                      // شريط أدوات سريع أسفل الصورة
                      Container(
                        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
                        color: const Color(0xFF1E1E1E),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                          children: [
                            _toolButton(Icons.tune, 'تعديل وفلاتر', () => _openProEditor(_currentImageBytes!)),
                            _toolButton(Icons.auto_fix_high, 'إزالة الخلفية AI', _removeBackgroundAI),
                            _toolButton(Icons.photo_library, 'صورة جديدة', _pickImage),
                          ],
                        ),
                      ),
                    ],
                  ),
      ),
    );
  }

  Widget _toolButton(IconData icon, String label, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: Colors.purpleAccent, size: 28),
          const SizedBox(height: 4),
          Text(label, style: const TextStyle(color: Colors.white, fontSize: 12)),
        ],
      ),
    );
  }
}
