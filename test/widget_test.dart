import 'package:flutter_test/flutter_test.dart';
import 'package:ai_photo_editor/main.dart';

void main() {
  testWidgets('AI Photo Editor home screen renders the redesigned entry point',
      (tester) async {
    await tester.pumpWidget(const AIPhotoEditorApp());

    expect(find.text('AI Photo Editor'), findsOneWidget);
    expect(find.text('استوديو الصور الذكي'), findsOneWidget);
    expect(find.text('فتح صورة'), findsOneWidget);
    expect(find.text('القوالب'), findsOneWidget);
    expect(find.text('مشاريعي المحفوظة'), findsOneWidget);
  });
}
