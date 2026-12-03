import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:google_sign_in/google_sign_in.dart';

const moonrideSupabaseUrl = String.fromEnvironment(
  'SUPABASE_URL',
  defaultValue: 'https://ewdkhekztkzugrmsknay.supabase.co',
);
const moonrideGoogleServerClientId = String.fromEnvironment('GOOGLE_SERVER_CLIENT_ID');
const moonridePublishableKey = String.fromEnvironment(
  'SUPABASE_PUBLISHABLE_KEY',
  defaultValue: 'sb_publishable_bshUTophPUo2GGLjJCpe7w_v_F_lzyol',
);

Future<void> initializeMoonride() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Supabase.initialize(
    url: moonrideSupabaseUrl,
    publishableKey: moonridePublishableKey,
  );
}

class MoonrideGoogleAuth {
  static final GoogleSignIn _googleSignIn = GoogleSignIn(
    serverClientId: moonrideGoogleServerClientId,
    scopes: const ['email'],
  );

  static Future<void> signIn() async {
    if (moonrideGoogleServerClientId.isEmpty) {
      throw const AuthException(
        'Google Sign-In კონფიგურაციას აკლია Google Web OAuth Client ID.',
      );
    }
    final account = await _googleSignIn.signIn();
    if (account == null) return;
    final tokens = await account.authentication;
    final idToken = tokens.idToken;
    final accessToken = tokens.accessToken;
    if (idToken == null || accessToken == null) {
      throw const AuthException('Google ავტორიზაციის ტოკენები ვერ მივიღეთ.');
    }
    await Supabase.instance.client.auth.signInWithIdToken(
      provider: OAuthProvider.google,
      idToken: idToken,
      accessToken: accessToken,
    );
  }
}

class MoonrideColors {
  // MOONRIDE Classic Blue: dark navy surfaces, vivid blue actions, ice-white text.
  static const navy = Color(0xFF0E2A48);
  static const navyDeep = Color(0xFF071B34);
  static const panel = Color(0xFF102E4D);
  static const panelLight = Color(0xFF173B60);
  static const blue = Color(0xFF1769D2);
  static const blueBright = Color(0xFF4B9BFF);
  static const ice = Color(0xFFEAF4FF);
  static const muted = Color(0xFF9BB2C9);
  static const success = Color(0xFF42C99A);
  static const warning = Color(0xFFFFC45C);
  static const danger = Color(0xFFFF7285);
}

ThemeData get moonrideTheme {
  return ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    scaffoldBackgroundColor: MoonrideColors.navyDeep,
    colorScheme: ColorScheme.fromSeed(
      seedColor: MoonrideColors.blue,
      brightness: Brightness.dark,
      surface: MoonrideColors.panel,
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: MoonrideColors.navyDeep,
      foregroundColor: MoonrideColors.ice,
      elevation: 0,
      centerTitle: false,
    ),
    cardTheme: CardThemeData(
      color: MoonrideColors.panel,
      elevation: 0,
      margin: const EdgeInsets.symmetric(vertical: 6),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: MoonrideColors.ice.withValues(alpha: 0.08)),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: MoonrideColors.panelLight,
      labelStyle: const TextStyle(color: MoonrideColors.muted),
      hintStyle: const TextStyle(color: MoonrideColors.muted),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide.none,
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: MoonrideColors.navyDeep,
      indicatorColor: MoonrideColors.blue.withValues(alpha: 0.28),
      labelTextStyle: const WidgetStatePropertyAll(
        TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: MoonrideColors.ice),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: MoonrideColors.blue,
        foregroundColor: Colors.white,
        minimumSize: const Size(0, 48),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: MoonrideColors.blueBright,
        side: const BorderSide(color: MoonrideColors.blueBright),
        minimumSize: const Size(0, 44),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    ),
  );
}

class MoonrideBrandMark extends StatelessWidget {
  const MoonrideBrandMark({super.key, this.size = 52});
  final double size;

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: size,
      child: SvgPicture.asset(
        'assets/moonride-app-icon.svg',
        package: 'moonride_core',
        fit: BoxFit.contain,
        semanticsLabel: 'MOONRIDE logo',
      ),
    );
  }
}

typedef MoonrideHomeBuilder = Widget Function(
  BuildContext context,
  User user,
  Map<String, dynamic> profile,
);

