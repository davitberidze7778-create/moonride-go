import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:moonride_core/moonride_core.dart';
import 'package:moonride_core/moonride_payment_service.dart';
import 'package:moonride_core/moonride_support_sos.dart';
import 'package:moonride_maps/moonride_mapbox_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:geolocator/geolocator.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:url_launcher/url_launcher.dart';
import 'staff_go_passenger_page.dart';

const _navy = MoonrideColors.navyDeep;
const _panel = MoonrideColors.panel;
const _panelLight = MoonrideColors.panelLight;
const _yellow = MoonrideColors.warning;
const _silver = MoonrideColors.ice;

class AppConfig {
  static const supabaseUrl = String.fromEnvironment(
    'SUPABASE_URL',
    defaultValue: 'https://ewdkhekztkzugrmsknay.supabase.co',
  );
  static const supabasePublishableKey = String.fromEnvironment(
    'SUPABASE_PUBLISHABLE_KEY',
    defaultValue: 'sb_publishable_bshUTophPUo2GGLjJCpe7w_vF_lzyol',
  );
  static const googleServerClientId = String.fromEnvironment('GOOGLE_SERVER_CLIENT_ID');
  static bool get supabaseConfigured =>
      supabaseUrl.startsWith('https://') &&
      (supabasePublishableKey.startsWith('sb_publishable_') || supabasePublishableKey.startsWith('eyJ'));
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  initializeMoonrideMapbox();

  if (AppConfig.supabaseConfigured) {
    await Supabase.initialize(
      url: AppConfig.supabaseUrl,
      publishableKey: AppConfig.supabasePublishableKey,
    );
  }

  runApp(const MoonridePassengerApp());
}

class MoonridePassengerApp extends StatelessWidget {
  const MoonridePassengerApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'MoonrideGo',
      debugShowCheckedModeBanner: false,
      theme: moonrideTheme,
      home: const LaunchGate(),
    );
  }
}

class BrandMark extends StatelessWidget {
  const BrandMark({super.key, this.size = 46});
  final double size;

  @override
  Widget build(BuildContext context) => MoonrideBrandMark(size: size);
}

class PasswordRecoveryLatch extends ValueNotifier<bool> {
  PasswordRecoveryLatch() : super(false);

  void handle(AuthChangeEvent event) {
    if (event == AuthChangeEvent.passwordRecovery) {
      value = true;
    } else if (event == AuthChangeEvent.signedOut) {
      value = false;
    }
  }
}

class LaunchGate extends StatefulWidget {
  const LaunchGate({super.key, this.authBuilder});

  final WidgetBuilder? authBuilder;

  @override
  State<LaunchGate> createState() => _LaunchGateState();
}

class _LaunchGateState extends State<LaunchGate>
    with SingleTickerProviderStateMixin {
  bool _showAuth = false;
  Timer? _splashTimer;
  late final AnimationController _logoController = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1150),
    lowerBound: 0.90,
    upperBound: 1.08,
  )..repeat(reverse: true);
  final PasswordRecoveryLatch _passwordRecovery = PasswordRecoveryLatch();
  StreamSubscription<AuthState>? _authSubscription;

  @override
  void initState() {
    super.initState();
    // Listen immediately: the five-second branded splash must not hide
    // Supabase's one-shot passwordRecovery event from the auth screen.
    if (widget.authBuilder == null && AppConfig.supabaseConfigured) {
      _authSubscription =
          Supabase.instance.client.auth.onAuthStateChange.listen((state) {
        _passwordRecovery.handle(state.event);
      });
    }
    _splashTimer = Timer(const Duration(milliseconds: 1800), () {
      if (mounted) setState(() => _showAuth = true);
    });
  }

  @override
  void dispose() {
    _splashTimer?.cancel();
    _authSubscription?.cancel();
    _logoController.dispose();
    _passwordRecovery.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_showAuth) {
      return widget.authBuilder?.call(context) ??
          AuthGate(passwordRecovery: _passwordRecovery);
    }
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
                    _panel.withValues(alpha: 0.88),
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
                  child: const BrandMark(size: 240),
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

class AuthGate extends StatelessWidget {
  const AuthGate({super.key, required this.passwordRecovery});

  final PasswordRecoveryLatch passwordRecovery;

  @override
  Widget build(BuildContext context) {
    if (!AppConfig.supabaseConfigured) {
      return const _SetupNotice(
        title: 'სერვერთან კავშირი დაყენებული არ არის',
        message: 'მგზავრობის სერვისი დროებით მიუწვდომელია. სცადე მოგვიანებით ან დაუკავშირდი მხარდაჭერას.',
      );
    }

    final client = Supabase.instance.client;
    return StreamBuilder<AuthState>(
      stream: client.auth.onAuthStateChange,
      builder: (context, snapshot) {
        final event = snapshot.data?.event;
        if (event == AuthChangeEvent.passwordRecovery ||
            event == AuthChangeEvent.signedOut) {
          passwordRecovery.handle(event!);
        }
        final session = snapshot.data?.session ?? client.auth.currentSession;
        if (passwordRecovery.value) {
          return const PasswordUpdateScreen();
        }
        if (session == null) return const AuthScreen();
        return PassengerHome(userId: session.user.id);
      },
    );
  }
}

class PasswordUpdateScreen extends StatefulWidget {
  const PasswordUpdateScreen({super.key});

  @override
  State<PasswordUpdateScreen> createState() => _PasswordUpdateScreenState();
}

class _PasswordUpdateScreenState extends State<PasswordUpdateScreen> {
  final _formKey = GlobalKey<FormState>();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  bool _busy = false;
  bool _completed = false;
  String? _message;

  @override
  void dispose() {
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _savePassword() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      await Supabase.instance.client.auth.updateUser(
        UserAttributes(password: _password.text),
      );
      if (mounted) setState(() => _completed = true);
    } on AuthException catch (_) {
      if (mounted) setState(() => _message = 'მოქმედება ვერ შესრულდა. გადაამოწმე მონაცემები და სცადე თავიდან.');
    } catch (_) {
      if (mounted) {
        setState(() => _message = 'პაროლის შეცვლა ვერ შესრულდა. სცადე ხელახლა.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _returnToSignIn() async {
    await Supabase.instance.client.auth.signOut();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _navy,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(22),
                  child: _completed
                      ? Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const BrandMark(size: 72),
                            const SizedBox(height: 18),
                            const Text(
                              'პაროლი წარმატებით შეიცვალა',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: _silver,
                                fontSize: 20,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(height: 18),
                            FilledButton(
                              onPressed: _returnToSignIn,
                              child: const Text('შესვლაზე დაბრუნება'),
                            ),
                          ],
                        )
                      : Form(
                          key: _formKey,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Text(
                                'ახალი პაროლი',
                                style: TextStyle(
                                  color: _silver,
                                  fontSize: 21,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              const SizedBox(height: 18),
                              TextFormField(
                                controller: _password,
                                obscureText: true,
                                decoration: const InputDecoration(
                                  labelText: 'ახალი პაროლი',
                                  prefixIcon: Icon(Icons.lock_outline),
                                ),
                                validator: (value) =>
                                    value == null || value.length < 8
                                        ? 'პაროლი უნდა შეიცავდეს მინიმუმ 8 სიმბოლოს'
                                        : null,
                              ),
                              const SizedBox(height: 12),
                              TextFormField(
                                controller: _confirm,
                                obscureText: true,
                                decoration: const InputDecoration(
                                  labelText: 'გაიმეორე ახალი პაროლი',
                                  prefixIcon: Icon(Icons.lock_reset),
                                ),
                                validator: (value) =>
                                    value != _password.text
                                        ? 'პაროლები ერთმანეთს არ ემთხვევა'
                                        : null,
                              ),
                              if (_message != null) ...[
                                const SizedBox(height: 12),
                                Text(_message!, style: const TextStyle(color: _yellow)),
                              ],
                              const SizedBox(height: 18),
                              FilledButton(
                                onPressed: _busy ? null : _savePassword,
                                child: _busy
                                    ? const SizedBox(
                                        height: 20,
                                        width: 20,
                                        child: CircularProgressIndicator(strokeWidth: 2),
                                      )
                                    : const Text('პაროლის შენახვა'),
                              ),
                            ],
                          ),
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

class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key});

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _phone = TextEditingController();
  final _otp = TextEditingController();
  bool _register = false;
  bool _phoneMode = false;
  bool _otpSent = false;
  bool _busy = false;
  String? _message;

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _password.dispose();
    _phone.dispose();
    _otp.dispose();
    super.dispose();
  }

  String get _normalizedPhone {
    final raw = _phone.text.trim();
    final digits = raw.replaceAll(RegExp('[^0-9]'), '');
    if (raw.startsWith('+') && digits.length >= 8 && digits.length <= 15) return '+$digits';
    if (digits.length == 9 && digits.startsWith('5')) return '+995$digits';
    if (digits.startsWith('995') && digits.length >= 11 && digits.length <= 14) return '+$digits';
    return '';
  }

