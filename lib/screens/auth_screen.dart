import 'package:firebase_auth/firebase_auth.dart' show FirebaseAuthException;
import 'package:flutter/material.dart';

import '../l10n/app_strings.dart';
import '../services/auth_service.dart';
import '../theme/frozenguard_theme.dart';

class AuthScreen extends StatefulWidget {
  const AuthScreen({
    super.key,
    required this.auth,
    required this.lang,
    required this.onToggleLanguage,
  });

  final AuthGateway auth;
  final AppLang lang;
  final VoidCallback onToggleLanguage;

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final _nameCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();

  bool _isRegisterMode = false;
  bool _obscurePassword = true;
  bool _busy = false;
  String? _errorMessage;
  String? _infoMessage;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _emailCtrl.dispose();
    _passwordCtrl.dispose();
    super.dispose();
  }

  Future<void> _submitEmailAuth() async {
    final isAr = widget.lang.isAr;
    final email = _emailCtrl.text.trim();
    final password = _passwordCtrl.text;
    final name = _nameCtrl.text.trim();

    if (email.isEmpty || !email.contains('@')) {
      setState(() {
        _errorMessage = isAr
            ? 'من فضلك أدخل بريد إلكتروني صحيح.'
            : 'Please enter a valid email address.';
        _infoMessage = null;
      });
      return;
    }
    if (password.length < 6) {
      setState(() {
        _errorMessage = isAr
            ? 'كلمة المرور يجب أن تكون 6 أحرف على الأقل.'
            : 'Password must be at least 6 characters.';
        _infoMessage = null;
      });
      return;
    }

    setState(() {
      _busy = true;
      _errorMessage = null;
      _infoMessage = null;
    });

    try {
      if (_isRegisterMode) {
        await widget.auth.registerWithEmail(
          email: email,
          password: password,
          displayName: name.isEmpty ? null : name,
        );
      } else {
        await widget.auth.signInWithEmail(email: email, password: password);
      }
    } on FirebaseAuthException catch (e) {
      if (mounted) {
        setState(() => _errorMessage = _friendlyAuthError(e.code, isAr));
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorMessage = isAr
              ? 'تعذر تسجيل الدخول حالياً. حاول مرة أخرى.'
              : 'Sign-in failed. Please try again.';
        });
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  Future<void> _handleGoogleSignIn() async {
    final isAr = widget.lang.isAr;
    setState(() {
      _busy = true;
      _errorMessage = null;
      _infoMessage = null;
    });

    try {
      await widget.auth.signInWithGoogle();
    } on FirebaseAuthException catch (e) {
      if (mounted) {
        setState(() => _errorMessage = _friendlyAuthError(e.code, isAr));
      }
    } catch (e) {
      final text = e.toString().toLowerCase();
      if (mounted && !text.contains('canceled') && !text.contains('cancelled')) {
        setState(() {
          _errorMessage = isAr
              ? 'تعذر الدخول بحساب Google. تأكد من اتصالك بالإنترنت.'
              : 'Google Sign-In could not complete. Check your connection.';
        });
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  Future<void> _handleResetPassword() async {
    final isAr = widget.lang.isAr;
    final email = _emailCtrl.text.trim();
    if (email.isEmpty || !email.contains('@')) {
      setState(() {
        _errorMessage = isAr
            ? 'اكتب بريدك الإلكتروني أولاً لإرسال رابط إعادة تعيين كلمة المرور.'
            : 'Enter your email above first to receive a password reset link.';
        _infoMessage = null;
      });
      return;
    }

    setState(() {
      _busy = true;
      _errorMessage = null;
      _infoMessage = null;
    });

    try {
      await widget.auth.sendPasswordResetEmail(email);
      if (mounted) {
        setState(() {
          _infoMessage = isAr
              ? 'تم إرسال رابط استعادة كلمة المرور إلى بريدك الإلكتروني.'
              : 'Password reset link sent to your email.';
        });
      }
    } on FirebaseAuthException catch (e) {
      if (mounted) {
        setState(() => _errorMessage = _friendlyAuthError(e.code, isAr));
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  String _friendlyAuthError(String code, bool isAr) {
    switch (code) {
      case 'invalid-credential':
      case 'wrong-password':
      case 'user-not-found':
        return isAr
            ? 'البريد الإلكتروني أو كلمة المرور غير صحيحة.'
            : 'Incorrect email or password.';
      case 'email-already-in-use':
        return isAr
            ? 'هذا البريد مسجل بالفعل — اختر تسجيل الدخول.'
            : 'This email is already registered — switch to Sign In.';
      case 'weak-password':
        return isAr
            ? 'كلمة المرور ضعيفة — استخدم 6 أحرف أو أكثر.'
            : 'Password is too weak — use at least 6 characters.';
      case 'unauthorized-domain':
        return isAr
            ? 'نطاق الويب غير مصرح به في إعدادات Firebase Auth (أضف localhost).'
            : 'Domain not authorized in Firebase Auth settings (add localhost).';
      case 'unsupported-platform':
        return isAr
            ? 'تسجيل Google يعمل على الهاتف والويب — استخدم البريد الإلكتروني هنا.'
            : 'Google Sign-In works on Android, iOS & Web — use Email/Password here.';
      default:
        return isAr
            ? 'حدث خطأ أثناء التحقق ($code).'
            : 'Authentication error ($code).';
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings(widget.lang);
    final isAr = widget.lang.isAr;

    return Directionality(
      textDirection: widget.lang.direction,
      child: Scaffold(
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          actions: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              child: OutlinedButton(
                key: const Key('auth_lang_toggle_btn'),
                onPressed: widget.onToggleLanguage,
                style: OutlinedButton.styleFrom(
                  side: const BorderSide(color: FrozenGuardTheme.line),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
                child: Text(
                  s.langButtonLabel,
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    color: FrozenGuardTheme.ink,
                  ),
                ),
              ),
            ),
          ],
        ),
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // App Brand Header
                    Center(
                      child: Container(
                        width: 68,
                        height: 68,
                        decoration: BoxDecoration(
                          color: FrozenGuardTheme.brandSoft,
                          borderRadius: BorderRadius.circular(22),
                        ),
                        child: const Icon(
                          Icons.ac_unit_rounded,
                          size: 36,
                          color: FrozenGuardTheme.brand,
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    const Text(
                      'FrozenGuard',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 26,
                        fontWeight: FontWeight.w900,
                        color: FrozenGuardTheme.ink,
                        letterSpacing: -0.5,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      isAr
                          ? 'مراقبة وحماية ثلاجات المخازن من التلف 24/7'
                          : '24/7 Cold-Storage Spoilage & Maintenance Protection',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        color: FrozenGuardTheme.subInk,
                      ),
                    ),
                    const SizedBox(height: 24),

                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(20),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            // Sign In / Create Account segmented toggle
                            Container(
                              padding: const EdgeInsets.all(4),
                              decoration: BoxDecoration(
                                color: const Color(0xFFF1F5F9),
                                borderRadius: BorderRadius.circular(14),
                              ),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: _ModeTabButton(
                                      key: const Key('tab_sign_in'),
                                      label: isAr ? 'تسجيل الدخول' : 'Sign In',
                                      selected: !_isRegisterMode,
                                      onTap: () => setState(() {
                                        _isRegisterMode = false;
                                        _errorMessage = null;
                                      }),
                                    ),
                                  ),
                                  Expanded(
                                    child: _ModeTabButton(
                                      key: const Key('tab_create_account'),
                                      label: isAr
                                          ? 'حساب جديد'
                                          : 'Create Account',
                                      selected: _isRegisterMode,
                                      onTap: () => setState(() {
                                        _isRegisterMode = true;
                                        _errorMessage = null;
                                      }),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 18),

                            if (_isRegisterMode) ...[
                              TextField(
                                key: const Key('auth_name_field'),
                                controller: _nameCtrl,
                                textInputAction: TextInputAction.next,
                                decoration: InputDecoration(
                                  labelText: isAr
                                      ? 'الاسم / اسم المخزن'
                                      : 'Your Name / Warehouse',
                                  prefixIcon: const Icon(
                                    Icons.person_outline_rounded,
                                  ),
                                  border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 12),
                            ],

                            TextField(
                              key: const Key('auth_email_field'),
                              controller: _emailCtrl,
                              keyboardType: TextInputType.emailAddress,
                              textInputAction: TextInputAction.next,
                              decoration: InputDecoration(
                                labelText: isAr
                                    ? 'البريد الإلكتروني'
                                    : 'Email Address',
                                prefixIcon: const Icon(Icons.mail_outline_rounded),
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(14),
                                ),
                              ),
                            ),
                            const SizedBox(height: 12),

                            TextField(
                              key: const Key('auth_password_field'),
                              controller: _passwordCtrl,
                              obscureText: _obscurePassword,
                              onSubmitted: (_) => _submitEmailAuth(),
                              decoration: InputDecoration(
                                labelText: isAr ? 'كلمة المرور' : 'Password',
                                prefixIcon: const Icon(Icons.lock_outline_rounded),
                                suffixIcon: IconButton(
                                  onPressed: () => setState(
                                    () => _obscurePassword = !_obscurePassword,
                                  ),
                                  icon: Icon(
                                    _obscurePassword
                                        ? Icons.visibility_outlined
                                        : Icons.visibility_off_outlined,
                                  ),
                                ),
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(14),
                                ),
                              ),
                            ),

                            if (!_isRegisterMode)
                              Align(
                                alignment: AlignmentDirectional.centerEnd,
                                child: TextButton(
                                  onPressed: _busy ? null : _handleResetPassword,
                                  child: Text(
                                    isAr
                                        ? 'نسيت كلمة المرور؟'
                                        : 'Forgot password?',
                                    style: const TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              )
                            else
                              const SizedBox(height: 16),

                            if (_errorMessage != null) ...[
                              Container(
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFFEE2E2),
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                    color: const Color(0xFFFCA5A5),
                                  ),
                                ),
                                child: Text(
                                  _errorMessage!,
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w700,
                                    color: Color(0xFF991B1B),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 12),
                            ],

                            if (_infoMessage != null) ...[
                              Container(
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFDCFCE7),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Text(
                                  _infoMessage!,
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w700,
                                    color: Color(0xFF14532D),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 12),
                            ],

                            SizedBox(
                              height: 50,
                              child: FilledButton(
                                key: const Key('auth_submit_email_btn'),
                                onPressed: _busy ? null : _submitEmailAuth,
                                style: FilledButton.styleFrom(
                                  backgroundColor: FrozenGuardTheme.brand,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                ),
                                child: _busy
                                    ? const SizedBox(
                                        width: 22,
                                        height: 22,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2.4,
                                          color: Colors.white,
                                        ),
                                      )
                                    : Text(
                                        _isRegisterMode
                                            ? (isAr
                                                  ? 'إنشاء الحساب'
                                                  : 'Create Account')
                                            : (isAr
                                                  ? 'تسجيل الدخول'
                                                  : 'Sign In'),
                                        style: const TextStyle(
                                          fontSize: 15.5,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                              ),
                            ),

                            const SizedBox(height: 16),
                            Row(
                              children: [
                                const Expanded(child: Divider()),
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                  ),
                                  child: Text(
                                    isAr ? 'أو' : 'OR',
                                    style: const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w800,
                                      color: FrozenGuardTheme.subInk,
                                    ),
                                  ),
                                ),
                                const Expanded(child: Divider()),
                              ],
                            ),
                            const SizedBox(height: 16),

                            // Google Sign-In Button
                            SizedBox(
                              height: 50,
                              child: OutlinedButton.icon(
                                key: const Key('auth_google_signin_btn'),
                                onPressed: _busy ? null : _handleGoogleSignIn,
                                style: OutlinedButton.styleFrom(
                                  backgroundColor: Colors.white,
                                  side: const BorderSide(
                                    color: FrozenGuardTheme.line,
                                    width: 1.4,
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                ),
                                icon: Container(
                                  width: 24,
                                  height: 24,
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFEFF6FF),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: const Text(
                                    'G',
                                    style: TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w900,
                                      color: Color(0xFF1D4ED8),
                                    ),
                                  ),
                                ),
                                label: Text(
                                  isAr
                                      ? 'المتابعة بحساب Google'
                                      : 'Continue with Google',
                                  style: const TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w800,
                                    color: FrozenGuardTheme.ink,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ModeTabButton extends StatelessWidget {
  const _ModeTabButton({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          color: selected ? Colors.white : Colors.transparent,
          borderRadius: BorderRadius.circular(11),
          boxShadow: selected
              ? [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.05),
                    blurRadius: 6,
                    offset: const Offset(0, 2),
                  ),
                ]
              : null,
        ),
        child: Text(
          label,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 13.5,
            fontWeight: FontWeight.w800,
            color: selected ? FrozenGuardTheme.ink : FrozenGuardTheme.subInk,
          ),
        ),
      ),
    );
  }
}
