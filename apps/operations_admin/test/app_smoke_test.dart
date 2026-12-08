import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moonride_core/moonride_core.dart';

void main() {
  test('Operations Admin uses the shared Classic Blue light theme', () {
    expect(moonrideTheme.brightness, Brightness.light);
    expect(moonrideTheme.scaffoldBackgroundColor, const Color(0xFFF4F6F3));
    expect(MoonrideColors.blue, const Color(0xFF176B45));
  });
}
