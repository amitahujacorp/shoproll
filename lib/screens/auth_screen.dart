import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../services/auth_service.dart';
import '../services/locale_service.dart';

class AuthScreen extends StatefulWidget {
  final VoidCallback onAuthenticated;

  const AuthScreen({super.key, required this.onAuthenticated});

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  static const Color _teal = Color(0xFF0B5E58);
  static const Color _navy = Color(0xFF1E3A5F);
  static const Color _surfaceBorder = Color(0xFFD6E2DF);
  static const String _kSavedUsernameKey = 'shoproll_last_username';

  final AuthService _authService = AuthService();

  bool _isRegisterMode = false;
  bool _busy = false;
  String? _statusMessage;
  bool _statusIsError = false;
  bool _editingRememberedLogin = false;

  final _loginStoreCodeCtrl = TextEditingController();
  final _loginUsernameCtrl = TextEditingController();
  final _loginPinCtrl = TextEditingController();

  final _setupKeyCtrl = TextEditingController();
  final _storeNameCtrl = TextEditingController();
  final _regStoreCodeCtrl = TextEditingController();
  final _addressCtrl = TextEditingController();
  final _ownerNameCtrl = TextEditingController();
  final _regUsernameCtrl = TextEditingController();
  final _mobileCtrl = TextEditingController();
  final _regPinCtrl = TextEditingController();

  double _lat = 23.8388;
  double _lng = 78.7378;
  bool _gpsCaptured = false;
  int _shiftStartHour = 10;
  int _shiftStartMinute = 0;
  int _shiftEndHour = 21;
  int _shiftEndMinute = 0;

  String _tr(String en, String hi) => appLocaleController.tr(en, hi);

  @override
  void initState() {
    super.initState();
    _loadRememberedLogin();
  }

  Future<void> _loadRememberedLogin() async {
    final lastCode = await _authService.getLastStoreCode();
    String lastUser = '';
    try {
      final prefs = await SharedPreferences.getInstance();
      lastUser = prefs.getString(_kSavedUsernameKey) ?? '';
    } catch (_) {}

    if (!mounted) return;
    setState(() {
      if (_loginStoreCodeCtrl.text.trim().isEmpty && lastCode.isNotEmpty) {
        _loginStoreCodeCtrl.text = lastCode;
      }
      if (_loginUsernameCtrl.text.trim().isEmpty && lastUser.isNotEmpty) {
        _loginUsernameCtrl.text = lastUser;
      }
      _editingRememberedLogin =
          _loginStoreCodeCtrl.text.trim().isEmpty ||
          _loginUsernameCtrl.text.trim().isEmpty;
    });
  }

