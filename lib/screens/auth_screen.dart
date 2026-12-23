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
  bool _isLoading = false;
  bool _obscurePin = true;
  bool _obscureSetupKey = true;

  // Sign-In Controllers
  final _loginStoreCodeCtrl = TextEditingController();
  final _loginUsernameCtrl = TextEditingController();
  final _loginPinCtrl = TextEditingController();

  // Register Store Controllers
  final _setupKeyCtrl = TextEditingController();
  final _regStoreCodeCtrl = TextEditingController();
  final _regStoreNameCtrl = TextEditingController();
  final _regAddressCtrl = TextEditingController();
  final _regOwnerNameCtrl = TextEditingController();
  final _regUsernameCtrl = TextEditingController();
  final _regMobileCtrl = TextEditingController();
  final _regPinCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _loadSavedHints();
  }

  Future<void> _loadSavedHints() async {
    final hints = await _authService.getSavedLoginHints();
    if (!mounted) return;
    setState(() {
      if ((hints['storeCode'] ?? '').isNotEmpty) {
        _loginStoreCodeCtrl.text = hints['storeCode']!;
      }
      if ((hints['username'] ?? '').isNotEmpty) {
        _loginUsernameCtrl.text = hints['username']!;
      }
    });
  }

  @override
  void dispose() {
    _loginStoreCodeCtrl.dispose();
    _loginUsernameCtrl.dispose();
    _loginPinCtrl.dispose();
    _setupKeyCtrl.dispose();
    _regStoreCodeCtrl.dispose();
    _regStoreNameCtrl.dispose();
    _regAddressCtrl.dispose();
    _regOwnerNameCtrl.dispose();
    _regUsernameCtrl.dispose();
    _regMobileCtrl.dispose();
    _regPinCtrl.dispose();
    super.dispose();
  }

  void _showStatusBanner(String message, {bool isError = true}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError ? Colors.red.shade700 : Colors.teal.shade700,
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 5),
      ),
    );
  }

  Future<void> _handleSignIn() async {
    if (_isLoading) return;
    setState(() => _isLoading = true);

    final res = await _authService.signIn(
      storeCode: _loginStoreCodeCtrl.text,
      username: _loginUsernameCtrl.text,
      pin: _loginPinCtrl.text,
    );

    if (!mounted) return;
    setState(() => _isLoading = false);

    if (res.status == LoginOutcomeStatus.success) {
      widget.onAuthenticated();
    } else if (res.status == LoginOutcomeStatus.pendingDeviceApproval) {
      _showInfoDialog(
        title: 'Device Approval Pending',
        icon: Icons.phonelink_lock_rounded,
        iconColor: Colors.orange.shade700,
        message: res.message,
      );
    } else if (res.status == LoginOutcomeStatus.deviceMismatch) {
      _showInfoDialog(
        title: 'Unrecognized Phone Blocked',
        icon: Icons.security_rounded,
        iconColor: Colors.red.shade700,
        message: res.message,
      );
    } else {
      _showStatusBanner(res.message, isError: true);
    }
  }

  Future<void> _handleCreateStore() async {
    if (_isLoading) return;

    if (_setupKeyCtrl.text.trim().isEmpty ||
        _regStoreCodeCtrl.text.trim().isEmpty ||
        _regStoreNameCtrl.text.trim().isEmpty ||
        _regOwnerNameCtrl.text.trim().isEmpty ||
        _regUsernameCtrl.text.trim().isEmpty ||
        _regPinCtrl.text.trim().isEmpty) {
      _showStatusBanner('Please fill in all required fields marked with *');
      return;
    }

    setState(() => _isLoading = true);

    final res = await _authService.createStoreAndAdmin(
      setupKey: _setupKeyCtrl.text,
      storeCode: _regStoreCodeCtrl.text,
      storeName: _regStoreNameCtrl.text,
      address: _regAddressCtrl.text,
      ownerName: _regOwnerNameCtrl.text,
      username: _regUsernameCtrl.text,
      mobileNumber: _regMobileCtrl.text,
      pin: _regPinCtrl.text,
    );

    if (!mounted) return;
    setState(() => _isLoading = false);

    if (res.status == LoginOutcomeStatus.success) {
      _showStatusBanner(res.message, isError: false);
      widget.onAuthenticated();
    } else {
      _showStatusBanner(res.message, isError: true);
    }
  }

  void _showInfoDialog({
    required String title,
    required IconData icon,
    required Color iconColor,
    required String message,
  }) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        icon: Icon(icon, size: 42, color: iconColor),
        title: Text(title, textAlign: TextAlign.center),
        content: Text(message, textAlign: TextAlign.center),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF4F7F6),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Card(
                elevation: 2,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Icon(
                        Icons.storefront_rounded,
                        size: 48,
                        color: Color(0xFF0F766E),
                      ),
                      const SizedBox(height: 10),
                      const Text(
                        'ShopRoll',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 26,
                          fontWeight: FontWeight.bold,
                          letterSpacing: -0.5,
                        ),
                      ),
                      const SizedBox(height: 4),
                      const Text(
                        'Retail Attendance & Payroll System',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 13, color: Colors.black54),
                      ),
                      const SizedBox(height: 20),
                      SegmentedButton<bool>(
                        segments: const [
                          ButtonSegment<bool>(
                            value: false,
                            label: Text('Staff / Admin Login'),
                            icon: Icon(Icons.login_rounded, size: 18),
                          ),
                          ButtonSegment<bool>(
                            value: true,
                            label: Text('New Store'),
                            icon: Icon(Icons.add_business_rounded, size: 18),
                          ),
                        ],
                        selected: {_isRegisterMode},
                        onSelectionChanged: _isLoading
                            ? null
                            : (set) => setState(() => _isRegisterMode = set.first),
                      ),
                      const SizedBox(height: 22),
                      if (!_isRegisterMode)
                        _buildSignInForm()
                      else
                        _buildCreateStoreForm(),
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

  Widget _buildSignInForm() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: _loginStoreCodeCtrl,
          textCapitalization: TextCapitalization.characters,
          decoration: const InputDecoration(
            labelText: 'Store Code',
            hintText: 'e.g. WEARWELL',
            prefixIcon: Icon(Icons.store_outlined),
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 14),
        TextField(
          controller: _loginUsernameCtrl,
          autocorrect: false,
          decoration: const InputDecoration(
            labelText: 'Username',
            hintText: 'e.g. amit',
            prefixIcon: Icon(Icons.person_outline_rounded),
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 14),
        TextField(
          controller: _loginPinCtrl,
          obscureText: _obscurePin,
          keyboardType: TextInputType.number,
          inputFormatters: [
            FilteringTextInputFormatter.digitsOnly,
            LengthLimitingTextInputFormatter(6),
          ],
          onSubmitted: (_) => _handleSignIn(),
          decoration: InputDecoration(
            labelText: '4–6 Digit PIN',
            prefixIcon: const Icon(Icons.pin_outlined),
            border: const OutlineInputBorder(),
            suffixIcon: IconButton(
              icon: Icon(_obscurePin ? Icons.visibility_off : Icons.visibility),
              onPressed: () => setState(() => _obscurePin = !_obscurePin),
            ),
          ),
        ),
        const SizedBox(height: 20),
        FilledButton.icon(
          onPressed: _isLoading ? null : _handleSignIn,
          style: FilledButton.styleFrom(
            padding: const EdgeInsets.symmetric(vertical: 14),
          ),
          icon: _isLoading
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                )
              : const Icon(Icons.arrow_forward_rounded),
          label: Text(_isLoading ? 'Signing in...' : 'Sign In'),
        ),
      ],
    );
  }

  Widget _buildCreateStoreForm() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: _setupKeyCtrl,
          obscureText: _obscureSetupKey,
          decoration: InputDecoration(
            labelText: 'Master Owner Setup Key *',
            hintText: 'Provided by system owner',
            prefixIcon: const Icon(Icons.vpn_key_outlined),
            border: const OutlineInputBorder(),
            suffixIcon: IconButton(
              icon: Icon(
                  _obscureSetupKey ? Icons.visibility_off : Icons.visibility),
              onPressed: () =>
                  setState(() => _obscureSetupKey = !_obscureSetupKey),
            ),
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _regStoreCodeCtrl,
          textCapitalization: TextCapitalization.characters,
          decoration: const InputDecoration(
            labelText: 'Unique Store Code *',
            hintText: 'e.g. WEARWELL (letters/numbers only)',
            prefixIcon: Icon(Icons.qr_code_rounded),
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _regStoreNameCtrl,
          textCapitalization: TextCapitalization.words,
          decoration: const InputDecoration(
            labelText: 'Store Display Name *',
            hintText: 'e.g. Wear Well',
            prefixIcon: Icon(Icons.storefront_outlined),
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _regAddressCtrl,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(
            labelText: 'Store Address / City',
            hintText: 'e.g. Sagar, Madhya Pradesh',
            prefixIcon: Icon(Icons.location_on_outlined),
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _regOwnerNameCtrl,
          textCapitalization: TextCapitalization.words,
          decoration: const InputDecoration(
            labelText: 'Owner Full Name *',
            hintText: 'e.g. Amit Ahuja',
            prefixIcon: Icon(Icons.badge_outlined),
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _regUsernameCtrl,
          autocorrect: false,
          decoration: const InputDecoration(
            labelText: 'Admin Username *',
            hintText: 'e.g. amit',
            prefixIcon: Icon(Icons.person_outline_rounded),
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _regMobileCtrl,
          keyboardType: TextInputType.phone,
          decoration: const InputDecoration(
            labelText: 'Owner Mobile Number',
            hintText: 'e.g. 98260XXXXX',
            prefixIcon: Icon(Icons.phone_outlined),
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _regPinCtrl,
          obscureText: _obscurePin,
          keyboardType: TextInputType.number,
          inputFormatters: [
            FilteringTextInputFormatter.digitsOnly,
            LengthLimitingTextInputFormatter(6),
          ],
          decoration: InputDecoration(
            labelText: 'Admin 4–6 Digit PIN *',
            prefixIcon: const Icon(Icons.pin_outlined),
            border: const OutlineInputBorder(),
            suffixIcon: IconButton(
              icon: Icon(_obscurePin ? Icons.visibility_off : Icons.visibility),
              onPressed: () => setState(() => _obscurePin = !_obscurePin),
            ),
          ),
        ),
        const SizedBox(height: 20),
        FilledButton.icon(
          onPressed: _isLoading ? null : _handleCreateStore,
          style: FilledButton.styleFrom(
            padding: const EdgeInsets.symmetric(vertical: 14),
          ),
          icon: _isLoading
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                )
              : const Icon(Icons.rocket_launch_rounded),
          label: Text(_isLoading ? 'Creating Store...' : 'Create Store & Launch'),
        ),
      ],
    );
  }
}
