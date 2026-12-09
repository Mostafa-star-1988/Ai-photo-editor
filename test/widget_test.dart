import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ai_photo_editor/main.dart';

void main() {
  testWidgets('AI Photo Editor home screen shows the designer credit at the bottom',
      (tester) async {
    await tester.pumpWidget(const AIPhotoEditorApp());

    expect(find.text('AI Photo Editor'), findsOneWidget);
    expect(find.text('استوديو الصور الذكي'), findsOneWidget);
    expect(find.text('فتح صورة'), findsOneWidget);
    expect(find.text('القوالب'), findsOneWidget);
    expect(find.text('مشاريعي المحفوظة'), findsOneWidget);
    expect(find.text('تصميم التطبيق بواسطة Mostafa Mohamed'), findsOneWidget);
  });

  testWidgets('designer credit stays on the home screen, not in the account menu',
      (tester) async {
    await tester.pumpWidget(const AIPhotoEditorApp());

    await tester.tap(find.byType(PopupMenuButton<String>));
    await tester.pumpAndSettle();

    expect(find.text('حول التطبيق والمطوّر'), findsNothing);
    expect(find.text('تصميم التطبيق بواسطة Mostafa Mohamed'), findsOneWidget);
  });
}