  Future<void> _saveRememberedLogin(String storeCode, String username) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_kSavedUsernameKey, username.trim().toLowerCase());
    } catch (_) {}
    if (storeCode.trim().isNotEmpty) {
      await _authService.getLastStoreCode();
    }
  }

  @override
  void dispose() {
    _loginStoreCodeCtrl.dispose();
    _loginUsernameCtrl.dispose();
    _loginPinCtrl.dispose();
    _setupKeyCtrl.dispose();
    _storeNameCtrl.dispose();
    _regStoreCodeCtrl.dispose();
    _addressCtrl.dispose();
    _ownerNameCtrl.dispose();
    _regUsernameCtrl.dispose();
    _mobileCtrl.dispose();
    _regPinCtrl.dispose();
    super.dispose();
  }

  Future<void> _handleSignIn() async {
    setState(() {
      _busy = true;
      _statusMessage = null;
    });

    final res = await _authService.signInEmployee(
      storeCode: _loginStoreCodeCtrl.text,
      username: _loginUsernameCtrl.text,
      pin: _loginPinCtrl.text,
    );

    if (!mounted) return;
    setState(() {
      _busy = false;
      _statusMessage = res.message;
      _statusIsError = !res.success;
    });

    if (res.success) {
      await _saveRememberedLogin(
        _loginStoreCodeCtrl.text,
        _loginUsernameCtrl.text,
      );
      widget.onAuthenticated();
    }
  }

  Future<void> _handleRegisterStore() async {
    if (_storeNameCtrl.text.trim().isEmpty ||
        _ownerNameCtrl.text.trim().isEmpty) {
      setState(() {
        _statusMessage = 'Please enter Store Name and Owner Full Name.';
        _statusIsError = true;
      });
      return;
    }

    setState(() {
      _busy = true;
      _statusMessage = null;
    });

    final res = await _authService.registerStoreWithAdmin(
      setupKey: _setupKeyCtrl.text,
      storeName: _storeNameCtrl.text,
      storeCode: _regStoreCodeCtrl.text,
      address: _addressCtrl.text,
      latitude: _lat,
      longitude: _lng,
      ownerName: _ownerNameCtrl.text,
      username: _regUsernameCtrl.text,
      mobileNumber: _mobileCtrl.text,
      pin: _regPinCtrl.text,
      payrollType: 'monthly',
      shiftStartHour: _shiftStartHour,
      shiftStartMinute: _shiftStartMinute,
      shiftEndHour: _shiftEndHour,
      shiftEndMinute: _shiftEndMinute,
    );

    if (!mounted) return;
    setState(() {
      _busy = false;
      _statusMessage = res.message;
      _statusIsError = !res.success;
    });

    if (res.success) {
      await _saveRememberedLogin(
        _regStoreCodeCtrl.text,
        _regUsernameCtrl.text,
      );
      widget.onAuthenticated();
    }
  }

  Future<void> _captureGps() async {
    setState(() => _busy = true);
    try {
      LocationPermission perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) {
        perm = await Geolocator.requestPermission();
      }
      if (perm == LocationPermission.denied ||
          perm == LocationPermission.deniedForever) {
        if (!mounted) return;
        setState(() {
          _busy = false;
          _statusMessage =
              'Location permission denied. You can set GPS later in Store Settings.';
          _statusIsError = true;
        });
        return;
      }

      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
        ),
      );
      if (!mounted) return;
      setState(() {
        _lat = pos.latitude;
        _lng = pos.longitude;
        _gpsCaptured = true;
        _busy = false;
        _statusMessage =
            'Store GPS captured (${_lat.toStringAsFixed(5)}, ${_lng.toStringAsFixed(5)}).';
        _statusIsError = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _statusMessage = 'Could not read GPS: $e';
        _statusIsError = true;
      });
    }
  }

  Future<TimeOfDay?> _pickTime24(BuildContext ctx, TimeOfDay initial) {
    return showTimePicker(
      context: ctx,
      initialTime: initial,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
        child: child ?? const SizedBox.shrink(),
      ),
    );
  }

  void _openForgotAdminPinDialog() {
    final codeCtrl = TextEditingController(text: _loginStoreCodeCtrl.text);
    final userCtrl = TextEditingController(text: _loginUsernameCtrl.text);
    final keyCtrl = TextEditingController();
    final newPinCtrl = TextEditingController();
    bool resetting = false;

    showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Row(
            children: [
              const Expanded(child: Text('Reset Admin PIN')),
              IconButton(
                icon: const Icon(Icons.close_rounded),
                onPressed: () => Navigator.of(ctx).pop(),
              ),
            ],
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  controller: codeCtrl,
                  textCapitalization: TextCapitalization.characters,
                  decoration: const InputDecoration(
                    labelText: 'Store Code (e.g. WEARWELL)',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: userCtrl,
                  textCapitalization: TextCapitalization.none,
                  autocorrect: false,
                  decoration: const InputDecoration(
                    labelText: 'Admin Username',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: keyCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Master Setup Key',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: newPinCtrl,
                  keyboardType: TextInputType.number,
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(6),
                  ],
                  decoration: const InputDecoration(
                    labelText: 'New 4–6 Digit PIN',
                    border: OutlineInputBorder(),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: resetting
                  ? null
                  : () async {
                      setDialogState(() => resetting = true);
                      final res =
                          await _authService.recoverAdminPinWithSetupKey(
                        storeCode: codeCtrl.text,
                        username: userCtrl.text,
                        setupKey: keyCtrl.text,
                        newPin: newPinCtrl.text,
                      );
                      if (!ctx.mounted) return;
                      setDialogState(() => resetting = false);
                      if (res.success) {
                        Navigator.of(ctx).pop();
                        if (!mounted) return;
                        setState(() {
                          _loginStoreCodeCtrl.text =
                              codeCtrl.text.trim().toUpperCase();
                          _loginUsernameCtrl.text =
                              userCtrl.text.trim().toLowerCase();
                          _loginPinCtrl.text = newPinCtrl.text.trim();
                          _statusMessage = res.message;
                          _statusIsError = false;
                        });
                      } else {
                        ScaffoldMessenger.of(ctx).showSnackBar(
                          SnackBar(
                            content: Text(res.message),
                            backgroundColor: Colors.red.shade700,
                          ),
                        );
                      }
                    },
              child: Text(resetting ? 'Updating...' : 'Update PIN'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<Locale>(
      valueListenable: appLocaleController,
      builder: (context, locale, _) {
        final isHindi = locale.languageCode == 'hi';
        final hasRemembered = _loginStoreCodeCtrl.text.trim().isNotEmpty &&
            _loginUsernameCtrl.text.trim().isNotEmpty;

        return Scaffold(
          appBar: AppBar(
            backgroundColor: Colors.transparent,
            elevation: 0,
            actions: [
              TextButton(
                onPressed: () => appLocaleController.toggleLanguage(),
                child: Text(
                  isHindi ? 'EN' : 'हिं',
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    color: _teal,
                  ),
                ),
              ),
            ],
          ),
          body: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 440),
                child: Container(
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(22),
                    border: Border.all(color: _surfaceBorder),
                    boxShadow: [
                      BoxShadow(
                        color: _teal.withValues(alpha: 0.08),
                        blurRadius: 20,
                        offset: const Offset(0, 8),
                      ),
                    ],
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Container(
                        padding: const EdgeInsets.fromLTRB(20, 24, 20, 22),
                        decoration: const BoxDecoration(
                          gradient: LinearGradient(
                            colors: [_teal, _navy],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                          borderRadius: BorderRadius.vertical(
                            top: Radius.circular(21),
                          ),
                        ),
                        child: Column(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.16),
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(
                                Icons.storefront_rounded,
                                size: 36,
                                color: Colors.white,
                              ),
                            ),
                            const SizedBox(height: 10),
                            const Text(
                              'ShopRoll',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 24,
                                fontWeight: FontWeight.bold,
                                color: Colors.white,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              _isRegisterMode
                                  ? _tr('Register New Store & Admin',
                                      'नया स्टोर और एडमिन पंजीकरण')
                                  : _tr('Store Attendance & Payroll Login',
                                      'स्टोर हाज़िरी और वेतन लॉगिन'),
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                fontSize: 12.5,
                                color: Colors.white70,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.all(22),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            if (_statusMessage != null) ...[
                              Container(
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: _statusIsError
                                      ? Colors.red.shade50
                                      : const Color(0xFFE6F4F1),
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                    color: _statusIsError
                                        ? Colors.red.shade300
                                        : _teal,
                                  ),
                                ),
                                child: Text(
                                  _statusMessage!,
                                  style: TextStyle(
                                    fontSize: 13,
                                    color: _statusIsError
                                        ? Colors.red.shade900
                                        : _teal,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 14),
                            ],
                            if (!_isRegisterMode) ...[
                              if (hasRemembered && !_editingRememberedLogin)
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 12, vertical: 10),
                                  margin: const EdgeInsets.only(bottom: 12),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFE6F4F1),
                                    borderRadius: BorderRadius.circular(12),
                                    border:
                                        Border.all(color: _surfaceBorder),
                                  ),
                                  child: Row(
                                    children: [
                                      const Icon(Icons.storefront_rounded,
                                          size: 18, color: _teal),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: InkWell(
                                          onTap: () => setState(() =>
                                              _editingRememberedLogin = true),
                                          child: Text(
                                            '${_loginStoreCodeCtrl.text.trim().toUpperCase()} • @${_loginUsernameCtrl.text.trim().toLowerCase()}',
                                            style: const TextStyle(
                                              fontSize: 13,
                                              fontWeight: FontWeight.w700,
                                              color: _navy,
                                            ),
                                          ),
                                        ),
                                      ),
                                      TextButton(
                                        onPressed: () => setState(() =>
                                            _editingRememberedLogin = true),
                                        child: Text(_tr('Change', 'बदलें')),
                                      ),
                                    ],
                                  ),
                                )
                              else ...[
                                TextField(
                                  controller: _loginStoreCodeCtrl,
                                  textCapitalization:
                                      TextCapitalization.characters,
                                  decoration: InputDecoration(
                                    labelText: _tr('Store Code (e.g. WEARWELL)',
                                        'स्टोर कोड (जैसे WEARWELL)'),
                                    prefixIcon: const Icon(Icons.tag_rounded),
                                    border: const OutlineInputBorder(),
                                  ),
                                ),
                                const SizedBox(height: 12),
                                TextField(
                                  controller: _loginUsernameCtrl,
                                  textCapitalization: TextCapitalization.none,
                                  autocorrect: false,
                                  decoration: InputDecoration(
                                    labelText: _tr('Username', 'यूज़रनेम'),
                                    prefixIcon: const Icon(
                                        Icons.person_outline_rounded),
                                    border: const OutlineInputBorder(),
                                  ),
                                ),
                                const SizedBox(height: 12),
                              ],
                              TextField(
                                controller: _loginPinCtrl,
                                obscureText: true,
                                keyboardType: TextInputType.number,
                                inputFormatters: [
                                  FilteringTextInputFormatter.digitsOnly,
                                  LengthLimitingTextInputFormatter(6),
                                ],
                                onSubmitted: (_) =>
                                    _busy ? null : _handleSignIn(),
                                decoration: InputDecoration(
                                  labelText: _tr('4–6 Digit PIN', '4–6 अंकों का PIN'),
                                  prefixIcon:
                                      const Icon(Icons.lock_outline_rounded),
                                  border: const OutlineInputBorder(),
                                ),
                              ),
                              const SizedBox(height: 18),
                              FilledButton(
                                onPressed: _busy ? null : _handleSignIn,
                                style: FilledButton.styleFrom(
                                  minimumSize: const Size.fromHeight(48),
                                ),
                                child: Text(
                                  _busy
                                      ? _tr('Signing In...', 'लॉगिन हो रहा है...')
                                      : _tr('Sign In', 'साइन इन'),
                                  style: const TextStyle(
                                      fontSize: 16, fontWeight: FontWeight.bold),
                                ),
                              ),
                              const SizedBox(height: 10),
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  TextButton(
                                    onPressed: _busy
                                        ? null
                                        : _openForgotAdminPinDialog,
                                    child: Text(_tr('Forgot Admin PIN?',
                                        'एडमिन PIN भूल गए?')),
                                  ),
                                  TextButton(
                                    onPressed: _busy
                                        ? null
                                        : () => setState(() {
                                              _isRegisterMode = true;
                                              _statusMessage = null;
                                            }),
                                    child: Text(_tr('Register New Store',
                                        'नया स्टोर जोड़ें')),
                                  ),
                                ],
                              ),
                            ] else ...[
                              TextField(
                                controller: _setupKeyCtrl,
                                decoration: const InputDecoration(
                                  labelText: 'Master Setup Key *',
                                  border: OutlineInputBorder(),
                                ),
                              ),
                              const SizedBox(height: 10),
                              TextField(
                                controller: _storeNameCtrl,
                                textCapitalization: TextCapitalization.words,
                                decoration: const InputDecoration(
                                  labelText: 'Store Name (e.g. Wear Well) *',
                                  border: OutlineInputBorder(),
                                ),
                              ),
                              const SizedBox(height: 10),
                              TextField(
                                controller: _regStoreCodeCtrl,
                                textCapitalization:
                                    TextCapitalization.characters,
                                decoration: const InputDecoration(
                                  labelText: 'Store Code (e.g. WEARWELL) *',
                                  border: OutlineInputBorder(),
                                ),
                              ),
                              const SizedBox(height: 10),
                              TextField(
                                controller: _addressCtrl,
                                decoration: const InputDecoration(
                                  labelText: 'Store Address',
                                  border: OutlineInputBorder(),
                                ),
                              ),
                              const SizedBox(height: 10),
                              OutlinedButton.icon(
                                onPressed: _busy ? null : _captureGps,
                                icon: Icon(
                                  _gpsCaptured
                                      ? Icons.check_circle_rounded
                                      : Icons.my_location_rounded,
                                ),
                                label: Text(
                                  _gpsCaptured
                                      ? 'GPS Captured (${_lat.toStringAsFixed(4)}, ${_lng.toStringAsFixed(4)})'
                                      : 'Capture Store GPS Location',
                                ),
                              ),
                              const SizedBox(height: 10),
                              TextField(
                                controller: _ownerNameCtrl,
                                textCapitalization: TextCapitalization.words,
                                decoration: const InputDecoration(
                                  labelText: 'Admin Full Name *',
                                  border: OutlineInputBorder(),
                                ),
                              ),
                              const SizedBox(height: 10),
                              Row(
                                children: [
                                  Expanded(
                                    child: TextField(
                                      controller: _regUsernameCtrl,
                                      textCapitalization: TextCapitalization.none,
                                      autocorrect: false,
                                      decoration: const InputDecoration(
                                        labelText: 'Admin Username *',
                                        border: OutlineInputBorder(),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: TextField(
                                      controller: _regPinCtrl,
                                      keyboardType: TextInputType.number,
                                      inputFormatters: [
                                        FilteringTextInputFormatter.digitsOnly,
                                        LengthLimitingTextInputFormatter(6),
                                      ],
                                      decoration: const InputDecoration(
                                        labelText: 'Admin PIN (4–6) *',
                                        border: OutlineInputBorder(),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 10),
                              TextField(
                                controller: _mobileCtrl,
                                keyboardType: TextInputType.phone,
                                decoration: const InputDecoration(
                                  labelText: 'Admin Mobile Number',
                                  border: OutlineInputBorder(),
                                ),
                              ),
                              const SizedBox(height: 10),
                              Row(
                                children: [
                                  Expanded(
                                    child: OutlinedButton(
                                      onPressed: () async {
                                        final p = await _pickTime24(
                                          context,
                                          TimeOfDay(
                                              hour: _shiftStartHour,
                                              minute: _shiftStartMinute),
                                        );
                                        if (p != null && mounted) {
                                          setState(() {
                                            _shiftStartHour = p.hour;
                                            _shiftStartMinute = p.minute;
                                          });
                                        }
                                      },
                                      child: Text(
                                          'Open: ${_shiftStartHour.toString().padLeft(2, '0')}:${_shiftStartMinute.toString().padLeft(2, '0')}'),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: OutlinedButton(
                                      onPressed: () async {
                                        final p = await _pickTime24(
                                          context,
                                          TimeOfDay(
                                              hour: _shiftEndHour,
                                              minute: _shiftEndMinute),
                                        );
                                        if (p != null && mounted) {
                                          setState(() {
                                            _shiftEndHour = p.hour;
                                            _shiftEndMinute = p.minute;
                                          });
                                        }
                                      },
                                      child: Text(
                                          'Close: ${_shiftEndHour.toString().padLeft(2, '0')}:${_shiftEndMinute.toString().padLeft(2, '0')}'),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 16),
                              FilledButton(
                                onPressed: _busy ? null : _handleRegisterStore,
                                style: FilledButton.styleFrom(
                                  minimumSize: const Size.fromHeight(48),
                                ),
                                child: Text(
                                  _busy ? 'Creating Store...' : 'Register Store',
                                  style: const TextStyle(
                                      fontSize: 16, fontWeight: FontWeight.bold),
                                ),
                              ),
                              const SizedBox(height: 8),
                              TextButton(
                                onPressed: _busy
                                    ? null
                                    : () => setState(() {
                                          _isRegisterMode = false;
                                          _statusMessage = null;
                                        }),
                                child: const Text('Back to Sign In'),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
