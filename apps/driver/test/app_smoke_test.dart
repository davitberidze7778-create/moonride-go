import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moonride_core/moonride_core.dart';

void main() {
  testWidgets('MOONRIDE Driver shared logo renders', (tester) async {
    await tester.pumpWidget(MaterialApp(
      theme: moonrideTheme,
      home: const Scaffold(body: Center(child: MoonrideBrandMark())),
    ));
    expect(find.byType(MoonrideBrandMark), findsOneWidget);
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('MOONRIDE logo'), findsOneWidget);
    expect(moonrideTheme.brightness, Brightness.light);
    expect(moonrideTheme.scaffoldBackgroundColor, const Color(0xFFF4F6F3));
    expect(MoonrideColors.blue, const Color(0xFF176B45));
  });
}
