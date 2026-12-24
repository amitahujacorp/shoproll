import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../services/auth_service.dart';

class AuthScreen extends StatefulWidget {
  final VoidCallback onAuthenticated;

  const AuthScreen({super.key, required this.onAuthenticated});

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final AuthService _authService = AuthService();

  bool _isRegisterMode = false;
  bool _busy = false;
  String? _errorText;

  // Login controllers
  final _loginStoreCodeCtrl = TextEditingController();
  final _loginUsernameCtrl = TextEditingController();
  final _loginPinCtrl = TextEditingController();

  // Register controllers
  final _setupKeyCtrl = TextEditingController();
  final _storeNameCtrl = TextEditingController();
  final _regStoreCodeCtrl = TextEditingController();
  final _ownerNameCtrl = TextEditingController();
  final _regUsernameCtrl = TextEditingController();
  final _regPinCtrl = TextEditingController();
  final _contactCtrl = TextEditingController();
  final _addressCtrl = TextEditingController();

  @override
  void dispose() {
    _loginStoreCodeCtrl.dispose();
    _loginUsernameCtrl.dispose();
    _loginPinCtrl.dispose();
    _setupKeyCtrl.dispose();
    _storeNameCtrl.dispose();
    _regStoreCodeCtrl.dispose();
    _ownerNameCtrl.dispose();
    _regUsernameCtrl.dispose();
    _regPinCtrl.dispose();
    _contactCtrl.dispose();
    _addressCtrl.dispose();
    super.dispose();
  }

  Future<void> _handleLogin() async {
    setState(() {
      _busy = true;
      _errorText = null;
    });

    final res = await _authService.signInEmployee(
      storeCode: _loginStoreCodeCtrl.text,
      username: _loginUsernameCtrl.text,
      pin: _loginPinCtrl.text,
    );

    if (!mounted) return;
    setState(() => _busy = false);

    if (res.success) {
      widget.onAuthenticated();
    } else {
      setState(() => _errorText = res.message);
    }
  }

  Future<void> _handleRegisterStore() async {
    setState(() {
      _busy = true;
      _errorText = null;
    });

    final res = await _authService.registerStoreWithAdmin(
      setupKey: _setupKeyCtrl.text,
      storeName: _storeNameCtrl.text,
      storeCode: _regStoreCodeCtrl.text,
      ownerName: _ownerNameCtrl.text,
      adminUsername: _regUsernameCtrl.text,
      adminPin: _regPinCtrl.text,
      contactNumber: _contactCtrl.text,
      address: _addressCtrl.text,
    );

    if (!mounted) return;
    setState(() => _busy = false);

    if (res.success) {
      widget.onAuthenticated();
    } else {
      setState(() => _errorText = res.message);
    }
  }

