import 'package:flutter_test/flutter_test.dart';
import 'package:ai_photo_editor/main.dart';

void main() {
  testWidgets('AI Studio home screen renders its primary tools', (tester) async {
    await tester.pumpWidget(const AIPhotoEditorApp());

    expect(find.text('AI Studio'), findsOneWidget);
    expect(find.text('مساعد الذكاء الاصطناعي'), findsOneWidget);
    expect(find.text('محرر الصور'), findsOneWidget);
    expect(find.text('قوالب التصميم'), findsOneWidget);
  });
}
