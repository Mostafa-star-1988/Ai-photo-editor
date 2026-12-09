import 'package:flutter/material.dart';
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

  testWidgets('About dialog displays the confirmed developer attribution',
      (tester) async {
    await tester.pumpWidget(const AIPhotoEditorApp());

    await tester.tap(find.byType(PopupMenuButton<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('حول التطبيق والمطوّر'));
    await tester.pumpAndSettle();

    expect(find.text('Mostafa Mohamed'), findsOneWidget);
    expect(find.textContaining('© 2026 Mostafa Mohamed'), findsOneWidget);
  });
}
