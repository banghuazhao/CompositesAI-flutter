import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:provider/provider.dart';
import 'package:domain/auth/entities/user.dart';
import 'package:swiftcomp/presentation/auth/sigup_page.dart';
import 'package:swiftcomp/util/app_interactions.dart';
import 'package:swiftcomp/util/app_theme.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../app/injection_container.dart';
import '../../app/services/mac_oauth_configuration.dart';
import 'login_view_model.dart';
import 'forget_password_page.dart';
import 'widgets/auth_form_body.dart';

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final _formKey = GlobalKey<FormState>();
  bool _isButtonEnabled = false;
  bool _isEmailLoginInProgress = false;
  String? _emailLoginError;

  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();
  final FocusNode _emailFocus = FocusNode();
  final FocusNode _passwordFocus = FocusNode();

  @override
  void initState() {
    super.initState();
    _emailController.addListener(_checkFields);
    _passwordController.addListener(_checkFields);
  }

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    _emailFocus.dispose();
    _passwordFocus.dispose();
    super.dispose();
  }

  void _checkFields() {
    final isEmailValid =
        RegExp(r'^[^@]+@[^@]+\.[^@]+').hasMatch(_emailController.text);
    final isPasswordValid = _passwordController.text.length >= 6;
    final enabled = isEmailValid && isPasswordValid;
    if (enabled != _isButtonEnabled) {
      setState(() => _isButtonEnabled = enabled);
    }
  }

  void _clearEmailLoginError(String _) {
    if (_emailLoginError != null) setState(() => _emailLoginError = null);
  }

  bool _isCancellation(String msg) {
    final lower = msg.toLowerCase();
    return lower.contains('cancel') || lower.contains('dismissed');
  }

  // ── Email/password login ─────────────────────────────────────────────────

  Future<void> _login(LoginViewModel viewModel) async {
    if (viewModel.isLoading || !_isButtonEnabled) return;
    if (!_formKey.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _emailLoginError = null;
      _isEmailLoginInProgress = true;
    });

    final user = await viewModel.login(
      _emailController.text.trim(),
      _passwordController.text,
    );

    if (!mounted) return;
    setState(() => _isEmailLoginInProgress = false);

    if (user != null) {
      TextInput.finishAutofillContext(shouldSave: true);
      Navigator.pop(context, user);
      return;
    }

    setState(() {
      _emailLoginError =
          viewModel.errorMessage ?? 'Login failed. Please try again.';
    });
  }

  // ── Social sign-in (Google / Apple / Microsoft) ──────────────────────────
  // Shows a loading spinner while `signIn()` runs, then navigates on success
  // or shows an error snackbar on failure. Cancellations are silent.

  Future<void> _handleSocialSignIn(
    LoginViewModel viewModel,
    Future<void> Function() signIn,
    String providerName,
  ) async {
    if (viewModel.isLoading) return;
    TextInput.finishAutofillContext(shouldSave: false);
    setState(() => _emailLoginError = null);
    FocusScope.of(context).unfocus();
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    final navigator = Navigator.of(context, rootNavigator: true);
    final loadingRoute = DialogRoute<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const PopScope(
        canPop: false,
        child: Center(child: CircularProgressIndicator()),
      ),
    );
    navigator.push(loadingRoute);

    String? unexpectedError;
    try {
      await signIn();
    } catch (_) {
      unexpectedError =
          '$providerName sign-in could not be completed. Please try again.';
    } finally {
      // Dismiss this dialog even if the callback throws or the page is removed.
      // Removing its specific route also avoids popping another screen.
      if (navigator.mounted && loadingRoute.isActive) {
        if (loadingRoute.isCurrent) {
          navigator.pop();
        } else {
          navigator.removeRoute(loadingRoute);
        }
      }
    }

    if (!mounted) return;

    if (unexpectedError == null && viewModel.isSigningIn) {
      Navigator.pop(context, viewModel.signedInUser);
      return;
    }

    final error = unexpectedError ?? viewModel.errorMessage;
    if (error != null && !_isCancellation(error)) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            error,
            style: TextStyle(
              color: Theme.of(context).colorScheme.onErrorContainer,
            ),
          ),
          backgroundColor: Theme.of(context).colorScheme.errorContainer,
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 4),
        ),
      );
    }
  }

  // ── GitHub device-flow sign-in ───────────────────────────────────────────

  Future<void> _githubSignIn(LoginViewModel viewModel) async {
    if (viewModel.isLoading) return;
    TextInput.finishAutofillContext(shouldSave: false);
    setState(() => _emailLoginError = null);
    FocusScope.of(context).unfocus();
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    try {
      bool started = false;
      bool dialogClosed = false;

      await showDialog(
        context: context,
        barrierDismissible: false,
        builder: (BuildContext dialogContext) {
          return AnimatedBuilder(
            animation: viewModel,
            builder: (context, _) {
              void safeClose() {
                if (dialogClosed) return;
                dialogClosed = true;
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (!dialogContext.mounted) return;
                  final route = ModalRoute.of(dialogContext);
                  final navigator = Navigator.of(dialogContext);
                  if (route?.isCurrent == true) {
                    navigator.pop();
                  } else if (route?.isActive == true) {
                    navigator.removeRoute(route!);
                  }
                });
              }

              if (!started) {
                started = true;
                // signInWithGithub notifies listeners before its first await.
                // Start it after this dialog's first build has finished.
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (!mounted || dialogClosed) return;
                  viewModel.signInWithGithub().whenComplete(safeClose);
                });
              }

              final code = viewModel.githubUserCode;
              final uri = viewModel.githubVerificationUri;

              return PopScope(
                canPop: !viewModel.isGithubFinalizing,
                onPopInvokedWithResult: (didPop, _) {
                  if (didPop) {
                    dialogClosed = true;
                    if (!viewModel.isSigningIn) {
                      viewModel.cancelGithubSignIn();
                    }
                  }
                },
                child: AlertDialog(
                  title: const Text('GitHub Sign-In'),
                  content: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (code == null || uri == null) ...[
                        const Text('Preparing GitHub authorization…'),
                        const SizedBox(height: 12),
                        const Center(child: CircularProgressIndicator()),
                      ] else ...[
                        const Text('Open GitHub and enter this code:'),
                        const SizedBox(height: 8),
                        SelectableText(
                          code,
                          style: const TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 1.2,
                          ),
                        ),
                        const SizedBox(height: 8),
                        const Text(
                          "If the browser didn't open automatically, open:",
                        ),
                        const SizedBox(height: 6),
                        SelectableText(uri),
                        const SizedBox(height: 12),
                        Text(
                          viewModel.isGithubFinalizing
                              ? 'Finishing sign-in…'
                              : 'Waiting for authorization…',
                        ),
                      ],
                    ],
                  ),
                  actions: [
                    if (code != null)
                      TextButton(
                        onPressed: () async =>
                            Clipboard.setData(ClipboardData(text: code)),
                        child: const Text('Copy code'),
                      ),
                    if (uri != null)
                      TextButton(
                        onPressed: () async => launchUrl(
                          Uri.parse(uri),
                          mode: LaunchMode.externalApplication,
                        ),
                        child: const Text('Open GitHub'),
                      ),
                    TextButton(
                      onPressed: viewModel.isGithubFinalizing
                          ? null
                          : () {
                              viewModel.cancelGithubSignIn();
                              safeClose();
                            },
                      child: const Text('Cancel'),
                    ),
                  ],
                ),
              );
            },
          );
        },
      );

      if (!mounted) return;

      if (viewModel.isSigningIn) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          Navigator.pop(context, viewModel.signedInUser);
        });
        return;
      }

      final error = viewModel.errorMessage;
      if (error != null && !_isCancellation(error)) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              error,
              style: TextStyle(
                color: Theme.of(context).colorScheme.onErrorContainer,
              ),
            ),
            backgroundColor: Theme.of(context).colorScheme.errorContainer,
            behavior: SnackBarBehavior.floating,
            duration: const Duration(seconds: 4),
          ),
        );
      }
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'GitHub sign-in failed. Please try again.',
            style: TextStyle(
              color: Theme.of(context).colorScheme.onErrorContainer,
            ),
          ),
          backgroundColor: Theme.of(context).colorScheme.errorContainer,
          behavior: SnackBarBehavior.floating,
        ),
      );
    } finally {
      if (!viewModel.isSigningIn) viewModel.cancelGithubSignIn();
    }
  }

  // ── Sign-up navigation ───────────────────────────────────────────────────

  Future<void> _signup(LoginViewModel viewModel) async {
    if (viewModel.isLoading) return;
    TextInput.finishAutofillContext(shouldSave: false);
    final result = await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => SignupPage()),
    );
    if (!mounted) return;
    if (result is User) Navigator.pop(context, result);
  }

  // ── Build ────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final supportsNativeOAuth = !kIsWeb &&
        const [
          TargetPlatform.android,
          TargetPlatform.iOS,
          TargetPlatform.macOS,
        ].contains(defaultTargetPlatform);

    return ChangeNotifierProvider(
      create: (_) => sl<LoginViewModel>(),
      child: Consumer<LoginViewModel>(
        builder: (context, viewModel, _) {
          return PopScope(
            canPop: !viewModel.isLoading,
            child: Scaffold(
              appBar: AppBar(
                title: const Text('Sign in'),
                elevation: 0,
                automaticallyImplyLeading: !viewModel.isLoading,
              ),
              body: AuthFormBody(
                child: AutofillGroup(
                  onDisposeAction: AutofillContextAction.cancel,
                  child: Form(
                    key: _formKey,
                    autovalidateMode: AutovalidateMode.onUserInteraction,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Container(
                              width: 44,
                              height: 44,
                              padding: const EdgeInsets.all(5),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(12),
                                border:
                                    Border.all(color: scheme.outlineVariant),
                              ),
                              child: Image.asset('images/app_icon.png',
                                  excludeFromSemantics: true),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                'CompositesAI',
                                style: theme.textTheme.titleMedium,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        Text('Welcome back',
                            style: theme.textTheme.headlineSmall),
                        const SizedBox(height: 4),
                        Text(
                          'Sign in to sync chats, tools, and expert settings.',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 20),
                        TextFormField(
                          key: const ValueKey('login_email'),
                          controller: _emailController,
                          readOnly: viewModel.isLoading,
                          focusNode: _emailFocus,
                          keyboardType: TextInputType.emailAddress,
                          autofillHints: const [
                            AutofillHints.username,
                            AutofillHints.email
                          ],
                          autocorrect: false,
                          textInputAction: TextInputAction.next,
                          onFieldSubmitted: (_) =>
                              _passwordFocus.requestFocus(),
                          decoration: const InputDecoration(
                            labelText: 'Email',
                            prefixIcon: Icon(Icons.mail_outline_rounded),
                          ),
                          onChanged: _clearEmailLoginError,
                          validator: (value) {
                            if (value == null || value.isEmpty) {
                              return 'Please enter your email address';
                            }
                            if (!RegExp(r'^[^@]+@[^@]+\.[^@]+')
                                .hasMatch(value)) {
                              return 'Please enter a valid email address';
                            }
                            return null;
                          },
                        ),
                        const SizedBox(height: 12),
                        TextFormField(
                          key: const ValueKey('login_password'),
                          controller: _passwordController,
                          readOnly: viewModel.isLoading,
                          focusNode: _passwordFocus,
                          autofillHints: const [AutofillHints.password],
                          keyboardType: TextInputType.visiblePassword,
                          autocorrect: false,
                          enableSuggestions: false,
                          textInputAction: TextInputAction.done,
                          onFieldSubmitted: (_) => _login(viewModel),
                          obscureText: viewModel.obscureText,
                          decoration: InputDecoration(
                            labelText: 'Password',
                            prefixIcon: const Icon(
                              Icons.lock_outline_rounded,
                            ),
                            suffixIcon: PasswordVisibilityButton(
                              isObscured: viewModel.obscureText,
                              onPressed: viewModel.isLoading
                                  ? null
                                  : viewModel.togglePasswordVisibility,
                            ),
                          ),
                          onChanged: _clearEmailLoginError,
                        ),
                        Align(
                          alignment: Alignment.centerRight,
                          child: TextButton(
                            style: TextButton.styleFrom(
                              padding: EdgeInsets.zero,
                              minimumSize: const Size(50, 48),
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            ),
                            onPressed: viewModel.isLoading
                                ? null
                                : () {
                                    if (viewModel.isLoading) return;
                                    TextInput.finishAutofillContext(
                                        shouldSave: false);
                                    Navigator.push(
                                      context,
                                      MaterialPageRoute(
                                        builder: (_) => ForgetPasswordPage(
                                          initialEmail:
                                              _emailController.text.trim(),
                                        ),
                                      ),
                                    );
                                  },
                            child: const Text(
                              'Forgot password?',
                              style: TextStyle(fontSize: 13),
                            ),
                          ),
                        ),
                        ElevatedButton(
                          key: const ValueKey('login_submit'),
                          onPressed: _isButtonEnabled && !viewModel.isLoading
                              ? () => _login(viewModel)
                              : null,
                          child: viewModel.isLoading && _isEmailLoginInProgress
                              ? const SizedBox.square(
                                  dimension: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    semanticsLabel: 'Signing in',
                                  ),
                                )
                              : const Text('Sign in'),
                        ),
                        if (_emailLoginError case final error?) ...[
                          const SizedBox(height: 10),
                          Semantics(
                            liveRegion: true,
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                color: scheme.errorContainer,
                                borderRadius:
                                    BorderRadius.circular(AppRadii.sm),
                              ),
                              child: Padding(
                                padding: const EdgeInsets.all(10),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Icon(Icons.error_outline_rounded,
                                        size: 18,
                                        color: scheme.onErrorContainer),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(error,
                                          style: theme.textTheme.bodySmall
                                              ?.copyWith(
                                            color: scheme.onErrorContainer,
                                          )),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ],
                        const SizedBox(height: 16),
                        Row(
                          children: [
                            const Expanded(child: Divider()),
                            Flexible(
                              flex: 4,
                              child: Padding(
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 8),
                                child: Text(
                                  'Or continue with',
                                  textAlign: TextAlign.center,
                                  style: theme.textTheme.labelMedium?.copyWith(
                                    color: scheme.onSurfaceVariant,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ),
                            const Expanded(child: Divider()),
                          ],
                        ),
                        const SizedBox(height: 10.0),
                        _buildProviders(viewModel, supportsNativeOAuth),
                        const SizedBox(height: 4),
                        Wrap(
                          alignment: WrapAlignment.center,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: 2,
                          children: [
                            Text(
                              'New to CompositesAI?',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                            TextButton(
                              style: TextButton.styleFrom(
                                minimumSize: const Size(48, 48),
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 6),
                              ),
                              onPressed: viewModel.isLoading
                                  ? null
                                  : () => _signup(viewModel),
                              child: const Text('Sign up'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  // ── Helpers ──────────────────────────────────────────────────────────────

  Widget _buildProviders(LoginViewModel viewModel, bool supportsNativeOAuth) {
    final providers = [
      if (supportsNativeOAuth && MacOAuthConfiguration.googleAvailable)
        _buildSocialButton(
          key: const ValueKey('login_google'),
          iconPath: 'images/google_logo.png',
          text: 'Continue with Google',
          onPressed: viewModel.isLoading
              ? null
              : () => _handleSocialSignIn(
                  viewModel, viewModel.signInWithGoogle, 'Google'),
        ),
      _buildSocialButtonIcon(
        key: const ValueKey('login_github'),
        icon: FontAwesomeIcons.github,
        text: 'Continue with GitHub',
        onPressed: viewModel.isLoading ? null : () => _githubSignIn(viewModel),
      ),
      if (supportsNativeOAuth && MacOAuthConfiguration.microsoftAvailable)
        _buildSocialButtonIcon(
          key: const ValueKey('login_microsoft'),
          iconWidget: _microsoftLogo(size: 18),
          text: 'Continue with Microsoft',
          onPressed: viewModel.isLoading
              ? null
              : () => _handleSocialSignIn(
                  viewModel, viewModel.signInWithMicrosoft, 'Microsoft'),
        ),
      if (!kIsWeb &&
          const [TargetPlatform.iOS, TargetPlatform.macOS]
              .contains(defaultTargetPlatform))
        _buildSocialButtonIcon(
          key: const ValueKey('login_apple'),
          icon: FontAwesomeIcons.apple,
          text: 'Continue with Apple',
          onPressed: viewModel.isLoading
              ? null
              : () => _handleSocialSignIn(
                  viewModel, viewModel.signInWithApple, 'Apple'),
        ),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final textScale = MediaQuery.textScalerOf(context).scale(14) / 14;
        final width =
            providers.length > 1 && constraints.maxWidth / textScale >= 420
                ? (constraints.maxWidth - 8) / 2
                : constraints.maxWidth;
        return Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final button in providers)
              SizedBox(width: width, child: button),
          ],
        );
      },
    );
  }

  static Widget _microsoftLogo({required double size}) {
    final gap = size * 0.08;
    final tile = (size - gap) / 2;

    Widget square(Color color) => Container(
          width: tile,
          height: tile,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(2),
          ),
        );

    return SizedBox(
      width: size,
      height: size,
      child: Column(
        children: [
          Row(
            children: [
              square(const Color(0xFFF25022)),
              SizedBox(width: gap),
              square(const Color(0xFF7FBA00)),
            ],
          ),
          SizedBox(height: gap),
          Row(
            children: [
              square(const Color(0xFF00A4EF)),
              SizedBox(width: gap),
              square(const Color(0xFFFFB900)),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildSocialButtonBase({
    Key? key,
    required Widget leading,
    required String text,
    required VoidCallback? onPressed,
  }) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Semantics(
      button: true,
      enabled: onPressed != null,
      child: Pressable(
        key: key,
        haptic: true,
        borderRadius: BorderRadius.circular(AppRadii.md),
        onTap: onPressed,
        child: Ink(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 12),
          decoration: BoxDecoration(
            color:
                onPressed == null ? colors.surfaceContainerLow : colors.surface,
            borderRadius: BorderRadius.circular(AppRadii.md),
            border: Border.all(color: colors.outlineVariant),
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 24),
            child: Row(
              children: [
                Opacity(
                  opacity: onPressed != null ? 1 : 0.55,
                  child: SizedBox.square(
                      dimension: 20, child: Center(child: leading)),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    text,
                    style: theme.textTheme.labelLarge?.copyWith(
                      color: onPressed == null
                          ? colors.onSurfaceVariant
                          : colors.onSurface,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSocialButton({
    Key? key,
    required String iconPath,
    required String text,
    required VoidCallback? onPressed,
  }) {
    return _buildSocialButtonBase(
      key: key,
      leading: Image.asset(
        iconPath,
        height: 18,
        width: 18,
        fit: BoxFit.contain,
      ),
      text: text,
      onPressed: onPressed,
    );
  }

  Widget _buildSocialButtonIcon({
    Key? key,
    FaIconData? icon,
    Widget? iconWidget,
    required String text,
    required VoidCallback? onPressed,
  }) {
    assert(icon != null || iconWidget != null);
    return _buildSocialButtonBase(
      key: key,
      leading: iconWidget ??
          FaIcon(
            icon!,
            color: Theme.of(context).colorScheme.onSurface,
            size: 20,
          ),
      text: text,
      onPressed: onPressed,
    );
  }
}