  Future<void> _submit() async {
    if (_phoneMode) {
      if (_normalizedPhone.isEmpty) {
        setState(() => _message = 'შეიყვანე სწორი ნომერი საერთაშორისო ფორმატით (+995...).');
        return;
      }
      if (_register && _name.text.trim().length < 2) {
        setState(() => _message = 'შეიყვანე სახელი და გვარი.');
        return;
      }
      if (_otpSent && !RegExp(r'^[0-9]{6}$').hasMatch(_otp.text.trim())) {
        setState(() => _message = 'შეიყვანე SMS-ით მიღებული 6-ნიშნა კოდი.');
        return;
      }
    } else if (!_formKey.currentState!.validate()) {
      return;
    }

    setState(() { _busy = true; _message = null; });
    try {
      final auth = Supabase.instance.client.auth;
      if (_phoneMode) {
        final phone = _normalizedPhone;
        if (!_otpSent) {
          await auth.signInWithOtp(phone: phone, shouldCreateUser: _register);
          if (mounted) setState(() {
            _otpSent = true;
            _message = 'SMS კოდი გაიგზავნა $phone ნომერზე. შეიყვანე მიღებული კოდი.';
          });
        } else {
          await auth.verifyOTP(phone: phone, token: _otp.text.trim(), type: OtpType.sms);
          if (_register) {
            final user = auth.currentUser;
            if (user != null) {
              await Supabase.instance.client.from('profiles').update({
                'full_name': _name.text.trim(),
                'phone': phone,
              }).eq('id', user.id);
            }
          }
        }
      } else if (_register) {
        final response = await auth.signUp(
          email: _email.text.trim(),
          password: _password.text,
          data: {'full_name': _name.text.trim()},
        );
        if (response.session == null && mounted) {
          setState(() => _message = 'რეგისტრაცია მიღებულია. შეამოწმე ელფოსტა ანგარიშის დასადასტურებლად.');
        }
      } else {
        await auth.signInWithPassword(email: _email.text.trim(), password: _password.text);
      }
    } on AuthException catch (_) {
      if (mounted) setState(() => _message = 'მოქმედება ვერ შესრულდა. გადაამოწმე მონაცემები და სცადე თავიდან.');
    } catch (_) {
      if (mounted) setState(() => _message = 'კავშირი ვერ შედგა. შეამოწმე ინტერნეტი და სცადე ხელახლა.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _togglePhoneMode() {
    if (_busy) return;
    setState(() {
      _phoneMode = !_phoneMode;
      _otpSent = false;
      _otp.clear();
      _message = null;
    });
  }

  Future<void> _sendPasswordReset() async {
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
      await Supabase.instance.client.auth.resetPasswordForEmail(
        email,
        redirectTo: 'ge.moonride.passenger://login-callback/',
      );
      if (mounted) {
        setState(() => _message =
            'პაროლის აღდგენის ინსტრუქცია გაიგზავნა ელფოსტაზე.');
      }
    } on AuthException catch (_) {
      if (mounted) setState(() => _message = 'მოქმედება ვერ შესრულდა. გადაამოწმე მონაცემები და სცადე თავიდან.');
    } catch (_) {
      if (mounted) {
        setState(() => _message =
            'პაროლის აღდგენა ვერ შესრულდა. სცადე მოგვიანებით.');
      }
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
      if (AppConfig.googleServerClientId.isEmpty) {
        throw const AuthException('Google-ით შესვლა დროებით მიუწვდომელია. გამოიყენე ტელეფონის ნომრით შესვლა.');
      }
      final googleSignIn = GoogleSignIn(
        serverClientId: AppConfig.googleServerClientId,
        scopes: const ['email'],
      );
      final googleUser = await googleSignIn.signIn();
      if (googleUser == null) return;
      final googleAuth = await googleUser.authentication;
      final idToken = googleAuth.idToken;
      final accessToken = googleAuth.accessToken;
      if (idToken == null || accessToken == null) {
        throw const AuthException('Google ავტორიზაციის ტოკენები ვერ მივიღეთ.');
      }
      await Supabase.instance.client.auth.signInWithIdToken(
        provider: OAuthProvider.google,
        idToken: idToken,
        accessToken: accessToken,
      );
    } on AuthException catch (_) {
      if (mounted) setState(() => _message = 'მოქმედება ვერ შესრულდა. გადაამოწმე მონაცემები და სცადე თავიდან.');
    } catch (_) {
      if (mounted) setState(() => _message = 'Google-ით შესვლა ვერ შესრულდა. სცადე მოგვიანებით.');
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
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const SizedBox(height: 24),
                  const Center(child: BrandMark(size: 82)),
                  const SizedBox(height: 12),
                  const Text(
                    'MoonrideGo',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: _silver,
                      fontWeight: FontWeight.w900,
                      fontSize: 28,
                      letterSpacing: 2,
                    ),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'მგზავრის აპლიკაცია',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: MoonrideColors.muted),
                  ),
                  const SizedBox(height: 34),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Form(
                        key: _formKey,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              _register ? 'ანგარიშის შექმნა' : 'შესვლა',
                              style: const TextStyle(
                                fontSize: 21,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(height: 18),
                            if (_register) ...[
                              TextFormField(
                                controller: _name,
                                decoration: const InputDecoration(
                                  labelText: 'სახელი და გვარი',
                                  prefixIcon: Icon(Icons.person_outline),
                                ),
                                validator: (value) =>
                                    (value == null || value.trim().length < 2)
                                        ? 'შეიყვანე სახელი და გვარი'
                                        : null,
                              ),
                              const SizedBox(height: 12),
                            ],
                            if (_phoneMode) ...[
                              TextFormField(
                                controller: _phone,
                                keyboardType: TextInputType.phone,
                                decoration: const InputDecoration(labelText: 'ტელეფონის ნომერი (+995...)', prefixIcon: Icon(Icons.phone_outlined)),
                              ),
                              if (_otpSent) ...[
                                const SizedBox(height: 12),
                                TextFormField(
                                  controller: _otp,
                                  keyboardType: TextInputType.number,
                                  maxLength: 6,
                                  decoration: const InputDecoration(labelText: 'SMS კოდი', prefixIcon: Icon(Icons.sms_outlined), counterText: ''),
                                ),
                                Align(
                                  alignment: Alignment.centerRight,
                                  child: TextButton(
                                    onPressed: _busy ? null : () => setState(() { _otpSent = false; _otp.clear(); _message = 'მოითხოვე ახალი SMS კოდი.'; }),
                                    child: const Text('ნომრის შეცვლა / ახალი კოდის მოთხოვნა'),
                                  ),
                                ),
                              ],
                            ] else ...[
                              TextFormField(
                                controller: _email,
                                keyboardType: TextInputType.emailAddress,
                                decoration: const InputDecoration(labelText: 'ელფოსტა', prefixIcon: Icon(Icons.email_outlined)),
                                validator: (value) => (value == null || !value.contains('@')) ? 'შეიყვანე სწორი ელფოსტა' : null,
                              ),
                              const SizedBox(height: 12),
                              TextFormField(
                                controller: _password,
                                obscureText: true,
                                decoration: const InputDecoration(labelText: 'პაროლი', prefixIcon: Icon(Icons.lock_outline)),
                                validator: (value) => (value == null || value.length < 8) ? 'პაროლი უნდა შეიცავდეს მინიმუმ 8 სიმბოლოს' : null,
                              ),
                              if (!_register) ...[
                                Align(
                                  alignment: Alignment.centerRight,
                                  child: TextButton(onPressed: _busy ? null : _sendPasswordReset, child: const Text('პაროლის აღდგენა')),
                                ),
                              ],
                            ],
                            if (_message != null) ...[
                              const SizedBox(height: 12),
                              Text(
                                _message!,
                                style: const TextStyle(color: _yellow),
                              ),
                            ],
                            const SizedBox(height: 18),
                            FilledButton(
                              onPressed: _busy ? null : _submit,
                              style: FilledButton.styleFrom(
                                backgroundColor: _yellow,
                                foregroundColor: _navy,
                                padding: const EdgeInsets.symmetric(vertical: 15),
                              ),
                              child: _busy
                                  ? const SizedBox(
                                      height: 20,
                                      width: 20,
                                      child: CircularProgressIndicator(strokeWidth: 2),
                                    )
                                  : Text(_phoneMode ? (_otpSent ? 'კოდის დადასტურება' : 'SMS კოდის გაგზავნა') : (_register ? 'რეგისტრაცია' : 'შესვლა')),
                            ),
                            const SizedBox(height: 8),
                            if (!_phoneMode) OutlinedButton.icon(
                              onPressed: _busy ? null : _signInWithGoogle,
                              icon: const Icon(Icons.g_mobiledata, size: 28),
                              label: const Text('Google ანგარიშით შესვლა'),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: _silver,
                                side: BorderSide(color: MoonrideColors.ice.withValues(alpha: 0.18)),
                                padding: const EdgeInsets.symmetric(vertical: 13),
                              ),
                            ),
                            TextButton(
                              onPressed: _busy ? null : _togglePhoneMode,
                              child: Text(_phoneMode
                                  ? 'ელფოსტით შესვლა / რეგისტრაცია'
                                  : 'ტელეფონის ნომრით შესვლა'),
                            ),
                            TextButton(
                              onPressed: _busy
                                  ? null
                                  : () => setState(() {
                                        _register = !_register;
                                        _otpSent = false;
                                        _otp.clear();
                                        _message = null;
                                      }),
                              child: Text(
                                _register
                                    ? 'უკვე გაქვს ანგარიში? შესვლა'
                                    : 'არ გაქვს ანგარიში? რეგისტრაცია',
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  const Text(
                    'ანგარიშის უფლებები და მონაცემები დაცულად მოწმდება. '
                    'აპლიკაციაში არ ინახება ადმინისტრატორის საიდუმლო გასაღებები.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: MoonrideColors.muted, fontSize: 11),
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

class PassengerHome extends StatefulWidget {
  const PassengerHome({super.key, required this.userId});

  final String userId;

  @override
  State<PassengerHome> createState() => _PassengerHomeState();
}

class _PassengerHomeState extends State<PassengerHome> {
  int _tab = 0;
  bool _loadingLocation = false;
  bool _loadingTariffs = false;
  String _fullName = 'მგზავრი';
  String _role = 'passenger';
  String _cityName = '';
  String _currency = 'GEL';
  String _locationMessage = 'მდებარეობის დასადგენად ჩართე GPS.';
  String _tariffMessage = '';
  Position? _position;
  DateTime? _scheduledAt;
  List<_Tariff> _tariffs = [];
  String? _cityId;
  final _pickupController = TextEditingController();
  final _destinationController = TextEditingController();
  final _stopController = TextEditingController();
  List<_PlaceResult> _pickupResults = [];
  bool _searchingPickup = false;
  String? _pickupError;
  bool _searchingDestination = false;
  bool _addingStop = false;
  bool _searchingStop = false;
  bool _requestingQuote = false;
  bool _selectingCategory = false;
  String? _destinationError;
  String? _stopError;
  String? _quoteMessage;
  _PlaceResult? _destination;
  List<_PlaceResult> _destinationResults = [];
  List<_PlaceResult> _stopResults = [];
  List<_PlaceResult> _selectedStops = [];
  List<_QuoteFare> _quoteOptions = [];
  String? _quoteId;
  String? _selectedCategoryCode;
  double? _quoteDistanceKm;
  double? _quoteDurationMinutes;
  List<List<LatLng>> _routeLines = [];
  _PlaceResult? _pickupPlace;
  String _mapSelectionMode = 'dropoff';
  bool _resolvingMapPoint = false;
  bool _bookingEnabled = false;
  bool _cashPaymentEnabled = false;
  bool _walletPaymentEnabled = false;
  bool _tbcPaymentEnabled = false;
  bool _bogPaymentEnabled = false;
  int _availableDriversCount = 0;
  bool _bookingInProgress = false;
  double _walletBalance = 0;
  String _walletCurrency = 'GEL';
  List<Map<String, dynamic>> _walletTransactions = [];
  int _completedRideCount = 0;
  bool _loadingWallet = false;
  final _voucherController = TextEditingController();
  String _profileEmail = '';
  String _accountStatus = 'active';
  bool _savingProfile = false;
  String? _profileMessage;
  final _profileNameController = TextEditingController();
  final _profilePhoneController = TextEditingController();
  late final Stream<List<Map<String, dynamic>>> _ridesStream;
  Timer? _driverLocationTimer;
  bool _loadingDriverLocation = false;
  String? _driverRideId;
  LatLng? _driverPosition;
  String? _driverName;
  String? _driverPlate;
  DateTime? _driverLocationUpdatedAt;

  @override
  void dispose() {
    _driverLocationTimer?.cancel();
    _pickupController.dispose();
    _destinationController.dispose();
    _stopController.dispose();
    _profileNameController.dispose();
    _profilePhoneController.dispose();
    _voucherController.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _ridesStream = Supabase.instance.client
        .from('go_rides')
        .stream(primaryKey: ['id'])
        .eq('passenger_id', widget.userId)
        .order('created_at', ascending: false)
        .limit(25);
    _loadProfile();
    _driverLocationTimer = Timer.periodic(const Duration(seconds: 10), (_) => _refreshDriverLocation());
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) { _getLocation(); _refreshDriverLocation(); }
    });
  }

  Future<void> _refreshDriverLocation() async {
    if (_loadingDriverLocation) return;
    _loadingDriverLocation = true;
    try {
      final client = Supabase.instance.client;
      final ride = await client.from('go_rides').select('id,status,driver_user_id')
          .eq('passenger_id', widget.userId)
          .inFilter('status', const ['dispatching', 'accepted', 'driver_arriving', 'arrived', 'in_progress'])
          .order('requested_at', ascending: false).limit(1).maybeSingle();
      if (ride == null) {
        if (mounted && _driverRideId != null) setState(() {
          _driverRideId = null; _driverPosition = null; _driverName = null;
          _driverPlate = null; _driverLocationUpdatedAt = null;
        });
        return;
      }
      final rideId = ride['id'].toString();
      if (ride['status'] == 'dispatching' && ride['driver_user_id'] == null) {
        await client.rpc('go_dispatch_ride_expand_search', params: {'p_ride_id': rideId});
        if (mounted && _driverRideId != null) setState(() {
          _driverRideId = null; _driverPosition = null; _driverName = null;
          _driverPlate = null; _driverLocationUpdatedAt = null;
        });
        return;
      }
      if (ride['driver_user_id'] == null) return;
      final raw = await client.rpc('go_get_ride_driver_live_location', params: {'p_ride_id': rideId});
      final data = raw is Map ? Map<String, dynamic>.from(raw) : <String, dynamic>{};
      final latitude = (data['latitude'] as num?)?.toDouble();
      final longitude = (data['longitude'] as num?)?.toDouble();
      final fresh = data['is_fresh'] == true;
      final updatedAt = DateTime.tryParse((data['updated_at'] ?? '').toString());
      if (!mounted) return;
      setState(() {
        _driverRideId = rideId;
        _driverPosition = fresh && latitude != null && longitude != null ? LatLng(latitude, longitude) : null;
        _driverName = data['driver_name']?.toString();
        _driverPlate = data['vehicle_plate']?.toString();
        _driverLocationUpdatedAt = updatedAt;
      });
    } catch (_) {
      // The server-side cron worker continues dispatch retries if the passenger app is backgrounded.
    } finally {
      _loadingDriverLocation = false;
    }
  }

  Future<void> _loadProfile() async {
    try {
      final row = await Supabase.instance.client
          .from('profiles')
          .select('full_name,role,email,phone,account_status')
          .eq('id', widget.userId)
          .maybeSingle();

      if (!mounted) return;
      if (row == null) {
        setState(() => _tariffMessage = 'ანგარიშის პროფილი ჯერ არ მოიძებნა.');
        return;
      }

      final role = (row['role'] ?? '').toString();
      if (role != 'passenger') {
        await Supabase.instance.client.auth.signOut();
        if (mounted) {
          setState(() => _tariffMessage =
              'ეს ანგარიში მგზავრის აპლიკაციისთვის არ არის განკუთვნილი.');
        }
        return;
      }

      final fullName = (row['full_name'] ?? '').toString().trim();
      final phone = (row['phone'] ?? '').toString().trim();
      setState(() {
        _role = role;
        _fullName = fullName.isEmpty ? 'მგზავრი' : fullName.split(RegExp(r'\s+')).first;
        _profileNameController.text = fullName;
        _profilePhoneController.text = phone;
        _profileEmail = (row['email'] ?? Supabase.instance.client.auth.currentUser?.email ?? '').toString();
        _accountStatus = (row['account_status'] ?? 'active').toString();
      });
      await _loadWalletSummary();
    } catch (_) {
      if (mounted) {
        setState(() => _tariffMessage = 'პროფილის ჩატვირთვა ვერ მოხერხდა.');
      }
    }
  }

  String get _loyaltyProgressLabel {
    final remaining = 10 - (_completedRideCount % 10);
    return remaining == 1
        ? 'შემდეგი მგზავრობა იქნება მე-10 — 25% ფასდაკლება'
        : '25% ფასდაკლებამდე დარჩა $remaining მგზავრობა';
  }

  Future<void> _loadWalletSummary({String? currencyCode}) async {
    if (_loadingWallet) return;
    setState(() => _loadingWallet = true);
    try {
      final currency = currencyCode ?? _currency;
      final client = Supabase.instance.client;
      final results = await Future.wait([
        client.from('go_wallet_accounts').select('balance,currency_code')
            .eq('user_id', widget.userId).eq('currency_code', currency).maybeSingle(),
        client.from('go_wallet_transactions').select('direction,transaction_type,amount,currency_code,note,created_at')
            .eq('user_id', widget.userId).order('created_at', ascending: false).limit(5),
        client.rpc('go_get_my_loyalty_progress'),
      ]);
      if (!mounted) return;
      final balance = results[0] as Map<String, dynamic>?;
      final loyalty = results[2] is Map
          ? Map<String, dynamic>.from(results[2] as Map)
          : <String, dynamic>{};
      setState(() {
        _walletCurrency = currency;
        _walletBalance = (balance?['balance'] as num?)?.toDouble() ?? 0;
        _walletTransactions = (results[1] as List<dynamic>? ?? const [])
            .whereType<Map<String, dynamic>>().toList();
        _completedRideCount =
            (loyalty['completed_rides'] as num?)?.toInt() ?? 0;
      });
    } catch (_) {
      // Wallet panel is optional; booking is guarded by the server.
    } finally {
      if (mounted) setState(() => _loadingWallet = false);
    }
  }

  Future<void> _getLocation() async {
    setState(() {
      _loadingLocation = true;
      _locationMessage = 'მდებარეობა განისაზღვრება...';
      _tariffMessage = '';
    });

    try {
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        throw Exception('GPS-ზე წვდომა არ არის ნებადართული.');
      }

      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        throw Exception('ტელეფონში ჩართე Location/GPS.');
      }

      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 20),
        ),
      );