class MoonrideApp extends StatelessWidget {
  const MoonrideApp({
    super.key,
    required this.appName,
    required this.expectedRole,
    required this.homeBuilder,
    this.allowGoogleAuth = false,
    this.allowPhoneAuth = false,
  });

  final String appName;
  final String expectedRole;
  final MoonrideHomeBuilder homeBuilder;
  final bool allowGoogleAuth;
  final bool allowPhoneAuth;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: appName,
      debugShowCheckedModeBanner: false,
      theme: moonrideTheme,
      home: _MoonrideSplashGate(
        child: _MoonrideRoleGate(
          appName: appName,
          expectedRole: expectedRole,
          homeBuilder: homeBuilder,
          allowGoogleAuth: allowGoogleAuth,
          allowPhoneAuth: allowPhoneAuth,
        ),
      ),
    );
  }
}

class _MoonrideSplashGate extends StatefulWidget {
  const _MoonrideSplashGate({required this.child});
  final Widget child;

  @override
  State<_MoonrideSplashGate> createState() => _MoonrideSplashGateState();
}

class _MoonrideSplashGateState extends State<_MoonrideSplashGate>
    with SingleTickerProviderStateMixin {
  bool _showApp = false;
  late final AnimationController _logoController = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1150),
    lowerBound: 0.90,
    upperBound: 1.08,
  )..repeat(reverse: true);

  @override
  void initState() {
    super.initState();
    Timer(const Duration(milliseconds: 1800), () {
      if (mounted) setState(() => _showApp = true);
    });
  }

  @override
  void dispose() {
    _logoController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_showApp) return widget.child;
    return Scaffold(
      backgroundColor: MoonrideColors.navyDeep,
      body: Stack(
        children: [
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  center: Alignment.center,
                  radius: 0.95,
                  colors: [
                    MoonrideColors.panel.withValues(alpha: 0.82),
                    MoonrideColors.navyDeep,
                  ],
                ),
              ),
            ),
          ),
          Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                AnimatedBuilder(
                  animation: _logoController,
                  builder: (context, child) => Transform.scale(
                    scale: _logoController.value,
                    child: child,
                  ),
                  child: const MoonrideBrandMark(size: 250),
                ),
                const SizedBox(height: 34),
                SizedBox(
                  width: 118,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: const LinearProgressIndicator(
                      minHeight: 4,
                      backgroundColor: MoonrideColors.panelLight,
                      valueColor: AlwaysStoppedAnimation<Color>(
                        MoonrideColors.blueBright,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _MoonrideRoleGate extends StatefulWidget {
  const _MoonrideRoleGate({
    required this.appName,
    required this.expectedRole,
    required this.homeBuilder,
    required this.allowGoogleAuth,
    required this.allowPhoneAuth,
  });

  final String appName;
  final String expectedRole;
  final MoonrideHomeBuilder homeBuilder;
  final bool allowGoogleAuth;
  final bool allowPhoneAuth;

  @override
  State<_MoonrideRoleGate> createState() => _MoonrideRoleGateState();
}

class _MoonrideRoleGateState extends State<_MoonrideRoleGate> {
  StreamSubscription<AuthState>? _authSubscription;
  Map<String, dynamic>? _profile;
  bool _loading = true;
  String? _error;
  int _loadToken = 0;

  @override
  void initState() {
    super.initState();
    _authSubscription =
        Supabase.instance.client.auth.onAuthStateChange.listen((_) {
      _loadProfile();
    });
    _loadProfile();
  }

  @override
  void dispose() {
    _authSubscription?.cancel();
    super.dispose();
  }

  Future<void> _loadProfile() async {
    final token = ++_loadToken;
    final user = Supabase.instance.client.auth.currentUser;
    if (user == null) {
      if (!mounted) return;
      setState(() {
        _profile = null;
        _error = null;
        _loading = false;
      });
      return;
    }

    if (mounted) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }

    try {
      final row = await Supabase.instance.client
          .from('profiles')
          .select('id,email,full_name,phone,role,account_status')
          .eq('id', user.id)
          .maybeSingle();
      if (!mounted || token != _loadToken) return;
      setState(() {
        _profile = row;
        _loading = false;
      });
    } catch (error) {
      if (!mounted || token != _loadToken) return;
      setState(() {
        _error = 'პროფილის შემოწმება ვერ მოხერხდა: $error';
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = Supabase.instance.client.auth.currentUser;
    if (_loading) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }
    if (_error != null) {
      return _GateMessage(
        appName: widget.appName,
        message: _error!,
        actionLabel: 'ხელახლა შემოწმება',
        onAction: _loadProfile,
      );
    }
    if (user == null) {
      return _MoonrideSignIn(appName: widget.appName, allowGoogleAuth: widget.allowGoogleAuth, allowPhoneAuth: widget.allowPhoneAuth);
    }
    if (_profile == null ||
        _profile!['role'] != widget.expectedRole ||
        _profile!['account_status'] == 'suspended') {
      return _GateMessage(
        appName: widget.appName,
        message: _profile == null
            ? 'ამ ანგარიშისთვის MOONRIDE პროფილი ვერ მოიძებნა.'
            : 'ამ აპში შესვლა დაშვებულია მხოლოდ ${widget.expectedRole} როლისთვის. '
                'თქვენი როლია: ${_profile!['role']}.',
        actionLabel: 'სხვა ანგარიშით შესვლა',
        onAction: () async => Supabase.instance.client.auth.signOut(),
      );
    }
    return widget.homeBuilder(context, user, _profile!);
  }
}

class _MoonrideSignIn extends StatefulWidget {
  const _MoonrideSignIn({required this.appName, required this.allowGoogleAuth, required this.allowPhoneAuth});
  final String appName;
  final bool allowGoogleAuth;
  final bool allowPhoneAuth;

  @override
  State<_MoonrideSignIn> createState() => _MoonrideSignInState();
}

class _MoonrideSignInState extends State<_MoonrideSignIn> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _phone = TextEditingController();
  final _otp = TextEditingController();
  final _fullName = TextEditingController();
  bool _busy = false;
  bool _obscure = true;
  bool _phoneMode = false;
  bool _otpSent = false;
  bool _registerPhone = false;
  String? _message;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    _phone.dispose();
    _otp.dispose();
    _fullName.dispose();
    super.dispose();
  }


  String get _normalizedPhone => _phone.text.trim().replaceAll(RegExp(r'[\s()-]'), '');

  void _togglePhoneMode() {
    setState(() {
      _phoneMode = !_phoneMode;
      _otpSent = false;
      _otp.clear();
      _message = null;
    });
  }

  Future<void> _requestPhoneOtp() async {
    final phone = _normalizedPhone;
    if (!RegExp(r'^\+[1-9]\d{7,14}$').hasMatch(phone)) {
      setState(() => _message = 'შეიყვანე ტელეფონის ნომერი საერთაშორისო ფორმატით.');
      return;
    }
    if (_registerPhone && _fullName.text.trim().split(RegExp(r'\s+')).length < 2) {
      setState(() => _message = 'მძღოლის რეგისტრაციისთვის შეიყვანე სახელი და გვარი.');
      return;
    }
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      await Supabase.instance.client.auth.signInWithOtp(
        phone: phone,
        shouldCreateUser: _registerPhone,
      );
      if (mounted) {
        setState(() {
          _otpSent = true;
          _message = 'SMS კოდი გაიგზავნა. შეიყვანე მიღებული კოდი.';
        });
      }
    } on AuthException catch (error) {
      if (mounted) setState(() => _message = error.message);
    } catch (_) {
      if (mounted) setState(() => _message = 'SMS კოდის გაგზავნა ვერ მოხერხდა. სცადე მოგვიანებით.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _verifyPhoneOtp() async {
    final phone = _normalizedPhone;
    final code = _otp.text.trim();
    if (code.length < 4) {
      setState(() => _message = 'შეიყვანე SMS-ით მიღებული კოდი.');
      return;
    }
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      await Supabase.instance.client.auth.verifyOTP(
        phone: phone,
        token: code,
        type: OtpType.sms,
      );
      if (_registerPhone) {
        final response = await Supabase.instance.client.functions.invoke(
          'driver-register',
          body: {'full_name': _fullName.text.trim()},
        );
        if (response.status < 200 || response.status >= 300) {
          throw Exception('მძღოლის ანგარიშის შექმნა ვერ დასრულდა.');
        }
        await Supabase.instance.client.auth.refreshSession();
      }
    } on AuthException catch (error) {
      if (mounted) setState(() => _message = error.message);
    } catch (_) {
      if (mounted) setState(() => _message = 'ტელეფონის დადასტურება ვერ მოხერხდა. გადაამოწმე ინფორმაცია და სცადე თავიდან.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _registerGoogleDriver() async {
    final user = Supabase.instance.client.auth.currentUser;
    if (user == null) throw Exception('Google ანგარიში ვერ დადასტურდა.');
    final metadata = user.userMetadata ?? const <String, dynamic>{};
    final fullName = (metadata['full_name'] ?? metadata['name'] ??
        user.email?.split('@').first ?? 'MOONRIDE Driver').toString().trim();
    final response = await Supabase.instance.client.functions.invoke(
      'driver-register',
      body: {'full_name': fullName},
    );
    if (response.status < 200 || response.status >= 300) {
      throw Exception('მძღოლის ანგარიშის შექმნა ვერ დასრულდა.');
    }
    await Supabase.instance.client.auth.refreshSession();
  }

  Future<void> _signIn() async {
    if (_email.text.trim().isEmpty || _password.text.isEmpty) {
      setState(() => _message = 'შეიყვანე ელფოსტა და პაროლი.');
      return;
    }
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      await Supabase.instance.client.auth.signInWithPassword(
        email: _email.text.trim(),
        password: _password.text,
      );
    } on AuthException catch (error) {
      if (mounted) setState(() => _message = error.message);
    } catch (error) {
      if (mounted) setState(() => _message = 'შესვლა ვერ შესრულდა: $error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _signInWithGoogle() async {
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      await MoonrideGoogleAuth.signIn();
      if (widget.allowPhoneAuth) await _registerGoogleDriver();
    } on AuthException catch (error) {
      if (mounted) setState(() => _message = error.message);
    } catch (error) {
      if (mounted) setState(() => _message = 'Google ანგარიშით შესვლა ვერ შესრულდა: $error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _resetPassword() async {
    final email = _email.text.trim();
    if (!email.contains('@')) {
      setState(() => _message = 'პაროლის აღსადგენად ჯერ შეიყვანე სწორი ელფოსტა.');
      return;
    }
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      await Supabase.instance.client.auth.resetPasswordForEmail(email);
      if (mounted) {
        setState(() => _message = 'პაროლის აღდგენის ინსტრუქცია გაიგზავნა ელფოსტაზე.');
      }
    } on AuthException catch (error) {
      if (mounted) setState(() => _message = error.message);
    } catch (error) {
      if (mounted) setState(() => _message = 'შეცდომა: $error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(22),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Center(child: MoonrideBrandMark(size: 100)),
                      const SizedBox(height: 12),
                      Text(
                        widget.appName,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 25,
                          fontWeight: FontWeight.w900,
                          color: MoonrideColors.ice,
                        ),
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        'შესვლა დაცული MOONRIDE ანგარიშით',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: MoonrideColors.muted),
                      ),
                      const SizedBox(height: 22),

                      if (!_phoneMode) ...[
                        TextField(
                          controller: _email,
                          keyboardType: TextInputType.emailAddress,
                          autofillHints: const [AutofillHints.username],
                          decoration: const InputDecoration(
                            labelText: 'ელფოსტა',
                            prefixIcon: Icon(Icons.mail_outline),
                          ),
                        ),
                        const SizedBox(height: 12),
                        TextField(
                          controller: _password,
                          obscureText: _obscure,
                          autofillHints: const [AutofillHints.password],
                          onSubmitted: (_) => _busy ? null : _signIn(),
                          decoration: InputDecoration(
                            labelText: 'პაროლი',
                            prefixIcon: const Icon(Icons.lock_outline),
                            suffixIcon: IconButton(
                              onPressed: () => setState(() => _obscure = !_obscure),
                              icon: Icon(_obscure ? Icons.visibility : Icons.visibility_off),
                            ),
                          ),
                        ),
                        const SizedBox(height: 18),
                        FilledButton(
                          onPressed: _busy ? null : _signIn,
                          child: _busy
                              ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                              : const Text('შესვლა'),
                        ),
                        TextButton(
                          onPressed: _busy ? null : _resetPassword,
                          child: const Text('პაროლის აღდგენა'),
                        ),
                      ],
                      if (_phoneMode) ...[
                        TextField(
                          controller: _phone,
                          keyboardType: TextInputType.phone,
                          autofillHints: const [AutofillHints.telephoneNumber],
                          decoration: const InputDecoration(
                            labelText: 'ტელეფონი (+995…)',
                            prefixIcon: Icon(Icons.phone_outlined),
                          ),
                        ),
                        if (_registerPhone) ...[
                          const SizedBox(height: 12),
                          TextField(
                            controller: _fullName,
                            textCapitalization: TextCapitalization.words,
                            decoration: const InputDecoration(
                              labelText: 'მძღოლის სახელი და გვარი',
                              prefixIcon: Icon(Icons.person_outline),
                            ),
                          ),
                        ],
                        if (_otpSent) ...[
                          const SizedBox(height: 12),
                          TextField(
                            controller: _otp,
                            keyboardType: TextInputType.number,
                            autofillHints: const [AutofillHints.oneTimeCode],
                            decoration: const InputDecoration(
                              labelText: 'SMS კოდი',
                              prefixIcon: Icon(Icons.sms_outlined),
                            ),
                          ),
                        ],
                        const SizedBox(height: 18),
                        FilledButton(
                          onPressed: _busy ? null : (_otpSent ? _verifyPhoneOtp : _requestPhoneOtp),
                          child: _busy
                              ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                              : Text(_otpSent ? 'კოდის დადასტურება' : 'SMS კოდის გაგზავნა'),
                        ),
                        TextButton(
                          onPressed: _busy || _otpSent ? null : () => setState(() {
                            _registerPhone = !_registerPhone;
                            _message = null;
                          }),
                          child: Text(_registerPhone ? 'უკვე გაქვს ანგარიში? ტელეფონით შესვლა' : 'მძღოლის ახალი ანგარიშის შექმნა'),
                        ),
                        TextButton(
                          onPressed: _busy ? null : _togglePhoneMode,
                          child: const Text('ელფოსტით შესვლა'),
                        ),
                      ],
                      if (widget.allowPhoneAuth && !_phoneMode) ...[
                        const SizedBox(height: 6),
                        OutlinedButton.icon(
                          onPressed: _busy ? null : _togglePhoneMode,
                          icon: const Icon(Icons.phone_android_outlined),
                          label: const Text('ტელეფონით შესვლა / რეგისტრაცია'),
                        ),
                      ],
                      if (_message != null) ...[
                        const SizedBox(height: 12),
                        Text(
                          _message!,
                          style: const TextStyle(color: MoonrideColors.warning),
                        ),
                      ],
                      const SizedBox(height: 18),
                      FilledButton(
                        onPressed: _busy ? null : _signIn,
                        child: _busy
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              )
                            : const Text('შესვლა'),
                      ),
                      TextButton(
                        onPressed: _busy ? null : _resetPassword,
                        child: const Text('პაროლის აღდგენა'),
                      ),
                      if (widget.allowGoogleAuth) ...[
                        const SizedBox(height: 6),
                        OutlinedButton.icon(
                          onPressed: _busy ? null : _signInWithGoogle,
                          icon: const Icon(Icons.g_mobiledata, size: 28),
                          label: const Text('Google ანგარიშით შესვლა'),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _GateMessage extends StatelessWidget {
  const _GateMessage({
    required this.appName,
    required this.message,
    required this.actionLabel,
    required this.onAction,
  });

  final String appName;
  final String message;
  final String actionLabel;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(appName)),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.shield_outlined,
                      size: 48, color: MoonrideColors.blueBright),
                  const SizedBox(height: 14),
                  Text(message, textAlign: TextAlign.center),
                  const SizedBox(height: 18),
                  FilledButton(
                    onPressed: onAction,
                    child: Text(actionLabel),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
).hasMatch(phone)) {
      setState(() => _message = 'შეიყვანე ტელეფონის ნომერი საერთაშორისო ფორმატით.');
      return;
    }
    if (_registerPhone && _fullName.text.trim().split(RegExp(r'\\s+')).length < 2) {
      setState(() => _message = 'მძღოლის რეგისტრაციისთვის შეიყვანე სახელი და გვარი.');
      return;
    }
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      await Supabase.instance.client.auth.signInWithOtp(
        phone: phone,
        shouldCreateUser: _registerPhone,
      );
      if (mounted) {
        setState(() {
          _otpSent = true;
          _message = 'SMS კოდი გაიგზავნა. შეიყვანე მიღებული კოდი.';
        });
      }
    } on AuthException catch (error) {
      if (mounted) setState(() => _message = error.message);
    } catch (_) {
      if (mounted) setState(() => _message = 'SMS კოდის გაგზავნა ვერ მოხერხდა. სცადე მოგვიანებით.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _verifyPhoneOtp() async {
    final phone = _normalizedPhone;
    final code = _otp.text.trim();
    if (code.length < 4) {
      setState(() => _message = 'შეიყვანე SMS-ით მიღებული კოდი.');
      return;
    }
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      await Supabase.instance.client.auth.verifyOTP(
        phone: phone,
        token: code,
        type: OtpType.sms,
      );
      if (_registerPhone) {
        final response = await Supabase.instance.client.functions.invoke(
          'driver-register',
          body: {'full_name': _fullName.text.trim()},
        );
        if (response.status < 200 || response.status >= 300) {
          throw Exception('მძღოლის ანგარიშის შექმნა ვერ დასრულდა.');
        }
        await Supabase.instance.client.auth.refreshSession();
      }
    } on AuthException catch (error) {
      if (mounted) setState(() => _message = error.message);
    } catch (_) {
      if (mounted) setState(() => _message = 'ტელეფონის დადასტურება ვერ მოხერხდა. გადაამოწმე ინფორმაცია და სცადე თავიდან.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _registerGoogleDriver() async {
    final user = Supabase.instance.client.auth.currentUser;
    if (user == null) throw Exception('Google ანგარიში ვერ დადასტურდა.');
    final metadata = user.userMetadata ?? const <String, dynamic>{};
    final fullName = (metadata['full_name'] ?? metadata['name'] ??
        user.email?.split('@').first ?? 'MOONRIDE Driver').toString().trim();
    final response = await Supabase.instance.client.functions.invoke(
      'driver-register',
      body: {'full_name': fullName},
    );
    if (response.status < 200 || response.status >= 300) {
      throw Exception('მძღოლის ანგარიშის შექმნა ვერ დასრულდა.');
    }
    await Supabase.instance.client.auth.refreshSession();
  }

  Future<void> _signIn() async {
    if (_email.text.trim().isEmpty || _password.text.isEmpty) {
      setState(() => _message = 'შეიყვანე ელფოსტა და პაროლი.');
      return;
    }
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      await Supabase.instance.client.auth.signInWithPassword(
        email: _email.text.trim(),
        password: _password.text,
      );
    } on AuthException catch (error) {
      if (mounted) setState(() => _message = error.message);
    } catch (error) {
      if (mounted) setState(() => _message = 'შესვლა ვერ შესრულდა: $error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _signInWithGoogle() async {
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      await MoonrideGoogleAuth.signIn();
      if (widget.allowPhoneAuth) await _registerGoogleDriver();
    } on AuthException catch (error) {
      if (mounted) setState(() => _message = error.message);
    } catch (error) {
      if (mounted) setState(() => _message = 'Google ანგარიშით შესვლა ვერ შესრულდა: $error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _resetPassword() async {
    final email = _email.text.trim();
    if (!email.contains('@')) {
      setState(() => _message = 'პაროლის აღსადგენად ჯერ შეიყვანე სწორი ელფოსტა.');
      return;
    }
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      await Supabase.instance.client.auth.resetPasswordForEmail(email);
      if (mounted) {
        setState(() => _message = 'პაროლის აღდგენის ინსტრუქცია გაიგზავნა ელფოსტაზე.');
      }
    } on AuthException catch (error) {
      if (mounted) setState(() => _message = error.message);
    } catch (error) {
      if (mounted) setState(() => _message = 'შეცდომა: $error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(22),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Center(child: MoonrideBrandMark(size: 100)),
                      const SizedBox(height: 12),
                      Text(
                        widget.appName,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 25,
                          fontWeight: FontWeight.w900,
                          color: MoonrideColors.ice,
                        ),
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        'შესვლა დაცული MOONRIDE ანგარიშით',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: MoonrideColors.muted),
                      ),
                      const SizedBox(height: 22),

                      if (!_phoneMode) ...[
                        TextField(
                          controller: _email,
                          keyboardType: TextInputType.emailAddress,
                          autofillHints: const [AutofillHints.username],
                          decoration: const InputDecoration(
                            labelText: 'ელფოსტა',
                            prefixIcon: Icon(Icons.mail_outline),
                          ),
                        ),
                        const SizedBox(height: 12),
                        TextField(
                          controller: _password,
                          obscureText: _obscure,
                          autofillHints: const [AutofillHints.password],
                          onSubmitted: (_) => _busy ? null : _signIn(),
                          decoration: InputDecoration(
                            labelText: 'პაროლი',
                            prefixIcon: const Icon(Icons.lock_outline),
                            suffixIcon: IconButton(
                              onPressed: () => setState(() => _obscure = !_obscure),
                              icon: Icon(_obscure ? Icons.visibility : Icons.visibility_off),
                            ),
                          ),
                        ),
                        const SizedBox(height: 18),
                        FilledButton(
                          onPressed: _busy ? null : _signIn,
                          child: _busy
                              ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                              : const Text('შესვლა'),
                        ),
                        TextButton(
                          onPressed: _busy ? null : _resetPassword,
                          child: const Text('პაროლის აღდგენა'),
                        ),
                      ],
                      if (_phoneMode) ...[
                        TextField(
                          controller: _phone,
                          keyboardType: TextInputType.phone,
                          autofillHints: const [AutofillHints.telephoneNumber],
                          decoration: const InputDecoration(
                            labelText: 'ტელეფონი (+995…)',
                            prefixIcon: Icon(Icons.phone_outlined),
                          ),
                        ),
                        if (_registerPhone) ...[
                          const SizedBox(height: 12),
                          TextField(
                            controller: _fullName,
                            textCapitalization: TextCapitalization.words,
                            decoration: const InputDecoration(
                              labelText: 'მძღოლის სახელი და გვარი',
                              prefixIcon: Icon(Icons.person_outline),
                            ),
                          ),
                        ],
                        if (_otpSent) ...[
                          const SizedBox(height: 12),
                          TextField(
                            controller: _otp,
                            keyboardType: TextInputType.number,
                            autofillHints: const [AutofillHints.oneTimeCode],
                            decoration: const InputDecoration(
                              labelText: 'SMS კოდი',
                              prefixIcon: Icon(Icons.sms_outlined),
                            ),
                          ),
                        ],
                        const SizedBox(height: 18),
                        FilledButton(
                          onPressed: _busy ? null : (_otpSent ? _verifyPhoneOtp : _requestPhoneOtp),
                          child: _busy
                              ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                              : Text(_otpSent ? 'კოდის დადასტურება' : 'SMS კოდის გაგზავნა'),
                        ),
                        TextButton(
                          onPressed: _busy || _otpSent ? null : () => setState(() {
                            _registerPhone = !_registerPhone;
                            _message = null;
                          }),
                          child: Text(_registerPhone ? 'უკვე გაქვს ანგარიში? ტელეფონით შესვლა' : 'მძღოლის ახალი ანგარიშის შექმნა'),
                        ),
                        TextButton(
                          onPressed: _busy ? null : _togglePhoneMode,
                          child: const Text('ელფოსტით შესვლა'),
                        ),
                      ],
                      if (widget.allowPhoneAuth && !_phoneMode) ...[
                        const SizedBox(height: 6),
                        OutlinedButton.icon(
                          onPressed: _busy ? null : _togglePhoneMode,
                          icon: const Icon(Icons.phone_android_outlined),
                          label: const Text('ტელეფონით შესვლა / რეგისტრაცია'),
                        ),
                      ],
                      if (_message != null) ...[
                        const SizedBox(height: 12),
                        Text(
                          _message!,
                          style: const TextStyle(color: MoonrideColors.warning),
                        ),
                      ],
                      const SizedBox(height: 18),
                      FilledButton(
                        onPressed: _busy ? null : _signIn,
                        child: _busy
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              )
                            : const Text('შესვლა'),
                      ),
                      TextButton(
                        onPressed: _busy ? null : _resetPassword,
                        child: const Text('პაროლის აღდგენა'),
                      ),
                      if (widget.allowGoogleAuth) ...[
                        const SizedBox(height: 6),
                        OutlinedButton.icon(
                          onPressed: _busy ? null : _signInWithGoogle,
                          icon: const Icon(Icons.g_mobiledata, size: 28),
                          label: const Text('Google ანგარიშით შესვლა'),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _GateMessage extends StatelessWidget {
  const _GateMessage({
    required this.appName,
    required this.message,
    required this.actionLabel,
    required this.onAction,
  });

  final String appName;
  final String message;
  final String actionLabel;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(appName)),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.shield_outlined,
                      size: 48, color: MoonrideColors.blueBright),
                  const SizedBox(height: 14),
                  Text(message, textAlign: TextAlign.center),
                  const SizedBox(height: 18),
                  FilledButton(
                    onPressed: onAction,
                    child: Text(actionLabel),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
