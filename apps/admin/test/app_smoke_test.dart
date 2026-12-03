import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moonride_core/moonride_core.dart';

void main() {
  testWidgets('MOONRIDE shared logo renders', (tester) async {
    await tester.pumpWidget(MaterialApp(
      theme: moonrideTheme,
      home: const Scaffold(body: Center(child: MoonrideBrandMark())),
    ));
    expect(find.byType(MoonrideBrandMark), findsOneWidget);
    expect(find.byType(SvgPicture), findsOneWidget);
    expect(moonrideTheme.brightness, Brightness.dark);
    expect(moonrideTheme.scaffoldBackgroundColor, MoonrideColors.navyDeep);
    expect(MoonrideColors.blue, const Color(0xFF1769D2));
  });
}