      if (!mounted) return;
      setState(() {
        _position = position;
        if (_pickupPlace == null && _pickupController.text.trim().isEmpty) {
          _pickupController.text = 'ჩემი მდებარეობა';
        }
        _locationMessage =
            'მდებარეობა განისაზღვრა.';
      });
      await _loadTariffs(position);
    } catch (_) {
      if (mounted) {
        setState(() => _locationMessage =
            'მდებარეობის დადგენა ვერ მოხერხდა. შეამოწმე GPS და ნებართვა.');
      }
    } finally {
      if (mounted) setState(() => _loadingLocation = false);
    }
  }

  double _distanceKm(double lat1, double lon1, double lat2, double lon2) {
    const radius = 6371.0;
    double radians(double value) => value * math.pi / 180;
    final dLat = radians(lat2 - lat1);
    final dLon = radians(lon2 - lon1);
    final a = math.pow(math.sin(dLat / 2), 2) +
        math.cos(radians(lat1)) *
            math.cos(radians(lat2)) *
            math.pow(math.sin(dLon / 2), 2);
    return radius * 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
  }

  Future<void> _loadTariffs(Position position) async {
    setState(() {
      _loadingTariffs = true;
      _tariffMessage = '';
      _tariffs = [];
    });

    try {
      final client = Supabase.instance.client;
      final cities = await client
          .from('cities')
          .select('id,name,latitude,longitude,is_active,service_enabled')
          .eq('is_active', true)
          .eq('service_enabled', true);

      final matchingCities = cities.where((city) {
        return city['latitude'] != null && city['longitude'] != null;
      }).map((city) {
        final distance = _distanceKm(
          position.latitude,
          position.longitude,
          (city['latitude'] as num).toDouble(),
          (city['longitude'] as num).toDouble(),
        );
        return {'city': city, 'distance': distance};
      }).toList()
        ..sort((a, b) =>
            (a['distance'] as double).compareTo(b['distance'] as double));

      if (matchingCities.isEmpty ||
          (matchingCities.first['distance'] as double) > 60) {
        throw Exception('MoonrideGo ჯერ არ მუშაობს ამ მდებარეობაზე.');
      }

      final city = matchingCities.first['city'] as Map<String, dynamic>;
      final cityId = city['id'].toString();
      final plans = await client
          .from('go_tariff_plans')
          .select('id,currency_code,effective_from,effective_until')
          .eq('city_id', cityId)
          .eq('scope_type', 'city')
          .eq('is_active', true)
          .order('effective_from', ascending: false)
          .limit(10);

      final now = DateTime.now().toUtc();
      Map<String, dynamic>? plan;
      for (final candidate in plans) {
        final from = DateTime.parse(candidate['effective_from'].toString()).toUtc();
        final until = candidate['effective_until'] == null
            ? null
            : DateTime.parse(candidate['effective_until'].toString()).toUtc();
        if (!from.isAfter(now) && (until == null || until.isAfter(now))) {
          plan = candidate;
          break;
        }
      }
      if (plan == null) {
        throw Exception('ამ ქალაქისთვის მოქმედი GO ტარიფი ვერ მოიძებნა.');
      }

      final rateRows = await client
          .from('go_tariff_category_rates')
          .select('category_id,rate_per_km')
          .eq('tariff_plan_id', plan['id'].toString());

      final categoryIds = rateRows
          .map((row) => row['category_id'].toString())
          .toSet()
          .toList();
      if (categoryIds.isEmpty) {
        throw Exception('ამ ტარიფზე კატეგორიები ჯერ არ არის დამატებული.');
      }

      final categoryRows = await client
          .from('vehicle_categories')
          .select('id,code,name,is_active')
          .inFilter('id', categoryIds)
          .eq('is_active', true);

      final ratesById = <String, double>{};
      for (final row in rateRows) {
        ratesById[row['category_id'].toString()] =
            (row['rate_per_km'] as num).toDouble();
      }

      const display = <String, ({String title, int seats, int order})>{
        'ECONOM_GO': (title: 'ECONOM', seats: 4, order: 0),
        'ECONOM_PLUS_GO': (title: 'ECONOM+', seats: 4, order: 1),
        'COMFORT_GO': (title: 'COMFORT', seats: 4, order: 2),
        'COMFORT_PLUS_GO': (title: 'COMFORT+', seats: 4, order: 3),
        'XL_GO': (title: 'XL', seats: 6, order: 4),
        'PREMIUM_GO': (title: 'PREMIUM', seats: 4, order: 5),
      };

      final loaded = <_Tariff>[];
      for (final row in categoryRows) {
        final code = row['code'].toString();
        final metadata = display[code];
        final rate = ratesById[row['id'].toString()];
        if (metadata == null || rate == null) continue;
        loaded.add(_Tariff(
          code: code,
          title: metadata.title,
          seats: metadata.seats,
          rate: rate,
          order: metadata.order,
        ));
      }
      loaded.sort((a, b) => a.order.compareTo(b.order));

      if (!mounted) return;
      setState(() {
        _cityId = cityId;
        _cityName = city['name'].toString();
        _currency = (plan!['currency_code'] ?? 'GEL').toString();
        _tariffs = loaded;
        _tariffMessage = loaded.isEmpty ? 'აქტიური კატეგორიები არ მოიძებნა.' : '';
      });
      await _loadWalletSummary(currencyCode: _currency);
    } catch (_) {
      if (mounted) {
        setState(() => _tariffMessage = 'ტარიფები დროებით მიუწვდომელია. სცადე მოგვიანებით.');
      }
    } finally {
      if (mounted) setState(() => _loadingTariffs = false);
    }
  }

  // Place lookup is provider-neutral at the app boundary; the server owns provider selection.
  Future<List<_PlaceResult>> _searchPlaces(String query) async {
    final response = await Supabase.instance.client.functions.invoke(
      'quote-route',
      body: {
        'action': 'geocode',
        'query': query,
        if (_position != null) 'latitude': _position!.latitude,
        if (_position != null) 'longitude': _position!.longitude,
      },
    );
    if (response.status < 200 || response.status >= 300 || response.data is! Map) {
      throw Exception('მისამართის ძებნა ვერ შესრულდა.');
    }
    final data = Map<String, dynamic>.from(response.data as Map);
    final rawPlaces = data['places'] as List<dynamic>? ?? [];
    return rawPlaces.whereType<Map>().map((raw) {
      final item = Map<String, dynamic>.from(raw);
      final latitude = item['latitude'];
      final longitude = item['longitude'];
      if (latitude is! num || longitude is! num) return null;
      final title = (item['title'] ?? item['address'] ?? query).toString();
      final address = (item['address'] ?? title).toString();
      return _PlaceResult(
        title: title,
        address: address,
        latitude: latitude.toDouble(),
        longitude: longitude.toDouble(),
      );
    }).whereType<_PlaceResult>().take(6).toList();
  }

  Future<void> _searchPickup() async {
    final query = _pickupController.text.trim();
    if (query.length < 3) {
      setState(() => _pickupError = 'შეიყვანე მინიმუმ 3 სიმბოლო.');
      return;
    }
    setState(() {
      _searchingPickup = true;
      _pickupError = null;
      _pickupResults = [];
      _mapSelectionMode = 'pickup';
    });
    try {
      final places = await _searchPlaces(query);
      if (!mounted) return;
      setState(() {
        _pickupResults = places;
        if (places.isEmpty) _pickupError = 'მისამართი ვერ მოიძებნა.';
      });
    } catch (_) {
      if (mounted) {
        setState(() => _pickupError = 'მისამართის ძებნა ვერ შესრულდა. სცადე ხელახლა.');
      }
    } finally {
      if (mounted) setState(() => _searchingPickup = false);
    }
  }

  Future<void> _choosePickup(_PlaceResult place) async {
    setState(() {
      _pickupPlace = place;
      _pickupController.text = place.title;
      _pickupResults = [];
      _pickupError = null;
      _quoteId = null;
      _quoteOptions = [];
      _routeLines = [];
      _selectedCategoryCode = null;
      _quoteMessage = null;
      _mapSelectionMode = 'dropoff';
    });
    if (_destination != null && _cityId != null) await _requestFareQuote();
  }

  Future<void> _searchDestination() async {
    final query = _destinationController.text.trim();
    if (query.length < 3) {
      setState(() => _destinationError = 'შეიყვანე მინიმუმ 3 სიმბოლო.');
      return;
    }
    setState(() {
      _searchingDestination = true;
      _destinationError = null;
      _destinationResults = [];
    });
    try {
      final places = await _searchPlaces(query);
      if (!mounted) return;
      setState(() {
        _destinationResults = places;
        if (places.isEmpty) {
          _destinationError = 'მისამართი ვერ მოიძებნა. შეცვალე საძიებო ტექსტი.';
        }
      });
    } catch (_) {
      if (mounted) {
        setState(() => _destinationError = 'მისამართის ძებნა ვერ შესრულდა. სცადე ხელახლა.');
      }
    } finally {
      if (mounted) setState(() => _searchingDestination = false);
    }
  }

  Future<void> _searchIntermediateStop() async {
    final query = _stopController.text.trim();
    if (query.length < 3) {
      setState(() => _stopError = 'შეიყვანე მინიმუმ 3 სიმბოლო.');
      return;
    }
    setState(() {
      _searchingStop = true;
      _stopError = null;
      _stopResults = [];
    });
    try {
      final places = await _searchPlaces(query);
      if (!mounted) return;
      setState(() {
        _stopResults = places;
        if (places.isEmpty) _stopError = 'გაჩერება ვერ მოიძებნა.';
      });
    } catch (_) {
      if (mounted) {
        setState(() => _stopError = 'გაჩერების ძებნა ვერ შესრულდა. სცადე ხელახლა.');
      }
    } finally {
      if (mounted) setState(() => _searchingStop = false);
    }
  }

  Future<void> _chooseIntermediateStop(_PlaceResult place) async {
    setState(() {
      _selectedStops = [..._selectedStops, place];
      _stopController.clear();
      _stopResults = [];
      _stopError = null;
      _addingStop = false;
      _quoteOptions = [];
      _quoteId = null;
      _quoteDistanceKm = null;
      _quoteDurationMinutes = null;
      _routeLines = [];
      _selectedCategoryCode = null;
      _quoteMessage = null;
    });
    if (_destination != null && _position != null && _cityId != null) {
      await _requestFareQuote();
    }
  }

  Future<void> _removeIntermediateStop(int index) async {
    setState(() {
      _selectedStops.removeAt(index);
      _quoteOptions = [];
      _quoteId = null;
      _quoteDistanceKm = null;
      _quoteDurationMinutes = null;
      _routeLines = [];
      _selectedCategoryCode = null;
      _quoteMessage = null;
    });
    if (_destination != null && _position != null && _cityId != null) {
      await _requestFareQuote();
    }
  }

  Future<void> _chooseDestination(_PlaceResult place) async {
    setState(() {
      _destination = place;
      _destinationController.text = place.title;
      _destinationResults = [];
      _destinationError = null;
      _quoteDistanceKm = null;
      _quoteDurationMinutes = null;
      _quoteId = null;
      _quoteOptions = [];
      _routeLines = [];
      _selectedCategoryCode = null;
      _quoteMessage = null;
    });
    if ((_position != null || _pickupPlace != null) && _cityId != null) await _requestFareQuote();
  }

  Future<void> _swapRouteDirection() async {
    if (_destination == null || (_pickupPlace == null && _position == null)) return;
    final previousPickup = _pickupPlace ??
        _PlaceResult(
          title: 'ჩემი GPS მდებარეობა',
          address: 'ჩემი მდებარეობა',
          latitude: _position!.latitude,
          longitude: _position!.longitude,
        );
    final previousDestination = _destination!;
    setState(() {
      _pickupPlace = previousDestination;
      _destination = previousPickup;
      _pickupController.text = previousDestination.title;
      _destinationController.text = previousPickup.title;
      _selectedStops = _selectedStops.reversed.toList();
      _quoteId = null;
      _quoteOptions = [];
      _routeLines = [];
      _selectedCategoryCode = null;
      _quoteMessage = null;
    });
    await _requestFareQuote();
  }

  Future<void> _chooseMapPoint(LatLng point) async {
    setState(() {
      _resolvingMapPoint = true;
      _quoteMessage = null;
    });
    try {
      final response = await Supabase.instance.client.functions.invoke(
        'quote-route',
        body: {
          'action': 'reverse_geocode',
          'latitude': point.latitude,
          'longitude': point.longitude,
        },
      );
      var address = 'რუკაზე არჩეული წერტილი';
      if (response.status >= 200 && response.status < 300 && response.data is Map) {
        final data = Map<String, dynamic>.from(response.data as Map);
        final places = data['places'] as List<dynamic>? ?? [];
        if (places.isNotEmpty && places.first is Map) {
          final first = Map<String, dynamic>.from(places.first as Map);
          address = (first['address'] ?? first['title'] ?? address).toString();
        }
      }
      final place = _PlaceResult(
        title: address,
        address: address,
        latitude: point.latitude,
        longitude: point.longitude,
      );
      if (!mounted) return;
      if (_mapSelectionMode == 'pickup') {
        setState(() {
          _pickupPlace = place;
          _pickupController.text = place.title;
          _mapSelectionMode = 'dropoff';
          _quoteId = null;
          _quoteOptions = [];
          _routeLines = [];
          _selectedCategoryCode = null;
          _quoteMessage = 'აყვანის ადგილი რუკაზე განისაზღვრა.';
        });
        if (_destination != null && _cityId != null) await _requestFareQuote();
      } else {
        await _chooseDestination(place);
      }
    } catch (_) {
      if (mounted) {
        setState(() => _quoteMessage = 'რუკაზე მონიშნული მისამართის დამუშავება ვერ მოხერხდა.');
      }
    } finally {
      if (mounted) setState(() => _resolvingMapPoint = false);
    }
  }

  Future<void> _requestFareQuote() async {
    if (_position == null && _pickupPlace == null) {
      setState(() => _quoteMessage = 'ჯერ დაადგინე აყვანის ადგილი GPS-ით ან მონიშნე რუკაზე.');
      return;
    }
    if (_cityId == null) {
      setState(() => _quoteMessage = 'მომსახურების ქალაქი ვერ განისაზღვრა.');
      return;
    }
    if (_destination == null) {
      setState(() => _quoteMessage = 'ჯერ მოძებნე და აირჩიე დანიშნულების ადგილი.');
      return;
    }
    setState(() {
      _requestingQuote = true;
      _quoteMessage = null;
      _quoteOptions = [];
      _quoteId = null;
      _selectedCategoryCode = null;
      _routeLines = [];
    });

    final pickupLatitude = _pickupPlace?.latitude ?? _position!.latitude;
    final pickupLongitude = _pickupPlace?.longitude ?? _position!.longitude;
    final pickupAddress = _pickupPlace?.address ??
        'ჩემი მდებარეობა';

    try {
      final response = await Supabase.instance.client.functions.invoke(
        'quote-route',
        body: {
          'cityId': _cityId,
          'points': [
            {
              'point_type': 'pickup',
              'latitude': pickupLatitude,
              'longitude': pickupLongitude,
              'address': pickupAddress,
            },
            ..._selectedStops.map((stop) => <String, dynamic>{
              'point_type': 'stop',
              'latitude': stop.latitude,
              'longitude': stop.longitude,
              'address': stop.address,
            }),
            {
              'point_type': 'dropoff',
              'latitude': _destination!.latitude,
              'longitude': _destination!.longitude,
              'address': _destination!.address,
            },
          ],
        },
      );

      final payload = response.data;
      if (response.status < 200 || response.status >= 300 || payload is! Map) {
        throw Exception('მარშრუტის სერვერმა ვერ დააბრუნა ფასის შეთავაზება.');
      }
      final data = Map<String, dynamic>.from(payload);
      final rawOptions = data['options'] as List<dynamic>? ?? [];
      final fares = <_QuoteFare>[];
      for (final raw in rawOptions) {
        if (raw is! Map) continue;
        final option = Map<String, dynamic>.from(raw);
        final categoryCode = (option['category_code'] ?? '').toString();
        if (categoryCode == 'MINIVAN_GO' || categoryCode == 'GROUP_RIDE_GO') continue;
        final total = option['total_fare'];
        if (total is! num) continue;
        fares.add(_QuoteFare(
          categoryCode: categoryCode,
          ratePerKm: (option['rate_per_km'] as num?)?.toDouble() ?? 0,
          totalFare: total.toDouble(),
          currency: (option['currency_code'] ?? _currency).toString(),
        ));
      }
      if (fares.isEmpty || data['quoteId'] == null) {
        throw Exception('მოქმედი GO ტარიფით შეთავაზება ვერ გამოითვალა.');
      }
      fares.sort((a, b) => a.totalFare.compareTo(b.totalFare));
      final rawSegments = data['routeGeometry'] as List<dynamic>? ?? [];
      final routeLines = rawSegments.whereType<Map>().map((segment) {
        final geometry = segment['coordinates'] as List<dynamic>? ?? [];
        return geometry.whereType<List>().where((pair) => pair.length >= 2).map((pair) {
          return LatLng((pair[1] as num).toDouble(), (pair[0] as num).toDouble());
        }).toList();
      }).where((points) => points.length >= 2).toList();
      final paymentMethods = data['paymentMethods'] is Map
          ? Map<String, dynamic>.from(data['paymentMethods'] as Map)
          : <String, dynamic>{};
      if (!mounted) return;
      setState(() {
        _quoteId = data['quoteId'].toString();
        _quoteDistanceKm = (data['distanceKm'] as num?)?.toDouble();
        _quoteDurationMinutes = (data['durationMinutes'] as num?)?.toDouble();
        _quoteOptions = fares;
        _routeLines = routeLines;
        _bookingEnabled = data['bookingEnabled'] == true;
        _cashPaymentEnabled = paymentMethods['cash'] == true && data['cashPaymentEnabled'] == true;
        _walletPaymentEnabled = paymentMethods['wallet'] == true;
        _tbcPaymentEnabled = paymentMethods['tbc'] == true;
        _bogPaymentEnabled = paymentMethods['bog'] == true;
        _availableDriversCount = (data['availableDriversCount'] as num?)?.toInt() ?? 0;
        _quoteMessage = 'მარშრუტი გამოთვლილია. შეთავაზება 5 წუთის განმავლობაში მოქმედებს.';
      });
    } catch (_) {
      if (mounted) {
        setState(() => _quoteMessage = 'მარშრუტის ფასი ვერ გამოითვალა. გადაამოწმე მისამართები და სცადე თავიდან.');
      }
    } finally {
      if (mounted) setState(() => _requestingQuote = false);
    }
  }

  Future<void> _selectQuoteCategory(_QuoteFare fare) async {
    final quoteId = _quoteId;
    if (quoteId == null) return;
    setState(() {
      _selectingCategory = true;
      _quoteMessage = null;
    });
    try {
      final response = await Supabase.instance.client.functions.invoke(
        'quote-route',
        body: {
          'action': 'select_category',
          'quoteId': quoteId,
          'categoryCode': fare.categoryCode,
        },
      );
      final payload = response.data;
      if (response.status < 200 || response.status >= 300 || payload is! Map) {
        throw Exception('არჩეული კატეგორიის შენახვა ვერ მოხერხდა.');
      }
      if (!mounted) return;
      setState(() {
        _selectedCategoryCode = fare.categoryCode;
        _quoteMessage = 'არჩეულია ${fare.categoryCode.replaceAll('_GO', '').replaceAll('_', ' ')} — ${fare.totalFare.toStringAsFixed(2)} ${fare.currency}.';
      });
      await _showPaymentOptions(fare);
    } catch (_) {
      if (mounted) {
        setState(() => _quoteMessage = 'არჩეული კატეგორიის შენახვა ვერ მოხერხდა. სცადე თავიდან.');
      }
    } finally {
      if (mounted) setState(() => _selectingCategory = false);
    }
  }


  Future<void> _showPaymentOptions(_QuoteFare fare) async {
    final canDispatch = _bookingEnabled && _availableDriversCount > 0;
    final cashEnabled = canDispatch && _cashPaymentEnabled;
    final walletEnabled = canDispatch && _walletPaymentEnabled;
    await _loadWalletSummary(currencyCode: fare.currency);
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: EdgeInsets.fromLTRB(18, 18, 18, MediaQuery.of(sheetContext).viewInsets.bottom + 20),
          child: SingleChildScrollView(child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text('გადახდის მეთოდი', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w900)),
              const SizedBox(height: 6),
              Text(
                '${fare.categoryCode.replaceAll("_GO", "").replaceAll("_", " ")} · ${fare.totalFare.toStringAsFixed(2)} ${fare.currency}',
                style: const TextStyle(color: _yellow, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _voucherController,
                textCapitalization: TextCapitalization.characters,
                decoration: const InputDecoration(
                  labelText: 'Promo Code / ვაუჩერი',
                  prefixIcon: Icon(Icons.local_offer_outlined),
                  helperText: 'ვაუჩერი გამოიყენება მხოლოდ ერთხელ თითო მგზავრზე.',
                ),
              ),
              const SizedBox(height: 8),
              ListTile(
                enabled: cashEnabled,
                leading: const Icon(Icons.payments_outlined, color: _yellow),
                title: const Text('ნაღდი ფული'),
                subtitle: Text(cashEnabled ? 'მძღოლთან ნაღდი ანგარიშსწორება' : 'ჯერ არ არის გააქტიურებული'),
                onTap: cashEnabled ? () {
                  Navigator.of(sheetContext).pop();
                  _createRide(fare, 'cash');
                } : null,
              ),
              ListTile(
                enabled: walletEnabled,
                leading: const Icon(Icons.account_balance_wallet_outlined, color: _yellow),
                title: const Text('MOONRIDE Wallet'),
                subtitle: Text(walletEnabled
                    ? 'ბალანსი: $_walletBalance $_walletCurrency'
                    : 'Wallet გადახდა გამორთულია ან მძღოლი არ არის ხელმისაწვდომი'),
                onTap: walletEnabled ? () {
                  Navigator.of(sheetContext).pop();
                  _createRide(fare, 'wallet');
                } : null,
              ),
              ListTile(
                enabled: canDispatch && _tbcPaymentEnabled,
                leading: const Icon(Icons.credit_card, color: _yellow),
                title: const Text('TBC • ონლაინ გადახდა'),
                subtitle: Text(_tbcPaymentEnabled
                    ? 'უსაფრთხო ონლაინ გადახდა'
                    : 'TBC ონლაინ გადახდა ჯერ არ არის გააქტიურებული'),
                onTap: canDispatch && _tbcPaymentEnabled ? () {
                  Navigator.of(sheetContext).pop();
                  _createRide(fare, 'tbc_card');
                } : null,
              ),
              ListTile(
                enabled: canDispatch && _bogPaymentEnabled,
                leading: const Icon(Icons.account_balance, color: _yellow),
                title: const Text('BOG • ონლაინ გადახდა'),
                subtitle: Text(_bogPaymentEnabled
                    ? 'უსაფრთხო ონლაინ საბარათე გადახდა'
                    : 'BOG ონლაინ გადახდა ჯერ არ არის გააქტიურებული'),
                onTap: canDispatch && _bogPaymentEnabled ? () {
                  Navigator.of(sheetContext).pop();
                  _createRide(fare, 'bog_card');
                } : null,
              ),
              const Divider(height: 20),
              Text(
                !canDispatch
                    ? 'შეკვეთა ვერ გაიგზავნება: ხელმისაწვდომი ონლაინ მძღოლები: $_availableDriversCount.'
                    : (!cashEnabled && !walletEnabled && !_tbcPaymentEnabled && !_bogPaymentEnabled)
                        ? 'გადახდის ხელმისაწვდომი მეთოდი ჯერ არ არის გააქტიურებული.'
                        : 'ვაუჩერის კოდი მოწმდება შეკვეთის დადასტურებისას.',
                style: const TextStyle(color: MoonrideColors.ice, fontSize: 12, height: 1.4),
              ),
              const SizedBox(height: 8),
              OutlinedButton(onPressed: () => Navigator.of(sheetContext).pop(), child: const Text('დახურვა')),
            ],
          )),
        ),
      ),
    );
  }

  Future<void> _showCardPaymentDialog(MoonridePaymentIntent intent) async {
    var checking = false;
    var statusMessage = 'ბანკის გვერდზე დაასრულე გადახდა, შემდეგ შეამოწმე სტატუსი.';
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: const Text('უსაფრთხო საბანკო გადახდა'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(intent.provider == MoonrideBankProvider.bog
                  ? 'Bank of Georgia'
                  : 'TBC Bank'),
              const SizedBox(height: 8),
              Text(statusMessage, style: const TextStyle(color: MoonrideColors.muted)),
              const SizedBox(height: 8),
              const Text('მძღოლების გამოძახება დაიწყება მხოლოდ ბანკის მიერ გადახდის დადასტურების შემდეგ.',
                  style: TextStyle(fontSize: 12)),
            ],
          ),
          actions: [
            TextButton(
              onPressed: checking ? null : () => Navigator.of(dialogContext).pop(),
              child: const Text('დახურვა'),
            ),
            OutlinedButton(
              onPressed: checking ? null : () async {
                final opened = await launchUrl(
                  intent.checkoutUrl,
                  mode: LaunchMode.externalApplication,
                );
                if (!opened) {
                  setDialogState(() => statusMessage = 'ბანკის გადახდის გვერდი ვერ გაიხსნა. სცადე ხელახლა.');
                }
              },
              child: const Text('ბანკის გვერდის გახსნა'),
            ),
            FilledButton(
              onPressed: checking ? null : () async {
                setDialogState(() {
                  checking = true;
                  statusMessage = 'ბანკისგან პასუხს ვამოწმებთ…';
                });
                try {
                  final status = await MoonridePaymentService.verifyPayment(intent.id);
                  if (status == 'succeeded') {
                    if (dialogContext.mounted) Navigator.of(dialogContext).pop();
                    if (mounted) setState(() {
                      _quoteMessage = 'გადახდა დადასტურდა. შეკვეთა მძღოლებთან გაიგზავნა.';
                      _tab = 1;
                    });
                  } else {
                    setDialogState(() {
                      statusMessage = status == 'failed' || status == 'expired'
                          ? 'გადახდა ვერ დადასტურდა. თანხის ჩამოჭრა არ ჩაითვალა.'
                          : 'ბანკის საბოლოო დადასტურებას ჯერ ველოდებით. სცადე ხელახლა.';
                      checking = false;
                    });
                  }
                } catch (_) {
                  setDialogState(() {
                    statusMessage = 'სტატუსის გადამოწმება ვერ მოხერხდა. რამდენიმე წამში სცადე თავიდან.';
                    checking = false;
                  });
                }
              },
              child: checking
                  ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Text('გადახდის შემოწმება'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _createRide(_QuoteFare fare, String paymentMethod) async {
    final quoteId = _quoteId;
    if (quoteId == null || _bookingInProgress) return;
    final paymentAllowed = switch (paymentMethod) {
      'cash' => _cashPaymentEnabled,
      'wallet' => _walletPaymentEnabled,
      'tbc_card' => _tbcPaymentEnabled,
      'bog_card' => _bogPaymentEnabled,
      _ => false,
    };
    if (!_bookingEnabled || !paymentAllowed || _availableDriversCount < 1) {
      setState(() => _quoteMessage =
          'შეკვეთა ვერ გაიგზავნა: შეკვეთის სისტემა, გადახდა ან ონლაინ მძღოლი ხელმისაწვდომი არ არის.');
      return;
    }
    setState(() {
      _bookingInProgress = true;
      _quoteMessage = 'ტაქსის გამოძახება იგზავნება...';
    });
    try {
      final result = await Supabase.instance.client.rpc(
        'go_create_ride_from_quote_with_discounts',
        params: {
          'p_quote_id': quoteId,
          'p_category_code': fare.categoryCode,
          'p_payment_method': paymentMethod,
          'p_voucher_code': _voucherController.text.trim().isEmpty ? null : _voucherController.text.trim().toUpperCase(),
        },
      );
      final data = result is Map
          ? Map<String, dynamic>.from(result)
          : <String, dynamic>{};
      if (data['ride_id'] == null) {
        throw Exception('შეკვეთის შექმნა ვერ მოხერხდა. სცადე ხელახლა.');
      }
      _voucherController.clear();
      await _loadWalletSummary(currencyCode: fare.currency);
      if (!mounted) return;
      final discount = (data['discount_amount'] as num?)?.toDouble() ?? 0;
      final finalFare = (data['fare_amount'] as num?)?.toDouble() ?? fare.totalFare;
      if (paymentMethod == 'tbc_card' || paymentMethod == 'bog_card') {
        setState(() {
          _quoteMessage = 'შეკვეთა შეიქმნა. გადახდის დადასტურებამდე მძღოლებთან არ გაიგზავნება.';
          _tab = 1;
        });
        try {
          final intent = await MoonridePaymentService.createRidePayment(
            rideId: data['ride_id'].toString(),
            provider: paymentMethod == 'bog_card'
                ? MoonrideBankProvider.bog
                : MoonrideBankProvider.tbc,
          );
          if (!mounted) return;
          await _showCardPaymentDialog(intent);
        } catch (_) {
          if (mounted) {
            setState(() => _quoteMessage =
                'შეკვეთა ელოდება გადახდას. საბანკო გადახდის გვერდის გახსნა ვერ მოხერხდა. სცადე მოგვიანებით ან დაუკავშირდი მხარდაჭერას.');
          }
        }
        return;
      }
      setState(() {
        _quoteMessage = 'შეკვეთა შეიქმნა. საბოლოო ფასი: ' +
          finalFare.toStringAsFixed(2) + ' ' + fare.currency +
          (discount > 0 ? ' • ფასდაკლება: ' + discount.toStringAsFixed(2) : '') +
          ' • მძღოლებთან შეთავაზებები: ' + (data['offers_sent'] ?? 0).toString() + '.';
        _tab = 1;
      });
    } catch (_) {
      if (mounted) {
        setState(() => _quoteMessage = 'შეკვეთის შექმნა ვერ მოხერხდა. გადაამოწმე ინფორმაცია და სცადე თავიდან.');
      }
    } finally {
      if (mounted) setState(() => _bookingInProgress = false);
    }
  }

  Future<void> _saveProfile() async {
    final fullName = _profileNameController.text.trim();
    final phone = _profilePhoneController.text.trim();
    if (fullName.length < 2) {
      setState(() => _profileMessage = 'შეიყვანე სახელი და გვარი.');
      return;
    }
    setState(() {
      _savingProfile = true;
      _profileMessage = null;
    });
    try {
      await Supabase.instance.client.from('profiles').update({
        'full_name': fullName,
        'phone': phone.isEmpty ? null : phone,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      }).eq('id', widget.userId);
      if (!mounted) return;
      setState(() {
        _fullName = fullName.split(RegExp(r'\s+')).first;
        _profileMessage = 'პროფილი განახლდა.';
      });
    } catch (_) {
      if (mounted) {
        setState(() => _profileMessage =
            'პროფილის შენახვა ვერ მოხერხდა. სცადე ხელახლა.');
      }
    } finally {
      if (mounted) setState(() => _savingProfile = false);
    }
  }

  Future<void> _callEmergency() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('SOS — გადაუდებელი შემთხვევა'),
        content: const Text(
          'დადასტურების შემდეგ პირველ რიგში გაიხსნება 112-ის ზარის ფანჯარა. '
          'MOONRIDE-ის ადმინისტრატორთან SOS ჩანაწერი შეიქმნება ცალკე. '
          'სიცოცხლის ან ჯანმრთელობის საფრთხისას დაუყოვნებლივ დაუკავშირდი 112-ს.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('გაუქმება'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Colors.red,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('SOS და 112'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    // Launch 112 before performing any backend or location request.
    Future<bool> dialFuture;
    try {
      dialFuture = launchUrl(Uri(scheme: 'tel', path: '112'));
    } catch (_) {
      dialFuture = Future<bool>.value(false);
    }

    String? rideId;
    try {
      final activeRide = await Supabase.instance.client
          .from('go_rides')
          .select('id')
          .eq('passenger_id', widget.userId)
          .inFilter('status', const [
            'requested', 'dispatching', 'accepted',
            'driver_arriving', 'arrived', 'in_progress',
          ])
          .order('requested_at', ascending: false)
          .limit(1)
          .maybeSingle()
          .timeout(const Duration(seconds: 2));
      rideId = activeRide?['id']?.toString();
    } catch (_) {
      // SOS can still be raised without an active ride reference.
    }

    String? sosError;
    try {
      await Supabase.instance.client.rpc('go_create_sos_alert', params: {
        'p_ride_id': rideId,
        'p_latitude': _position?.latitude,
        'p_longitude': _position?.longitude,
        'p_note': null,
      }).timeout(const Duration(seconds: 3));
    } catch (_) {
      sosError = 'SOS შეტყობინება ვერ გაიგზავნა.';
    }

    bool opened = false;
    try {
      opened = await dialFuture;
    } catch (_) {
      opened = false;
    }

    if (!opened) {
      _profileNotice('112-ის ზარის ფანჯარა ვერ გაიხსნა. აკრიფე 112 ხელით.');
    } else if (sosError != null) {
      _profileNotice('112-ზე ზარის ფანჯარა გაიხსნა, მაგრამ SOS შეტყობინება ვერ გაიგზავნა.');
    } else {
      _profileNotice('SOS განგაში ჩაიწერა. 112-ის ზარის ფანჯარა გახსნილია.');
    }
  }

  Future<void> _openSupportCenter() async {
    String? activeRideId;
    try {
      final ride = await Supabase.instance.client
          .from('go_rides')
          .select('id')
          .eq('passenger_id', widget.userId)
          .inFilter('status', const [
            'requested', 'dispatching', 'accepted',
            'driver_arriving', 'arrived', 'in_progress',
          ])
          .order('requested_at', ascending: false)
          .limit(1)
          .maybeSingle();
      activeRideId = ride?['id']?.toString();
    } catch (_) {
      // Support remains available without an active ride.
    }
    if (!mounted) return;
    await Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => MoonrideSupportCenterPage(
        userId: widget.userId,
        role: 'passenger',
        activeRideId: activeRideId,
      ),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final pages = [
      _homeTab(),
      _ordersTab(),
      _profileTab(),
    ];
    final passengerLightTheme = ThemeData.light(useMaterial3: true).copyWith(
      colorScheme: ColorScheme.fromSeed(
        seedColor: const Color(0xFF09213B),
        brightness: Brightness.light,
      ).copyWith(
        primary: const Color(0xFF09213B),
        secondary: const Color(0xFF1C75D8),
        surface: Colors.white,
        onSurface: const Color(0xFF10243A),
      ),
      scaffoldBackgroundColor: const Color(0xFFF3F6FA),
      textTheme: ThemeData.light(useMaterial3: true).textTheme.apply(
        bodyColor: const Color(0xFF10243A),
        displayColor: const Color(0xFF10243A),
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: Colors.white,
        foregroundColor: Color(0xFF09213B),
        surfaceTintColor: Colors.white,
        elevation: 0,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: const Color(0xFFF2F5F8),
        hintStyle: const TextStyle(color: Color(0xFF8793A2)),
        labelStyle: const TextStyle(color: Color(0xFF526277)),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide.none,
        ),
      ),
    );

    return Scaffold(
      appBar: _tab == 0
          ? null
          : AppBar(
              backgroundColor: Colors.white,
              foregroundColor: const Color(0xFF09213B),
              elevation: 0,
              title: Row(
                children: [
                  const BrandMark(size: 34),
                  const SizedBox(width: 8),
                  const Text('MoonrideGo', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900, letterSpacing: 1)),
                  const Spacer(),
                  IconButton(
                    tooltip: 'სასწრაფო დახმარება',
                    onPressed: _callEmergency,
                    icon: const Icon(Icons.sos, color: _yellow),
                  ),
                ],
              ),
            ),
      body: Theme(
        data: passengerLightTheme,
        child: IndexedStack(index: _tab, children: pages),
      ),
      bottomNavigationBar: NavigationBarTheme(
        data: NavigationBarThemeData(
          labelTextStyle: WidgetStateProperty.resolveWith<TextStyle?>((states) {
            final selected = states.contains(WidgetState.selected);
            return TextStyle(
              color: selected
                  ? const Color(0xFF09213B)
                  : const Color(0xFF8290A0),
              fontSize: 11,
              fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
            );
          }),
        ),
        child: NavigationBar(
          selectedIndex: _tab,
          backgroundColor: Colors.white,
          surfaceTintColor: Colors.white,
          elevation: 8,
          indicatorColor: const Color(0xFFE6EEF7),
          onDestinationSelected: (index) => setState(() => _tab = index),
          destinations: const [
            NavigationDestination(
              icon: Icon(Icons.map_outlined, color: Color(0xFF8290A0)),
              selectedIcon: Icon(Icons.map, color: Color(0xFF09213B)),
              label: 'მთავარი',
            ),
            NavigationDestination(
              icon: Icon(Icons.receipt_long_outlined, color: Color(0xFF8290A0)),
              selectedIcon: Icon(Icons.receipt_long, color: Color(0xFF09213B)),
              label: 'შეკვეთები',
            ),
            NavigationDestination(
              icon: Icon(Icons.person_outline, color: Color(0xFF8290A0)),
              selectedIcon: Icon(Icons.person, color: Color(0xFF09213B)),
              label: 'პროფილი',
            ),
          ],
        ),
      ),
    );
  }

  Widget _placeResultTile(_PlaceResult place, {required VoidCallback onTap}) {
    return ListTile(
      dense: true,
      visualDensity: VisualDensity.compact,
      contentPadding: const EdgeInsets.symmetric(horizontal: 10),
      leading: const Icon(Icons.location_on_outlined, color: Color(0xFF1C75D8)),
      title: Text(
        place.title,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(color: Color(0xFF10243A), fontWeight: FontWeight.w700),
      ),
      subtitle: Text(
        place.address,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(color: Color(0xFF748194), fontSize: 11),
      ),
      onTap: onTap,
    );
  }

  Future<void> _chooseSchedule() async {
    final now = DateTime.now();
    final initial = _scheduledAt ?? now.add(const Duration(hours: 1));
    final date = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(now.year, now.month, now.day),
      lastDate: DateTime(now.year + 1),
      helpText: 'აირჩიე მგზავრობის თარიღი',
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(initial),
      helpText: 'აირჩიე მგზავრობის დრო',
    );
    if (time == null || !mounted) return;
    final scheduled = DateTime(date.year, date.month, date.day, time.hour, time.minute);
    if (scheduled.isBefore(DateTime.now())) {
      setState(() => _quoteMessage = 'მგზავრობის დრო წარსულში ვერ იქნება.');
      return;
    }
    setState(() {
      _scheduledAt = scheduled;
      _quoteId = null;
      _quoteOptions = [];
      _selectedCategoryCode = null;
      _quoteMessage = null;
    });
  }

  void _chooseQuickDestination(String query) {
    setState(() {
      _destinationController.text = query;
      _destinationError = null;
      _destinationResults = [];
      _mapSelectionMode = 'dropoff';
    });
    _searchDestination();
  }

  Widget _homeTab() {
    final pickupLabel = _pickupPlace?.title ?? 'ჩემი მდებარეობა';
    final destinationLabel = _destination?.title ?? 'სად წავიდეთ?';
    final mapCenter = _position == null
        ? const LatLng(41.6168, 41.6367)
        : LatLng(_position!.latitude, _position!.longitude);
    final hasActiveRide = _driverRideId != null;
    final sheetInitialSize = _quoteOptions.isNotEmpty ? 0.72 : 0.47;

    return Stack(
      children: [
        Positioned.fill(
          child: MoonrideMapboxMap(
            center: mapCenter,
            pickup: _pickupPlace == null
                ? (_position == null ? null : LatLng(_position!.latitude, _position!.longitude))
                : LatLng(_pickupPlace!.latitude, _pickupPlace!.longitude),
            destination: _destination == null
                ? null
                : LatLng(_destination!.latitude, _destination!.longitude),
            driverPosition: _driverPosition,
            routeLines: _routeLines,
            onTap: _chooseMapPoint,
            emptyMessage: 'რუკის საჩვენებლად ჩართე GPS ან აირჩიე მდებარეობა.',
          ),
        ),
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          child: SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 8, 14, 0),
              child: Material(
                color: Colors.white,
                elevation: 4,
                shadowColor: Colors.black26,
                borderRadius: BorderRadius.circular(20),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                  child: Row(
                    children: [
                      const BrandMark(size: 38),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Text(
                              'MOONRIDE GO',
                              style: TextStyle(
                                color: Color(0xFF09213B),
                                fontSize: 14,
                                fontWeight: FontWeight.w900,
                                letterSpacing: 0.7,
                              ),
                            ),
                            Text(
                              'გამარჯობა, ' + _fullName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Color(0xFF667487),
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (hasActiveRide)
                        IconButton(
                          tooltip: 'SOS / 112',
                          onPressed: _callEmergency,
                          icon: const Icon(Icons.sos, color: Color(0xFFB77B00)),
                          style: IconButton.styleFrom(
                            backgroundColor: const Color(0xFFFFF4D8),
                            fixedSize: const Size(42, 42),
                          ),
                        )
                      else
                        IconButton(
                          tooltip: 'ჩემი მდებარეობა',
                          onPressed: _loadingLocation ? null : _getLocation,
                          icon: _loadingLocation
                              ? const SizedBox(
                                  width: 19,
                                  height: 19,
                                  child: CircularProgressIndicator(strokeWidth: 2),
                                )
                              : const Icon(Icons.my_location, color: Color(0xFF09213B)),
                          style: IconButton.styleFrom(
                            backgroundColor: const Color(0xFFF0F4F8),
                            fixedSize: const Size(42, 42),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
        if (_mapSelectionMode == 'pickup')
          Positioned(
            top: MediaQuery.of(context).padding.top + 74,
            left: 22,
            right: 22,
            child: IgnorePointer(
              child: Center(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: const Color(0xFF09213B).withValues(alpha: 0.92),
                    borderRadius: BorderRadius.circular(24),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                    child: Text(
                      _mapSelectionMode == 'pickup'
                          ? 'რუკაზე მონიშნე აყვანის ადგილი'
                          : 'რუკაზე მონიშნე დანიშნულება',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        Positioned(
          right: 16,
          bottom: MediaQuery.sizeOf(context).height *
              (_quoteOptions.isNotEmpty ? 0.77 : 0.51),
          child: FloatingActionButton.small(
            heroTag: 'moonride-map-center',
            backgroundColor: Colors.white,
            foregroundColor: const Color(0xFF09213B),
            elevation: 5,
            onPressed: _loadingLocation ? null : _getLocation,
            child: const Icon(Icons.my_location),
          ),
        ),
        DraggableScrollableSheet(
          initialChildSize: sheetInitialSize,
          minChildSize: 0.29,
          maxChildSize: 0.90,
          snap: true,
          snapSizes: const [0.47, 0.72],
          builder: (context, scrollController) {
            return Container(
              decoration: BoxDecoration(
                color: const Color(0xFFFCFDFE),
                borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
                border: Border.all(color: const Color(0xFFE3E9F0)),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x26000000),
                    blurRadius: 22,
                    offset: Offset(0, -5),
                  ),
                ],
              ),
              child: ListView(
                controller: scrollController,
                padding: const EdgeInsets.fromLTRB(18, 10, 18, 22),
                children: [
                  Center(
                    child: Container(
                      width: 38,
                      height: 4,
                      decoration: BoxDecoration(
                        color: const Color(0xFFCDD5DF),
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'სად წავიდეთ?',
                          style: TextStyle(
                            color: Color(0xFF0B1F35),
                            fontSize: 21,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                      TextButton.icon(
                        onPressed: () => setState(() {
                          _addingStop = !_addingStop;
                          _stopError = null;
                          _stopResults = [];
                        }),
                        style: TextButton.styleFrom(
                          foregroundColor: const Color(0xFF173D67),
                          visualDensity: VisualDensity.compact,
                        ),
                        icon: const Icon(Icons.add, size: 18),
                        label: const Text('გაჩერება'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Container(
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: const Color(0xFFDDE4EC)),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(13, 7, 7, 7),
                      child: Column(
                        children: [
                          Row(
                            children: [
                              const Icon(Icons.radio_button_checked,
                                  color: Color(0xFF1E9B72), size: 20),
                              const SizedBox(width: 10),
                              Expanded(
                                child: TextField(
                                  controller: _pickupController,
                                  style: const TextStyle(
                                    color: Color(0xFF10243A),
                                    fontSize: 14,
                                    fontWeight: FontWeight.w600,
                                  ),
                                  textInputAction: TextInputAction.search,
                                  onTap: () => setState(() => _mapSelectionMode = 'pickup'),
                                  onSubmitted: (_) => _searchPickup(),
                                  decoration: const InputDecoration(
                                    isDense: true,
                                    filled: false,
                                    hintText: 'საიდან?',
                                    hintStyle: TextStyle(color: Color(0xFF8793A2)),
                                    border: InputBorder.none,
                                    contentPadding: EdgeInsets.symmetric(vertical: 13),
                                  ),
                                ),
                              ),
                              IconButton(
                                tooltip: 'რუკაზე მონიშვნა',
                                onPressed: () => setState(() => _mapSelectionMode = 'pickup'),
                                icon: const Icon(Icons.map_outlined,
                                    color: Color(0xFF173D67), size: 20),
                              ),
                              IconButton(
                                tooltip: 'მისამართის ძებნა',
                                onPressed: _searchingPickup ? null : _searchPickup,
                                icon: _searchingPickup
                                    ? const SizedBox(
                                        width: 18,
                                        height: 18,
                                        child: CircularProgressIndicator(strokeWidth: 2),
                                      )
                                    : const Icon(Icons.search,
                                        color: Color(0xFF173D67), size: 20),
                              ),
                            ],
                          ),
                          const Divider(height: 1, color: Color(0xFFE8EDF2)),
                          Row(
                            children: [
                              const Icon(Icons.location_on,
                                  color: Color(0xFF1C75D8), size: 21),
                              const SizedBox(width: 10),
                              Expanded(
                                child: TextField(
                                  controller: _destinationController,
                                  style: const TextStyle(
                                    color: Color(0xFF10243A),
                                    fontSize: 14,
                                    fontWeight: FontWeight.w700,
                                  ),
                                  textInputAction: TextInputAction.search,
                                  onTap: () => setState(() => _mapSelectionMode = 'dropoff'),
                                  onSubmitted: (_) => _searchDestination(),
                                  decoration: const InputDecoration(
                                    isDense: true,
                                    filled: false,
                                    hintText: 'სად წავიდეთ?',
                                    hintStyle: TextStyle(
                                      color: Color(0xFF596A7E),
                                      fontWeight: FontWeight.w700,
                                    ),
                                    border: InputBorder.none,
                                    contentPadding: EdgeInsets.symmetric(vertical: 13),
                                  ),
                                ),
                              ),
                              IconButton(
                                tooltip: 'რუკაზე მონიშვნა',
                                onPressed: () => setState(() => _mapSelectionMode = 'dropoff'),
                                icon: const Icon(Icons.place_outlined,
                                    color: Color(0xFF173D67), size: 20),
                              ),
                              IconButton(
                                tooltip: 'დანიშნულების ძებნა',
                                onPressed: _searchingDestination ? null : _searchDestination,
                                icon: _searchingDestination
                                    ? const SizedBox(
                                        width: 18,
                                        height: 18,
                                        child: CircularProgressIndicator(strokeWidth: 2),
                                      )
                                    : const Icon(Icons.search,
                                        color: Color(0xFF173D67), size: 20),
                              ),
                            ],
                          ),
                          if (_destination != null && _pickupPlace != null)
                            Align(
                              alignment: Alignment.centerRight,
                              child: TextButton.icon(
                                onPressed: _swapRouteDirection,
                                style: TextButton.styleFrom(
                                  foregroundColor: const Color(0xFF52677E),
                                  visualDensity: VisualDensity.compact,
                                ),
                                icon: const Icon(Icons.swap_vert, size: 17),
                                label: const Text('მიმართულების შეცვლა'),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                  if (_resolvingMapPoint)
                    const Padding(
                      padding: EdgeInsets.only(top: 8),
                      child: LinearProgressIndicator(minHeight: 2),
                    ),
                  if (_pickupError != null)
                    _bookingNotice(_pickupError!, isError: true),
                  if (_destinationError != null)
                    _bookingNotice(_destinationError!, isError: true),
                  if (_pickupResults.isNotEmpty)
                    ..._pickupResults.take(4).map((place) => _placeResultTile(
                          place,
                          onTap: () => _choosePickup(place),
                        )),
                  if (_destinationResults.isNotEmpty)
                    ..._destinationResults.take(4).map((place) => _placeResultTile(
                          place,
                          onTap: () => _chooseDestination(place),
                        )),
                  if (_addingStop) ...[
                    const SizedBox(height: 8),
                    TextField(
                      controller: _stopController,
                      style: const TextStyle(color: Color(0xFF10243A)),
                      textInputAction: TextInputAction.search,
                      onSubmitted: (_) => _searchIntermediateStop(),
                      decoration: InputDecoration(
                        filled: true,
                        fillColor: const Color(0xFFF2F5F8),
                        hintText: 'შუალედური მისამართი',
                        hintStyle: const TextStyle(color: Color(0xFF8793A2)),
                        prefixIcon: const Icon(Icons.add_location_alt_outlined,
                            color: Color(0xFF173D67)),
                        suffixIcon: IconButton(
                          onPressed: _searchingStop ? null : _searchIntermediateStop,
                          icon: const Icon(Icons.search, color: Color(0xFF173D67)),
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: BorderSide.none,
                        ),
                      ),
                    ),
                    if (_stopError != null)
                      _bookingNotice(_stopError!, isError: true),
                    ..._stopResults.take(3).map((place) => _placeResultTile(
                          place,
                          onTap: () => _chooseIntermediateStop(place),
                        )),
                  ],
                  const SizedBox(height: 13),
                  Row(
                    children: [
                      const Text(
                        'ხშირი მიმართულებები',
                        style: TextStyle(
                          color: Color(0xFF526277),
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const Spacer(),
                      TextButton.icon(
                        onPressed: _chooseSchedule,
                        style: TextButton.styleFrom(
                          foregroundColor: const Color(0xFF173D67),
                          visualDensity: VisualDensity.compact,
                        ),
                        icon: const Icon(Icons.schedule, size: 16),
                        label: Text(_scheduledAt == null ? 'დაგეგმვა' : 'შეცვლა'),
                      ),
                    ],
                  ),
                  SizedBox(
                    height: 42,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      children: [
                        _QuickDestinationChip(
                          label: 'Carrefour',
                          icon: Icons.shopping_cart_outlined,
                          onTap: () => _chooseQuickDestination('Carrefour, Batumi, Georgia'),
                        ),
                        _QuickDestinationChip(
                          label: 'Grand Mall',
                          icon: Icons.local_mall_outlined,
                          onTap: () => _chooseQuickDestination('Grand Mall, Batumi, Georgia'),
                        ),
                        _QuickDestinationChip(
                          label: 'აეროპორტი',
                          icon: Icons.flight_outlined,
                          onTap: () => _chooseQuickDestination('Batumi International Airport, Georgia'),
                        ),
                        _QuickDestinationChip(
                          label: 'AdjaraBet Arena',
                          icon: Icons.stadium_outlined,
                          onTap: () => _chooseQuickDestination('AdjaraBet Arena, Batumi, Georgia'),
                        ),
                        _QuickDestinationChip(
                          label: 'Plaza',
                          icon: Icons.place_outlined,
                          onTap: () => _chooseQuickDestination('Batumi Plaza, Georgia'),
                        ),
                      ],
                    ),
                  ),
                  if (_scheduledAt != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Row(
                        children: [
                          const Icon(Icons.event_available,
                              color: Color(0xFF1B7A60), size: 18),
                          const SizedBox(width: 7),
                          Expanded(
                            child: Text(
                              _scheduledAt!.day.toString().padLeft(2, '0') + '.' +
                              _scheduledAt!.month.toString().padLeft(2, '0') + '.' +
                              _scheduledAt!.year.toString() + ' · ' +
                              _scheduledAt!.hour.toString().padLeft(2, '0') + ':' +
                              _scheduledAt!.minute.toString().padLeft(2, '0'),
                              style: const TextStyle(
                                color: Color(0xFF526277),
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          TextButton(
                            onPressed: () => setState(() => _scheduledAt = null),
                            child: const Text('ახლავე'),
                          ),
                        ],
                      ),
                    ),
                  if (_selectedStops.isNotEmpty) ...[
                    const SizedBox(height: 9),
                    Wrap(
                      spacing: 7,
                      runSpacing: 6,
                      children: _selectedStops.asMap().entries.map((entry) => InputChip(
                        label: Text('გაჩერება ' + (entry.key + 1).toString()),
                        onDeleted: () => _removeIntermediateStop(entry.key),
                        backgroundColor: const Color(0xFFEAF0F6),
                        labelStyle: const TextStyle(
                          color: Color(0xFF173D67),
                          fontWeight: FontWeight.w700,
                        ),
                        side: BorderSide.none,
                      )).toList(),
                    ),
                  ],
                  if (_quoteDistanceKm != null && _quoteDurationMinutes != null) ...[
                    const SizedBox(height: 13),
                    Row(
                      children: [
                        Expanded(child: _routeMetric(
                          Icons.route,
                          _quoteDistanceKm!.toStringAsFixed(1) + ' კმ',
                          'მანძილი',
                        )),
                        const SizedBox(width: 8),
                        Expanded(child: _routeMetric(
                          Icons.schedule,
                          _quoteDurationMinutes!.round().toString() + ' წთ',
                          'დრო',
                        )),
                        const SizedBox(width: 8),
                        Expanded(child: _routeMetric(
                          Icons.location_city,
                          _cityName.isEmpty ? 'GO' : _cityName,
                          'ქალაქი',
                        )),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        const Icon(Icons.local_taxi,
                            color: Color(0xFF1B7A60), size: 17),
                        const SizedBox(width: 7),
                        Expanded(
                          child: Text(
                            'ონლაინ მძღოლები: ' + _availableDriversCount.toString(),
                            style: const TextStyle(
                              color: Color(0xFF526277),
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ] else ...[
                    const SizedBox(height: 10),
                    Text(
                      _destination == null
                          ? 'მონიშნე დანიშნულება რუკაზე ან მოძებნე მისამართი.'
                          : pickupLabel + '  →  ' + destinationLabel,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Color(0xFF526277),
                        fontSize: 12,
                        height: 1.4,
                      ),
                    ),
                    if (_position == null || _locationMessage.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 5),
                        child: Text(
                          _locationMessage,
                          style: const TextStyle(
                            color: Color(0xFF8A96A4),
                            fontSize: 11,
                          ),
                        ),
                      ),
                  ],
                  if (_quoteOptions.isEmpty) ...[
                    const SizedBox(height: 13),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        onPressed: _requestingQuote || _destination == null
                            ? null
                            : _requestFareQuote,
                        style: FilledButton.styleFrom(
                          backgroundColor: const Color(0xFF09213B),
                          disabledBackgroundColor: const Color(0xFFB8C3CF),
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 16),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(15),
                          ),
                        ),
                        icon: _requestingQuote
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : const Icon(Icons.local_taxi_outlined),
                        label: Text(
                          _requestingQuote ? 'მარშრუტი ითვლება...' : 'ფასის ნახვა',
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ),
                  ],
                  if (_quoteOptions.isNotEmpty) ...[
                    const SizedBox(height: 14),
                    const Text(
                      'აირჩიე ავტომობილი',
                      style: TextStyle(
                        color: Color(0xFF0B1F35),
                        fontSize: 17,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const SizedBox(height: 8),
                    ..._quoteOptions.map((fare) {
                      final matches = _tariffs.where(
                        (tariff) => tariff.code == fare.categoryCode,
                      );
                      final tariff = matches.isEmpty ? null : matches.first;
                      final label = tariff?.title ??
                          fare.categoryCode.replaceAll('_GO', '').replaceAll('_', ' ');
                      final seats = tariff?.seats ?? 4;
                      final selected = _selectedCategoryCode == fare.categoryCode;
                      return Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(15),
                          border: Border.all(
                            color: selected
                                ? const Color(0xFF173D67)
                                : const Color(0xFFE0E6ED),
                            width: selected ? 1.7 : 1,
                          ),
                        ),
                        child: ListTile(
                          dense: true,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 13,
                            vertical: 3,
                          ),
                          leading: Container(
                            width: 42,
                            height: 42,
                            decoration: BoxDecoration(
                              color: const Color(0xFFEAF0F6),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Icon(
                              fare.categoryCode.startsWith('PREMIUM')
                                  ? Icons.directions_car_filled
                                  : fare.categoryCode.startsWith('XL')
                                      ? Icons.airport_shuttle
                                      : Icons.local_taxi,
                              color: const Color(0xFF173D67),
                            ),
                          ),
                          title: Text(
                            label,
                            style: const TextStyle(
                              color: Color(0xFF10243A),
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                          subtitle: Text(
                            seats.toString() + ' ადგილი • ' +
                            fare.ratePerKm.toStringAsFixed(2) + ' ' +
                            fare.currency + ' / კმ',
                            style: const TextStyle(
                              color: Color(0xFF748194),
                              fontSize: 11,
                            ),
                          ),
                          trailing: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Text(
                                fare.totalFare.toStringAsFixed(2) + ' ' + fare.currency,
                                style: const TextStyle(
                                  color: Color(0xFF09213B),
                                  fontWeight: FontWeight.w900,
                                  fontSize: 16,
                                ),
                              ),
                              Text(
                                selected ? 'არჩეულია' : 'არჩევა',
                                style: const TextStyle(
                                  color: Color(0xFF738195),
                                  fontSize: 10,
                                ),
                              ),
                            ],
                          ),
                          onTap: _selectingCategory
                              ? null
                              : () => _selectQuoteCategory(fare),
                        ),
                      );
                    }),
                  ],
                  if (_quoteMessage != null)
                    _bookingNotice(_quoteMessage!),
                  if (_tariffMessage.isNotEmpty && _quoteOptions.isEmpty)
                    _bookingNotice(_tariffMessage),
                  if (_loadingTariffs)
                    const Padding(
                      padding: EdgeInsets.all(12),
                      child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
                    ),
                  const SizedBox(height: 10),
                ],
              ),
            );
          },
        ),
      ],
    );
  }

  Widget _bookingNotice(String message, {bool isError = false}) {
    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        color: isError ? const Color(0xFFFFF0EE) : const Color(0xFFEAF2FA),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        message,
        style: TextStyle(
          color: isError ? const Color(0xFFB54735) : const Color(0xFF294D73),
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }

  Widget _routeMetric(IconData icon, String value, String label) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0xFFF0F4F8),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, color: const Color(0xFF1C75D8), size: 16),
          const SizedBox(width: 5),
          Flexible(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Color(0xFF10243A),
                    fontSize: 13,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                Text(
                  label,
                  style: const TextStyle(color: Color(0xFF748194), fontSize: 10),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _cancelRideByPassenger(String rideId) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: Colors.white,
        title: const Text('შეკვეთის გაუქმება?'),
        content: const Text(
          'გსურს ტაქსის გამოძახების გაუქმება? გადაწყვეტილება სერვერზე გადამოწმდება.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('დაბრუნება'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            style: FilledButton.styleFrom(backgroundColor: _yellow, foregroundColor: _navy),
            child: const Text('გაუქმება'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    try {
      await Supabase.instance.client.rpc(
        'go_update_ride_status',
        params: {
          'p_ride_id': rideId,
          'p_new_status': 'cancelled',
          'p_note': 'Cancelled by passenger from MoonrideGo',
        },
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('გაუქმების მოთხოვნა სერვერს გაეგზავნა.')),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('შეკვეთის გაუქმება ვერ მოხერხდა. სცადე ხელახლა.'),
          backgroundColor: Colors.red.shade800,
        ),
      );
    }
  }

  String _rideStatusLabel(String status) => switch (status) {
        'requested' => 'შეკვეთა მიღებულია',
        'dispatching' => 'მძღოლს ვეძებთ',
        'accepted' => 'მძღოლმა შეკვეთა მიიღო',
        'driver_arriving' => 'მძღოლი თქვენკენ მოდის',
        'arrived' => 'მძღოლი ადგილზეა',
        'in_progress' => 'მგზავრობა მიმდინარეობს',
        'completed' => 'მგზავრობა დასრულებულია',
        'cancelled' => 'შეკვეთა გაუქმებულია',
        'no_driver' => 'მძღოლი ვერ მოიძებნა',
        _ => status,
      };

  bool _isActiveRideStatus(String status) => const [
        'requested',
        'dispatching',
        'accepted',
        'driver_arriving',
        'arrived',
        'in_progress',
      ].contains(status);

  Future<void> _rateCompletedRide(String rideId) async {
    int selectedRating = 5;
    final commentController = TextEditingController();
    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: const Text('შეაფასე მგზავრობა'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('როგორი იყო შენი გამოცდილება?'),
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: List.generate(5, (index) {
                  final value = index + 1;
                  return IconButton(
                    onPressed: () => setDialogState(() => selectedRating = value),
                    icon: Icon(
                      value <= selectedRating ? Icons.star : Icons.star_border,
                      color: MoonrideColors.warning,
                      size: 30,
                    ),
                  );
                }),
              ),
              TextField(
                controller: commentController,
                maxLength: 1000,
                maxLines: 3,
                decoration: const InputDecoration(
                  hintText: 'კომენტარი (არასავალდებულო)',
                  border: OutlineInputBorder(),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('გაუქმება'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, {
                'rating': selectedRating,
                'comment': commentController.text.trim(),
              }),
              child: const Text('შეფასების გაგზავნა'),
            ),
          ],
        ),
      ),
    );
    commentController.dispose();
    if (result == null) return;
    try {
      await Supabase.instance.client.rpc('go_submit_ride_rating', params: {
        'p_ride_id': rideId,
        'p_rating': result['rating'],
        'p_comment': (result['comment'] as String).isEmpty
            ? null
            : result['comment'],
      });
      if (mounted) _profileNotice('მადლობა შეფასებისთვის!');
    } catch (error) {
      if (mounted) {
        _profileNotice(error.toString().contains('already been rated')
            ? 'ეს მგზავრობა უკვე შეაფასე.'
            : 'შეფასება ვერ შეინახა. სცადე მოგვიანებით.');
      }
    }
  }

  Future<void> _resumeCardPayment(String rideId, String paymentMethod) async {
    final provider = paymentMethod == 'bog_card'
        ? MoonrideBankProvider.bog
        : MoonrideBankProvider.tbc;
    try {
      final rows = await Supabase.instance.client.from('go_payment_intents')
          .select('id,provider,checkout_url,status')
          .eq('ride_id', rideId)
          .order('created_at', ascending: false)
          .limit(1);
      MoonridePaymentIntent? intent;
      if (rows is List && rows.isNotEmpty) {
        final row = Map<String, dynamic>.from(rows.first as Map);
        final status = (row['status'] ?? '').toString();
        if (status == 'succeeded') {
          final verified = await MoonridePaymentService.verifyPayment(row['id'].toString());
          if (mounted && verified == 'succeeded') {
            setState(() => _quoteMessage = 'გადახდა დადასტურდა. შეკვეთა მძღოლებთან გაიგზავნა.');
          }
          return;
        }
        final checkout = row['checkout_url']?.toString() ?? '';
        final uri = Uri.tryParse(checkout);
        if (status == 'pending' && uri != null && uri.scheme == 'https') {
          intent = MoonridePaymentIntent(
            id: row['id'].toString(),
            checkoutUrl: uri,
            provider: provider,
            status: status,
          );
        }
      }
      intent ??= await MoonridePaymentService.createRidePayment(
        rideId: rideId,
        provider: provider,
      );
      if (!mounted) return;
      await _showCardPaymentDialog(intent);
    } catch (_) {
      if (mounted) {
        _profileNotice('გადახდის გაგრძელება ვერ მოხერხდა. სცადე ხელახლა ან დაუკავშირდი მხარდაჭერას.');
      }
    }
  }

  Widget _ordersTab() {
    return StreamBuilder<List<Map<String, dynamic>>>(
      stream: _ridesStream,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting && !snapshot.hasData) {
          return const Center(child: CircularProgressIndicator(color: _yellow));
        }
        if (snapshot.hasError) {
          return const Center(
            child: Padding(
              padding: EdgeInsets.all(22),
              child: Text('შეკვეთების ისტორია ვერ ჩაიტვირთა. გადაამოწმე კავშირი და სცადე ხელახლა.'),
            ),
          );
        }
        final rows = snapshot.data ?? const <Map<String, dynamic>>[];
        if (rows.isEmpty) {
          return const Center(
            child: _InfoCard(message: 'შეკვეთები ჯერ არ გაქვს. პირველი ტაქსი მთავარი რუკიდან გამოიძახე.'),
          );
        }
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            const Padding(
              padding: EdgeInsets.only(bottom: 10),
              child: Text(
                'შეკვეთების ისტორია',
                style: TextStyle(fontSize: 19, fontWeight: FontWeight.w900),
              ),
            ),
            ...rows.map((row) {
              final id = row['id'].toString();
              final status = (row['status'] ?? 'unknown').toString();
              final active = _isActiveRideStatus(status);
              final statusColor = active
                  ? MoonrideColors.blueBright
                  : status == 'completed'
                      ? MoonrideColors.success
                      : MoonrideColors.muted;
              final fare = row['fare_amount'];
              final fareLabel = fare is num
                  ? '${fare.toStringAsFixed(2)} ${row['currency_code'] ?? ''}'
                  : 'ფასი —';
              return Card(
                margin: const EdgeInsets.only(bottom: 10),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Icon(Icons.local_taxi, color: _yellow),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'შეკვეთა #${id.substring(0, math.min(8, id.length)).toUpperCase()}',
                              style: const TextStyle(fontWeight: FontWeight.w900),
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                            decoration: BoxDecoration(
                              color: statusColor.withValues(alpha: 0.15),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Text(
                              _rideStatusLabel(status),
                              style: TextStyle(color: statusColor, fontSize: 11, fontWeight: FontWeight.w800),
                            ),
                          ),
                        ],
                      ),
                      const Divider(height: 20, color: MoonrideColors.panelLight),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Icon(Icons.trip_origin, color: MoonrideColors.success, size: 18),
                          const SizedBox(width: 8),
                          Expanded(child: Text((row['pickup_address'] ?? 'აყვანის ადგილი').toString())),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Icon(Icons.location_on, color: _yellow, size: 18),
                          const SizedBox(width: 8),
                          Expanded(child: Text((row['dropoff_address'] ?? 'დანიშნულება').toString())),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              fareLabel,
                              style: const TextStyle(color: _yellow, fontWeight: FontWeight.w900, fontSize: 17),
                            ),
                          ),
                          Text(
                            (row['payment_method'] ?? '—').toString().toUpperCase(),
                            style: const TextStyle(color: MoonrideColors.muted, fontSize: 10, fontWeight: FontWeight.w700),
                          ),
                        ],
                      ),
                      if (row['payment_status'] == 'pending' &&
                          (row['payment_method'] == 'tbc_card' || row['payment_method'] == 'bog_card')) ...[
                        const SizedBox(height: 10),
                        Container(
                          padding: const EdgeInsets.all(11),
                          decoration: BoxDecoration(
                            color: MoonrideColors.warning.withValues(alpha: 0.10),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: MoonrideColors.warning.withValues(alpha: 0.35)),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text('გადახდა მოლოდინშია', style: TextStyle(fontWeight: FontWeight.w800, color: MoonrideColors.warning)),
                              const SizedBox(height: 4),
                              const Text('მძღოლების გამოძახება დაიწყება მხოლოდ ბანკის მიერ გადახდის დადასტურების შემდეგ.',
                                  style: TextStyle(fontSize: 11, color: MoonrideColors.muted)),
                              const SizedBox(height: 7),
                              SizedBox(
                                width: double.infinity,
                                child: FilledButton.icon(
                                  onPressed: () => _resumeCardPayment(id, (row['payment_method'] ?? 'tbc_card').toString()),
                                  icon: const Icon(Icons.lock_outline),
                                  label: const Text('გადახდის გაგრძელება / შემოწმება'),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                      if (active && row['driver_user_id'] != null) ...[
                        const SizedBox(height: 10),
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(color: _panelLight, borderRadius: BorderRadius.circular(12)),
                          child: Row(
                            children: [
                              const Icon(Icons.local_taxi, color: _yellow, size: 24),
                              const SizedBox(width: 9),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text('მძღოლი: ' + (_driverRideId == id ? (_driverName ?? 'მგზავრობის მძღოლი') : 'მდებარეობა იტვირთება'), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12)),
                                    Text('ავტომობილი: ' + (_driverRideId == id ? (_driverPlate ?? 'ნომერი მიუწვდომელია') : '—'), style: const TextStyle(color: MoonrideColors.muted, fontSize: 11)),
                                    Text(_driverRideId == id && _driverPosition != null ? 'GPS განახლდა: ' + (_driverLocationUpdatedAt?.toLocal().toString() ?? '—').split('.').first : 'მძღოლის GPS დროებით მიუწვდომელია', style: const TextStyle(color: MoonrideColors.muted, fontSize: 10)),
                                  ],
                                ),
                              ),
                              Icon(Icons.circle, size: 10, color: _driverRideId == id && _driverPosition != null ? MoonrideColors.success : MoonrideColors.muted),
                            ],
                          ),
                        ),
                        if (_driverRideId == id && _driverPosition != null && _position != null) ...[
                          const SizedBox(height: 8),
                          SizedBox(
                            height: 190,
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(12),
                              child: MoonrideMapboxMap(
                                  center: _position == null ? null : LatLng(_position!.latitude, _position!.longitude),
                                  driverPosition: _driverPosition,
                                  emptyMessage: 'მძღოლის მდებარეობა დროებით მიუწვდომელია.',
                                ),
                            ),
                          ),
                        ],
                      ],
                      if (status == 'completed' && row['driver_user_id'] != null) ...[
                        const SizedBox(height: 8),
                        SizedBox(
                          width: double.infinity,
                          child: OutlinedButton.icon(
                            onPressed: () => _rateCompletedRide(id),
                            icon: const Icon(Icons.star_rate_rounded),
                            label: const Text('მძღოლის შეფასება'),
                          ),
                        ),
                      ],
                      if (status == 'requested' || status == 'dispatching') ...[
                        const SizedBox(height: 8),
                        SizedBox(
                          width: double.infinity,
                          child: OutlinedButton.icon(
                            onPressed: () => _cancelRideByPassenger(id),
                            icon: const Icon(Icons.close),
                            label: const Text('შეკვეთის გაუქმება'),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: MoonrideColors.danger,
                              side: const BorderSide(color: Color(0x88FF8A8A)),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              );
            }),
          ],
        );
      },
    );
  }

  void _profileNotice(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), backgroundColor: const Color(0xFF09213B)),
    );
  }

  Widget _profileMenuTile({
    required IconData icon,
    required String title,
    required String subtitle,
    VoidCallback? onTap,
    bool available = true,
  }) {
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
      leading: Icon(icon, color: available ? _yellow : MoonrideColors.muted),
      title: Text(title, style: TextStyle(color: available ? const Color(0xFF10243A) : const Color(0xFF8A96A4))),
      subtitle: Text(subtitle, style: const TextStyle(color: Color(0xFF748194), fontSize: 11)),
      trailing: Icon(
        available ? Icons.chevron_right : Icons.lock_outline,
        color: available ? _yellow : MoonrideColors.panelLight,
      ),
      onTap: onTap,
    );
  }

  Future<void> _showPaymentInfo() async {
    await _loadWalletSummary();
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: _panel,
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('გადახდის მეთოდები', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w900)),
              const SizedBox(height: 12),
              const ListTile(
                leading: Icon(Icons.money, color: _yellow),
                title: Text('ნაღდი ფული'),
                subtitle: Text('აქტიურია'),
                trailing: Icon(Icons.check_circle, color: Colors.lightGreenAccent),
              ),
              ListTile(
                leading: const Icon(Icons.account_balance_wallet_outlined, color: _yellow),
                title: const Text('MOONRIDE Wallet'),
                subtitle: Text('ბალანსი: $_walletBalance $_walletCurrency • შევსება მხოლოდ MASTER ADMIN-ის მიერ'),
                trailing: const Icon(Icons.check_circle, color: Colors.lightGreenAccent),
              ),
              const ListTile(
                leading: Icon(Icons.credit_card, color: MoonrideColors.muted),
                title: Text('TBC ბარათი'),
                subtitle: Text('გადახდა ჩაირთვება TBC PSP-ის უსაფრთხო ინტეგრაციის შემდეგ'),
                trailing: Icon(Icons.lock_outline, color: MoonrideColors.muted),
              ),
              const ListTile(
                leading: Icon(Icons.credit_card, color: MoonrideColors.muted),
                title: Text('Bank of Georgia'),
                subtitle: Text('გადახდა ჩაირთვება BOG PSP-ის უსაფრთხო ინტეგრაციის შემდეგ'),
                trailing: Icon(Icons.lock_outline, color: MoonrideColors.muted),
              ),
              ListTile(
                leading: const Icon(Icons.card_giftcard, color: _yellow),
                title: const Text('ლოიალობა'),
                subtitle: Text(_loyaltyProgressLabel),
              ),
              const SizedBox(height: 8),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _openStaffGo() async {
    if (_position == null || _cityId == null) {
      await _getLocation();
    }
    if (!mounted || _position == null || _cityId == null) {
      _profileNotice('ჯერ ჩართე GPS და დაადგინე მომსახურების ქალაქი.');
      return;
    }
    final pickup = _pickupPlace ?? _PlaceResult(
      title: 'ჩემი GPS მდებარეობა',
      address: 'ჩემი მდებარეობა',
      latitude: _position!.latitude,
      longitude: _position!.longitude,
    );
    await Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => StaffGoPassengerPage(
        userId: widget.userId,
        cityId: _cityId!,
        currencyCode: _currency,
        pickupLatitude: pickup.latitude,
        pickupLongitude: pickup.longitude,
        pickupAddress: pickup.address,
      ),
    ));
  }

  Widget _profileTab() {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Center(child: BrandMark(size: 68)),
                const SizedBox(height: 10),
                Center(
                  child: Text(
                    _fullName,
                    style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 20),
                  ),
                ),
                const SizedBox(height: 4),
                const Center(
                  child: Text('მგზავრის ანგარიში', style: TextStyle(color: MoonrideColors.muted)),
                ),
                const Divider(height: 28),
                TextField(
                  controller: _profileNameController,
                  decoration: const InputDecoration(
                    labelText: 'სახელი და გვარი',
                    prefixIcon: Icon(Icons.person_outline),
                  ),
                  textCapitalization: TextCapitalization.words,
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _profilePhoneController,
                  decoration: const InputDecoration(
                    labelText: 'ტელეფონის ნომერი',
                    prefixIcon: Icon(Icons.phone_outlined),
                  ),
                  keyboardType: TextInputType.phone,
                ),
                const SizedBox(height: 10),
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.email_outlined, color: _yellow),
                  title: const Text('ელფოსტა'),
                  subtitle: Text(_profileEmail.isEmpty ? 'არ არის მითითებული' : _profileEmail),
                ),
                const SizedBox(height: 8),
                FilledButton.icon(
                  onPressed: _savingProfile ? null : _saveProfile,
                  icon: _savingProfile
                      ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.save_outlined),
                  label: Text(_savingProfile ? 'ინახება...' : 'პროფილის შენახვა'),
                  style: FilledButton.styleFrom(backgroundColor: _yellow, foregroundColor: _navy),
                ),
                if (_profileMessage != null) ...[
                  const SizedBox(height: 8),
                  Text(_profileMessage!, style: const TextStyle(color: _yellow, fontSize: 12)),
                ],
                const Divider(height: 28),
                Text('ანგარიშის სტატუსი: ' + (_accountStatus == 'active' ? 'აქტიური' : 'შეჩერებული')),
                const SizedBox(height: 8),
                Text('ანგარიშის ID: ' + widget.userId, style: const TextStyle(color: MoonrideColors.muted, fontSize: 11)),
                const SizedBox(height: 6),
                Text('როლი: ' + _role),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                const Icon(Icons.account_balance_wallet_outlined, color: _yellow, size: 28),
                const SizedBox(width: 10),
                const Expanded(child: Text('MOONRIDE Wallet', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 17))),
                Text(_walletBalance.toStringAsFixed(2) + ' ' + _walletCurrency,
                  style: const TextStyle(color: Color(0xFF173D67), fontWeight: FontWeight.w900, fontSize: 17)),
              ]),
              const SizedBox(height: 6),
              Text(_loadingWallet ? 'ბალანსი იტვირთება...' : 'ბალანსი ივსება მხოლოდ MASTER ADMIN-ის მიერ. Wallet განკუთვნილია მხოლოდ საკუთარი მგზავრობისთვის.',
                style: const TextStyle(color: MoonrideColors.muted, fontSize: 11)),
              const Divider(height: 20),
              Row(children: [
                const Icon(Icons.card_giftcard, color: _yellow),
                const SizedBox(width: 8),
                Expanded(child: Text(_loyaltyProgressLabel)),
                IconButton(onPressed: _loadWalletSummary, icon: const Icon(Icons.refresh, color: _yellow), tooltip: 'განახლება'),
              ]),
              if (_walletTransactions.isNotEmpty) ...[
                const Divider(height: 16),
                const Text('ბოლო ოპერაციები', style: TextStyle(fontWeight: FontWeight.bold)),
                for (final transaction in _walletTransactions)
                  ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(
                      transaction['direction'] == 'credit' ? Icons.south_west : Icons.north_east,
                      color: transaction['direction'] == 'credit' ? Colors.lightGreenAccent : _yellow,
                    ),
                    title: Text((transaction['transaction_type'] ?? 'Wallet ოპერაცია').toString()),
                    subtitle: Text((transaction['note'] ?? '').toString()),
                    trailing: Text(
                      (transaction['direction'] == 'credit' ? '+' : '-') +
                        (transaction['amount'] ?? '0').toString() + ' ' +
                        (transaction['currency_code'] ?? _walletCurrency).toString(),
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ),
              ],
            ]),
          ),
        ),
        Card(
          child: Column(
            children: [
              _profileMenuTile(
                icon: Icons.person_outline,
                title: 'პროფილი',
                subtitle: 'პირადი მონაცემების ნახვა და განახლება',
                onTap: () => _profileNotice('პროფილის მონაცემები ზემოთ შეგიძლია შეცვალო.'),
              ),
              const Divider(height: 1),
              _profileMenuTile(
                icon: Icons.credit_card_outlined,
                title: 'გადახდა',
                subtitle: 'ნაღდი და MOONRIDE Wallet; TBC/BOG პროვაიდერის ინტეგრაცია დარჩა',
                onTap: _showPaymentInfo,
              ),
              const Divider(height: 1),
              _profileMenuTile(
                icon: Icons.help_outline,
                title: 'დახმარება',
                subtitle: 'SOS განგაში, 112 და მხარდაჭერის მოთხოვნები',
                onTap: _openSupportCenter,
              ),
              const Divider(height: 1),
              _profileMenuTile(
                icon: Icons.shield_outlined,
                title: 'უსაფრთხოება',
                subtitle: 'SOS და გადაუდებელი ზარი — 112',
                onTap: _callEmergency,
              ),
              const Divider(height: 1),
              _profileMenuTile(
                icon: Icons.location_on_outlined,
                title: 'შენახული მისამართები',
                subtitle: 'მისამართების ანგარიშთან სინქრონიზაცია ჯერ დასამატებელია',
                available: false,
              ),
              const Divider(height: 1),
              _profileMenuTile(
                icon: Icons.settings_outlined,
                title: 'პარამეტრები',
                subtitle: 'ენისა და შეტყობინებების შენახვა ჯერ დასამატებელია',
                available: false,
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: Column(
            children: [
              _profileMenuTile(
                icon: Icons.local_offer_outlined,
                title: 'შეთავაზებები და პრომოკოდები',
                subtitle: 'ყოველ მე-10 დასრულებულ მგზავრობაზე 25% ფასდაკლება; Promo Code შეკვეთისას',
                onTap: _showPaymentInfo,
              ),
              const Divider(height: 1),
              _profileMenuTile(
                icon: Icons.restaurant,
                title: 'MOONRIDE FOOD',
                subtitle: 'დამატებითი სერვისი — სამომავლო მოდული',
                available: false,
              ),
              const Divider(height: 1),
              _profileMenuTile(
                icon: Icons.family_restroom,
                title: 'საოჯახო პროფილი',
                subtitle: 'ოჯახის ანგარიშების მართვა ჯერ დასამატებელია',
                available: false,
              ),
              const Divider(height: 1),
              _profileMenuTile(
                icon: Icons.groups_2_outlined,
                title: 'STAFF GO',
                subtitle: 'კორპორატიული მგზავრობა • ერთი მარშრუტი ან ცალკე ავტომობილები',
                onTap: _openStaffGo,
                available: true,
              ),
              const Divider(height: 1),
              _profileMenuTile(
                icon: Icons.business_outlined,
                title: 'ბიზნეს პროფილი',
                subtitle: 'ორგანიზაციის პროფილის მართვა STAFF GO-ში',
                available: false,
              ),
              const Divider(height: 1),
              _profileMenuTile(
                icon: Icons.directions_car_outlined,
                title: 'გახდი Moonride მძღოლი',
                subtitle: 'მძღოლის ცალკე აპლიკაცია: MDriver',
                onTap: () => _profileNotice('მძღოლის პროფილისთვის გამოიყენე MDriver აპლიკაცია.'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          onPressed: () => Supabase.instance.client.auth.signOut(),
          icon: const Icon(Icons.logout),
          label: const Text('ანგარიშიდან გამოსვლა'),
          style: OutlinedButton.styleFrom(
            foregroundColor: _yellow,
            side: const BorderSide(color: _yellow),
            padding: const EdgeInsets.symmetric(vertical: 14),
          ),
        ),
      ],
    );
  }
}


class _PlaceResult {
  const _PlaceResult({
    required this.title,
    required this.address,
    required this.latitude,
    required this.longitude,
  });

  final String title;
  final String address;
  final double latitude;
  final double longitude;
}

class _QuickDestinationChip extends StatelessWidget {
  const _QuickDestinationChip({
    required this.label,
    required this.icon,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: ActionChip(
        avatar: Icon(icon, size: 16, color: const Color(0xFF173D67)),
        label: Text(
          label,
          style: const TextStyle(
            color: Color(0xFF173D67),
            fontSize: 12,
            fontWeight: FontWeight.w700,
          ),
        ),
        onPressed: onTap,
        backgroundColor: const Color(0xFFF0F4F8),
        side: const BorderSide(color: Color(0xFFE0E7EF)),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    );
  }
}

class _QuoteFare {
  const _QuoteFare({
    required this.categoryCode,
    required this.ratePerKm,
    required this.totalFare,
    required this.currency,
  });

  final String categoryCode;
  final double ratePerKm;
  final double totalFare;
  final String currency;
}

class _Tariff {
  const _Tariff({
    required this.code,
    required this.title,
    required this.seats,
    required this.rate,
    required this.order,
  });

  final String code;
  final String title;
  final int seats;
  final double rate;
  final int order;
}

class _InfoCard extends StatelessWidget {
  const _InfoCard({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Card(
      color: Colors.white,
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Text(
          message,
          textAlign: TextAlign.center,
          style: const TextStyle(
            color: Color(0xFF526277),
            height: 1.45,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }
}

class _SetupNotice extends StatelessWidget {
  const _SetupNotice({required this.title, required this.message});

  final String title;
  final String message;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const BrandMark(size: 72),
              const SizedBox(height: 18),
              Text(title, textAlign: TextAlign.center),
              const SizedBox(height: 8),
              Text(
                message,
                textAlign: TextAlign.center,
                style: const TextStyle(color: MoonrideColors.muted),
              ),
            ],
          ),
        ),
      ),
    );
  }
}