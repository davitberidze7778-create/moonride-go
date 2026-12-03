import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moonride_passenger/main.dart';

void main() {
  test('Supabase API key validation binds legacy anon JWTs to this project and expiry', () {
    expect(isSupportedSupabaseApiKey('sb_publishable_example'), isTrue);
    expect(isSupportedSupabaseApiKey('sb_publishable_'), isFalse);

    String encodeJson(Map<String, Object> value) =>
        base64Url.encode(utf8.encode(jsonEncode(value))).replaceAll('=', '');

    const now = 2000000000;
    const projectRef = 'ewdkhekztkzugrmsknay';
    final header = encodeJson({'alg': 'HS256', 'typ': 'JWT'});
    final validClaims = encodeJson({
      'iss': 'supabase',
      'role': 'anon',
      'ref': projectRef,
      'iat': now - 60,
      'exp': now + 3600,
    });
    final signature = base64Url.encode(List<int>.filled(32, 7)).replaceAll('=', '');
    final validJwt = '$header.$validClaims.$signature';
    expect(
      isSupportedSupabaseApiKey(
        validJwt,
        expectedProjectRef: projectRef,
        nowEpochSeconds: now,
      ),
      isTrue,
    );
    expect(
      isSupportedSupabaseApiKey(validJwt, expectedProjectRef: 'another-project', nowEpochSeconds: now),
      isFalse,
    );
    expect(
      isSupportedSupabaseApiKey(validJwt, nowEpochSeconds: now),
      isFalse,
    );

    final expiredClaims = encodeJson({
      'iss': 'supabase',
      'role': 'anon',
      'ref': projectRef,
      'iat': now - 7200,
      'exp': now - 3600,
    });
    expect(
      isSupportedSupabaseApiKey(
        '$header.$expiredClaims.signature',
        expectedProjectRef: projectRef,
        nowEpochSeconds: now,
      ),
      isFalse,
    );

    final authenticatedClaims = encodeJson({
      'iss': 'supabase',
      'role': 'authenticated',
      'ref': projectRef,
      'exp': now + 3600,
    });
    expect(
      isSupportedSupabaseApiKey(
        '$header.$authenticatedClaims.signature',
        expectedProjectRef: projectRef,
        nowEpochSeconds: now,
      ),
      isFalse,
    );
    expect(isSupportedSupabaseApiKey('eyJ-not-a-valid-jwt'), isFalse);
    expect(
      isSupportedSupabaseApiKey('$header.$validClaims.c2hvcnQ', expectedProjectRef: projectRef, nowEpochSeconds: now),
      isFalse,
    );
    expect(
      isSupportedSupabaseApiKey('$header.$validClaims.***', expectedProjectRef: projectRef, nowEpochSeconds: now),
      isFalse,
    );
    expect(
      isSupportedSupabaseApiKey('$header..$signature', expectedProjectRef: projectRef, nowEpochSeconds: now),
      isFalse,
    );
  });

  test('passenger account access allows active status only', () {
    expect(isPassengerAccountActive('active'), isTrue);
    expect(isPassengerAccountActive(' ACTIVE '), isTrue);
    expect(isPassengerAccountActive('suspended'), isFalse);
    expect(isPassengerAccountActive('blocked'), isFalse);
    expect(isPassengerAccountActive(null), isFalse);
    expect(isPassengerAccountActive(''), isFalse);
    expect(isPassengerAccountActive('   '), isFalse);
  });

  test('password recovery rejects short, blank, or mismatched passwords', () {
    expect(isPasswordResetInputValid('12345678', '12345678'), isTrue);
    expect(isPasswordResetInputValid('1234567', '1234567'), isFalse);
    expect(isPasswordResetInputValid('        ', '        '), isFalse);
    expect(isPasswordResetInputValid('  1234567 ', '  1234567 '), isFalse);
    expect(isPasswordResetInputValid('12345678', '87654321'), isFalse);
  });

  test('public pilot keeps real ride dispatch disabled by default', () {
    expect(pilotSimulationOnly, isTrue);
    expect(canDispatchRealRide(pilotSimulationOnly: true), isFalse);
    expect(canDispatchRealRide(pilotSimulationOnly: false), isTrue);
  });

  test('booking requires an active passenger profile', () {
    expect(isPassengerProfileEligibleForBooking('passenger', 'active'), isTrue);
    expect(isPassengerProfileEligibleForBooking(' PASSENGER ', ' ACTIVE '), isTrue);
    expect(isPassengerProfileEligibleForBooking('driver', 'active'), isFalse);
    expect(isPassengerProfileEligibleForBooking('master_admin', 'active'), isFalse);
    expect(isPassengerProfileEligibleForBooking(null, 'active'), isFalse);
    expect(isPassengerProfileEligibleForBooking('passenger', 'suspended'), isFalse);
    expect(isPassengerProfileEligibleForBooking('passenger', null), isFalse);
  });

  test('live GPS updates do not recenter the map unless requested', () {
    expect(
      shouldRecenterMap(hadPosition: false, previousRequest: 0, nextRequest: 0),
      isTrue,
    );
    expect(
      shouldRecenterMap(hadPosition: true, previousRequest: 0, nextRequest: 0),
      isFalse,
    );
    expect(
      shouldRecenterMap(hadPosition: true, previousRequest: 0, nextRequest: 1),
      isTrue,
    );
  });

  testWidgets('startup splash shows only the MOONRIDE brand mark', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: StartupSplash()));

    expect(find.byType(BrandMark), findsOneWidget);
    expect(find.text('M'), findsOneWidget);
    expect(find.text('MOONRIDE GO'), findsNothing);
  });

  testWidgets('MOONRIDE GO brand mark uses white M and yellow location pin', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: BrandMark()));
    final mark = tester.widget<Text>(find.text('M'));
    final pin = tester.widget<Icon>(find.byIcon(Icons.location_pin));
    expect(mark.style?.color, const Color(0xFFE8EEF5));
    expect(pin.color, const Color(0xFFFFC928));
  });
}
