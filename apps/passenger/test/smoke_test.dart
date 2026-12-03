import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:moonride_passenger/main.dart';

void main() {
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await Supabase.initialize(
      url: 'https://moonride-test.supabase.co',
      anonKey: 'test-anon-key-for-widget-tests',
    );
  });

  testWidgets('Passenger app uses the dark Classic Blue color scheme', (tester) async {
    await tester.pumpWidget(const MoonridePassengerApp());
    final app = tester.widget<MaterialApp>(find.byType(MaterialApp).first);
    expect(app.theme?.brightness, Brightness.dark);
    expect(app.theme?.scaffoldBackgroundColor, const Color(0xFF071B34));
  });

  testWidgets('MoonrideGo displays the approved logo', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: BrandMark()));
    expect(find.byType(MoonrideBrandMark), findsOneWidget);
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('MOONRIDE logo'), findsOneWidget);
  });

  testWidgets('launch gate keeps the branded splash during its first seconds',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: LaunchGate(
          authBuilder: (_) => const SizedBox(key: Key('auth-ready')),
        ),
      ),
    );
    expect(find.byType(BrandMark), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 1600));
    expect(find.byType(BrandMark), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.byKey(const Key('auth-ready')), findsOneWidget);
  });

  testWidgets('sign-in screen exposes phone OTP mode', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: AuthScreen()));
    final phoneToggle = find.text('ტელეფონის ნომრით შესვლა');
    await tester.ensureVisible(phoneToggle);
    await tester.tap(phoneToggle);
    await tester.pumpAndSettle();
    expect(find.text('ტელეფონის ნომერი (+995...)'), findsOneWidget);
    expect(find.text('SMS კოდის გაგზავნა'), findsOneWidget);
  });

  testWidgets('sign-in screen exposes password recovery', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: AuthScreen()));
    expect(find.text('პაროლის აღდგენა'), findsOneWidget);
  });

  testWidgets('password recovery screen asks for a new password',
      (tester) async {
    await tester.pumpWidget(const MaterialApp(home: PasswordUpdateScreen()));
    expect(find.text('ახალი პაროლი'), findsNWidgets(2));
    expect(find.text('გაიმეორე ახალი პაროლი'), findsOneWidget);
  });


  test('password recovery stays active through user updates until sign-out', () {
    final recovery = PasswordRecoveryLatch();

    recovery.handle(AuthChangeEvent.passwordRecovery);
    expect(recovery.value, isTrue);

    recovery.handle(AuthChangeEvent.userUpdated);
    expect(recovery.value, isTrue);

    recovery.handle(AuthChangeEvent.signedOut);
    expect(recovery.value, isFalse);
    recovery.dispose();
  });
}
