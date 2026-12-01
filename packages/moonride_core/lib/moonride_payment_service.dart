import 'dart:math';

import 'package:supabase_flutter/supabase_flutter.dart';

enum MoonrideBankProvider { bog, tbc }

class MoonridePaymentIntent {
  const MoonridePaymentIntent({
    required this.id,
    required this.checkoutUrl,
    required this.provider,
    required this.status,
  });

  final String id;
  final Uri checkoutUrl;
  final MoonrideBankProvider provider;
  final String status;

  factory MoonridePaymentIntent.fromJson(Map<String, dynamic> json) {
    final rawUrl = json['checkoutUrl']?.toString() ?? '';
    final uri = Uri.tryParse(rawUrl);
    final provider = json['provider'] == 'bog'
        ? MoonrideBankProvider.bog
        : MoonrideBankProvider.tbc;
    if (json['paymentIntentId'] is! String ||
        uri == null ||
        uri.scheme != 'https' ||
        uri.host.isEmpty) {
      throw const FormatException('Invalid secure checkout response.');
    }
    return MoonridePaymentIntent(
      id: json['paymentIntentId'] as String,
      checkoutUrl: uri,
      provider: provider,
      status: (json['status'] ?? 'pending').toString(),
    );
  }
}

class MoonridePaymentService {
  MoonridePaymentService._();

  static String _idempotencyKey() {
    final random = Random.secure();
    final bytes = List<int>.generate(16, (_) => random.nextInt(256));
    return bytes.map((value) => value.toRadixString(16).padLeft(2, '0')).join();
  }

  static Future<MoonridePaymentIntent> createRidePayment({
    required String rideId,
    required MoonrideBankProvider provider,
  }) async {
    final response = await Supabase.instance.client.functions.invoke(
      'moonride-payments',
      body: {
        'action': 'create_payment',
        'rideId': rideId,
        'provider': provider.name,
        'idempotencyKey': _idempotencyKey(),
      },
    );
    if (response.status < 200 || response.status >= 300 ||
        response.data is! Map) {
      final message = response.data is Map
          ? (response.data['error'] ?? 'გადახდის დაწყება ვერ მოხერხდა.').toString()
          : 'გადახდის დაწყება ვერ მოხერხდა.';
      throw Exception(message);
    }
    return MoonridePaymentIntent.fromJson(
      Map<String, dynamic>.from(response.data as Map),
    );
  }

  static Future<String> verifyPayment(String paymentIntentId) async {
    final response = await Supabase.instance.client.functions.invoke(
      'moonride-payments',
      body: {
        'action': 'verify_payment',
        'paymentIntentId': paymentIntentId,
      },
    );
    if (response.status < 200 || response.status >= 300 ||
        response.data is! Map) {
      final message = response.data is Map
          ? (response.data['error'] ?? 'გადახდის სტატუსის შემოწმება ვერ მოხერხდა.').toString()
          : 'გადახდის სტატუსის შემოწმება ვერ მოხერხდა.';
      throw Exception(message);
    }
    return (response.data['status'] ?? 'pending').toString();
  }
}
