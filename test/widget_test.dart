import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ai_photo_editor/main.dart';

void main() {
  testWidgets('AI Studio home screen renders its primary tools', (tester) async {
    await tester.pumpWidget(const AIPhotoEditorApp());

    expect(find.text('AI Studio'), findsOneWidget);
    expect(find.text('مساعد الذكاء الاصطناعي'), findsOneWidget);

    // The primary tool tiles are below the editor preview in a scrollable list.
    // Scroll them into the widget tree before asserting their labels.
    await tester.scrollUntilVisible(
      find.text('محرر الصور'),
      400,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();

    expect(find.text('محرر الصور'), findsOneWidget);
    expect(find.text('قوالب التصميم'), findsOneWidget);
  });
}