  void _openAdminRecoveryDialog() {
    final codeCtrl = TextEditingController(text: _loginStoreCodeCtrl.text);
    final userCtrl = TextEditingController(text: _loginUsernameCtrl.text);
    final keyCtrl = TextEditingController();
    final newPinCtrl = TextEditingController();
    bool saving = false;

    showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Row(
            children: [
              const Expanded(child: Text('Recover Admin PIN')),
              IconButton(
                icon: const Icon(Icons.close_rounded),
                onPressed: () => Navigator.of(ctx).pop(),
              ),
            ],
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'Enter your Store Code, Admin Username, and Master Setup Key to set a new PIN.',
                  style: TextStyle(fontSize: 12, color: Colors.black54),
                ),
                const SizedBox(height: 12),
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
                  decoration: const InputDecoration(
                    labelText: 'Admin Username',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: keyCtrl,
                  obscureText: true,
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
                    labelText: 'New 4–6 Digit Admin PIN',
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
              onPressed: saving
                  ? null
                  : () async {
                      setDialogState(() => saving = true);
                      final err =
                          await _authService.recoverAdminPinWithSetupKey(
                        storeCode: codeCtrl.text,
                        username: userCtrl.text,
                        setupKey: keyCtrl.text,
                        newPin: newPinCtrl.text,
                      );
                      if (!ctx.mounted) return;
                      setDialogState(() => saving = false);

                     if (err != null) {
                        ScaffoldMessenger.of(ctx).showSnackBar(
                          SnackBar(
                            content: Text(err),
                            backgroundColor: Colors.red.shade700,
                          ),
                        );
                      } else {
                        final messenger = ScaffoldMessenger.of(ctx);
                        Navigator.of(ctx).pop();
                        _loginStoreCodeCtrl.text =
                            codeCtrl.text.trim().toUpperCase();
                        _loginUsernameCtrl.text =
                            userCtrl.text.trim().toLowerCase();
                        _loginPinCtrl.text = newPinCtrl.text.trim();
                        messenger.showSnackBar(
                          SnackBar(
                            content: const Text(
                                'Admin PIN updated! Tap Sign In now.'),
                            backgroundColor: Colors.teal.shade700,
                          ),
                        );
                      }
                    },
              child: Text(saving ? 'Updating...' : 'Reset Admin PIN'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF1F5F4),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Card(
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(18),
                  side: const BorderSide(color: Color(0xFFDCE5E2)),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Icon(
                        Icons.storefront_rounded,
                        size: 46,
                        color: Color(0xFF0B5E58),
                      ),
                      const SizedBox(height: 10),
                      const Text(
                        'ShopRoll',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF0B5E58),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        _isRegisterMode
                            ? 'Create New Store & Admin Account'
                            : 'Store Attendance & Payroll Login',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 13,
                          color: Colors.black54,
                        ),
                      ),
                      const SizedBox(height: 20),
                      if (_errorText != null) ...[
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: Colors.red.shade50,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: Colors.red.shade200),
                          ),
                          child: Text(
                            _errorText!,
                            style: TextStyle(
                              color: Colors.red.shade800,
                              fontSize: 13,
                            ),
                          ),
                        ),
                        const SizedBox(height: 14),
                      ],
                      if (!_isRegisterMode) ...[
                        TextField(
                          controller: _loginStoreCodeCtrl,
                          textCapitalization: TextCapitalization.characters,
                          decoration: const InputDecoration(
                            labelText: 'Store Code (e.g. WEARWELL)',
                            prefixIcon: Icon(Icons.tag_rounded),
                            border: OutlineInputBorder(),
                          ),
                        ),
                        const SizedBox(height: 12),
                        TextField(
                          controller: _loginUsernameCtrl,
                          autocorrect: false,
                          decoration: const InputDecoration(
                            labelText: 'Username',
                            prefixIcon: Icon(Icons.person_outline_rounded),
                            border: OutlineInputBorder(),
                          ),
                        ),
                        const SizedBox(height: 12),
                        TextField(
                          controller: _loginPinCtrl,
                          obscureText: true,
                          keyboardType: TextInputType.number,
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly,
                            LengthLimitingTextInputFormatter(6),
                          ],
                          decoration: const InputDecoration(
                            labelText: '4–6 Digit PIN',
                            prefixIcon: Icon(Icons.lock_outline_rounded),
                            border: OutlineInputBorder(),
                          ),
                        ),
                        const SizedBox(height: 18),
                        FilledButton(
                          onPressed: _busy ? null : _handleLogin,
                          style: FilledButton.styleFrom(
                            minimumSize: const Size.fromHeight(50),
                          ),
                          child: Text(
                            _busy ? 'Signing In...' : 'Sign In',
                            style: const TextStyle(fontSize: 16),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            TextButton(
                              onPressed: _busy
                                  ? null
                                  : _openAdminRecoveryDialog,
                              child: const Text(
                                'Forgot Admin PIN?',
                                style: TextStyle(fontSize: 12),
                              ),
                            ),
                            TextButton(
                              onPressed: _busy
                                  ? null
                                  : () => setState(() {
                                        _isRegisterMode = true;
                                        _errorText = null;
                                      }),
                              child: const Text(
                                'Register New Store',
                                style: TextStyle(fontSize: 12),
                              ),
                            ),
                          ],
                        ),
                      ] else ...[
                        TextField(
                          controller: _setupKeyCtrl,
                          obscureText: true,
                          decoration: const InputDecoration(
                            labelText: 'Master Setup Key',
                            prefixIcon: Icon(Icons.vpn_key_outlined),
                            border: OutlineInputBorder(),
                          ),
                        ),
                        const SizedBox(height: 10),
                        TextField(
                          controller: _storeNameCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Store Name (e.g. Wear Well)',
                            prefixIcon: Icon(Icons.store_outlined),
                            border: OutlineInputBorder(),
                          ),
                        ),
                        const SizedBox(height: 10),
                        TextField(
                          controller: _regStoreCodeCtrl,
                          textCapitalization: TextCapitalization.characters,
                          decoration: const InputDecoration(
                            labelText: 'Unique Store Code (e.g. WEARWELL)',
                            prefixIcon: Icon(Icons.tag_rounded),
                            border: OutlineInputBorder(),
                          ),
                        ),
                        const SizedBox(height: 10),
                        TextField(
                          controller: _ownerNameCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Owner / Admin Full Name',
                            prefixIcon: Icon(Icons.badge_outlined),
                            border: OutlineInputBorder(),
                          ),
                        ),
                        const SizedBox(height: 10),
                        TextField(
                          controller: _regUsernameCtrl,
                          autocorrect: false,
                          decoration: const InputDecoration(
                            labelText: 'Admin Username (e.g. amit)',
                            prefixIcon: Icon(Icons.person_outline_rounded),
                            border: OutlineInputBorder(),
                          ),
                        ),
                        const SizedBox(height: 10),
                        TextField(
                          controller: _regPinCtrl,
                          obscureText: true,
                          keyboardType: TextInputType.number,
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly,
                            LengthLimitingTextInputFormatter(6),
                          ],
                          decoration: const InputDecoration(
                            labelText: 'Admin 4–6 Digit PIN',
                            prefixIcon: Icon(Icons.lock_outline_rounded),
                            border: OutlineInputBorder(),
                          ),
                        ),
                        const SizedBox(height: 10),
                        TextField(
                          controller: _contactCtrl,
                          keyboardType: TextInputType.phone,
                          decoration: const InputDecoration(
                            labelText: 'Contact Number (Optional)',
                            prefixIcon: Icon(Icons.phone_outlined),
                            border: OutlineInputBorder(),
                          ),
                        ),
                        const SizedBox(height: 10),
                        TextField(
                          controller: _addressCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Store Address (Optional)',
                            prefixIcon: Icon(Icons.location_on_outlined),
                            border: OutlineInputBorder(),
                          ),
                        ),
                        const SizedBox(height: 16),
                        FilledButton(
                          onPressed: _busy ? null : _handleRegisterStore,
                          style: FilledButton.styleFrom(
                            minimumSize: const Size.fromHeight(50),
                          ),
                          child: Text(
                            _busy ? 'Creating Store...' : 'Create Store & Admin',
                            style: const TextStyle(fontSize: 16),
                          ),
                        ),
                        const SizedBox(height: 8),
                        TextButton(
                          onPressed: _busy
                              ? null
                              : () => setState(() {
                                    _isRegisterMode = false;
                                    _errorText = null;
                                  }),
                          child: const Text('Back to Employee / Admin Login'),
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
