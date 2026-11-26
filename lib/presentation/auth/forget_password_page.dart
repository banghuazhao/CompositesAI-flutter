import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../app/injection_container.dart';
import 'forget_password_view_model.dart';
import 'widgets/auth_form_body.dart';
import 'widgets/login_button.dart';

class ForgetPasswordPage extends StatefulWidget {
  const ForgetPasswordPage({super.key, this.initialEmail});

  final String? initialEmail;

  @override
  _ForgetPasswordPageState createState() => _ForgetPasswordPageState();
}

class _ForgetPasswordPageState extends State<ForgetPasswordPage> {
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _confirmationCodeController =
      TextEditingController();
  final TextEditingController _newPasswordController = TextEditingController();
  final TextEditingController _confirmPasswordController =
      TextEditingController();
  final _formKey = GlobalKey<FormState>();
  final FocusNode _emailFocus = FocusNode();
  final FocusNode _newPasswordFocus = FocusNode();
  final FocusNode _confirmPasswordFocus = FocusNode();
  final FocusNode _codeFocus = FocusNode();
  bool isEmailValid = false;

  String? newPassword;
  String? confirmCode;
  bool confirmEnable = false;
  bool isNewPasswordValid = false;

  @override
  void initState() {
    super.initState();
    _emailController.text = widget.initialEmail?.trim() ?? '';
    isEmailValid =
        RegExp(r'^[^@]+@[^@]+\.[^@]+').hasMatch(_emailController.text);
    _emailController.addListener(
        _validateEmail); //these functions to automatically run whenever the text in the associated input field changes
    _newPasswordController.addListener(
        checkConfirmInput); //these functions to automatically run whenever the text in the associated input field changes
    _confirmPasswordController.addListener(checkConfirmInput);
    _confirmationCodeController.addListener(checkConfirmInput);
  }

  void _validateEmail() {
    final email = _emailController.text;
    final isValid = RegExp(r'^[^@]+@[^@]+\.[^@]+').hasMatch(email);
    setState(() => isEmailValid = isValid);
  }

  Future<void> _sendCode(ForgetPasswordViewModel viewModel) async {
    if (viewModel.isLoading ||
        !isEmailValid ||
        viewModel.isPasswordResetting ||
        viewModel.cooldownForEmail(_emailController.text) > 0 ||
        !_formKey.currentState!.validate()) {
      return;
    }
    FocusScope.of(context).unfocus();
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    final sent = await viewModel.forgetPassword(_emailController.text);
    if (!mounted || ModalRoute.of(context)?.isCurrent != true) return;
    if (viewModel.errorMessage.isNotEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(viewModel.errorMessage)),
      );
    } else if (sent) {
      _emailController.text = viewModel.requestedEmail!;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted &&
            ModalRoute.of(context)?.isCurrent == true &&
            viewModel.isPasswordResetting) {
          _newPasswordFocus.requestFocus();
        }
      });
    }
  }

  Future<void> _resetPassword(ForgetPasswordViewModel viewModel) async {
    if (viewModel.isLoading ||
        !viewModel.isPasswordResetting ||
        !confirmEnable ||
        !_formKey.currentState!.validate()) {
      return;
    }
    FocusScope.of(context).unfocus();
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    final reset = await viewModel.confirmResetPassword(_emailController.text,
        _newPasswordController.text, _confirmationCodeController.text);
    if (!mounted || ModalRoute.of(context)?.isCurrent != true) return;
    if (viewModel.errorMessage.isNotEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(viewModel.errorMessage)),
      );
    } else if (reset) {
      TextInput.finishAutofillContext(shouldSave: true);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Password reset successful!')),
      );
      Navigator.pop(context);
    }
  }

  Future<void> _resendCode(ForgetPasswordViewModel viewModel) async {
    if (!viewModel.canResendCode) return;
    FocusScope.of(context).unfocus();
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    final sent = await viewModel.resendCode();
    if (!mounted || ModalRoute.of(context)?.isCurrent != true) return;
    if (viewModel.errorMessage.isNotEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(viewModel.errorMessage)),
      );
    } else if (sent) {
      _confirmationCodeController.clear();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Confirmation code sent again.')),
      );
      _codeFocus.requestFocus();
    }
  }

  void _changeEmail(ForgetPasswordViewModel viewModel) {
    if (!viewModel.changeEmail()) return;
    TextInput.finishAutofillContext(shouldSave: false);
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    _confirmationCodeController.clear();
    _newPasswordController.clear();
    _confirmPasswordController.clear();
    setState(() {
      newPassword = null;
      isNewPasswordValid = false;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && ModalRoute.of(context)?.isCurrent == true) {
        _emailFocus.requestFocus();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (_) => sl<
          ForgetPasswordViewModel>(), //Creates an instance of the ForgetPasswordViewModel using the create function
      child: Scaffold(
        appBar: AppBar(
          title: Text("Reset Password"),
        ),
        body: Consumer<ForgetPasswordViewModel>(
          //widget listens to changes in the ForgetPasswordViewModel
          builder: (context, viewModel, child) {
            return AuthFormBody(
              child: AutofillGroup(
                onDisposeAction: AutofillContextAction.cancel,
                child: Form(
                  key: _formKey,
                  autovalidateMode: AutovalidateMode.onUserInteraction,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (!viewModel.isPasswordResetting) ...[
                        Text(
                          'Enter your account email to receive a reset code.',
                          style: Theme.of(context).textTheme.bodyMedium,
                        ),
                        const SizedBox(height: 16),
                      ],
                      // Email Input Field
                      TextFormField(
                        key: const ValueKey('reset_email'),
                        controller: _emailController,
                        focusNode: _emailFocus,
                        readOnly: viewModel.isLoading ||
                            viewModel.requestedEmail != null,
                        autofillHints: const [
                          AutofillHints.username,
                          AutofillHints.email
                        ],
                        autocorrect: false,
                        textInputAction: viewModel.isPasswordResetting
                            ? TextInputAction.next
                            : TextInputAction.done,
                        onFieldSubmitted: (_) {
                          if (viewModel.isPasswordResetting) {
                            _newPasswordFocus.requestFocus();
                          } else {
                            _sendCode(viewModel);
                          }
                        },
                        decoration: const InputDecoration(
                          labelText: 'Email',
                          prefixIcon: Icon(Icons.mail_outline_rounded),
                        ),
                        keyboardType: TextInputType.emailAddress,
                        validator: (value) {
                          if (value == null || value.isEmpty) {
                            return 'Please enter your email address to receive a confirmation code to reset your password.';
                          }
                          if (!RegExp(r'^[^@]+@[^@]+\.[^@]+').hasMatch(value)) {
                            return 'Please enter a valid email address to receive a confirmation code to reset your password.';
                          }
                          return null;
                        },
                      ),
                      if (viewModel.requestedEmail case final recipient?) ...[
                        const SizedBox(height: 8),
                        Semantics(
                          liveRegion: true,
                          child: Text(
                            'Confirmation code sent to $recipient.',
                            style:
                                Theme.of(context).textTheme.bodySmall?.copyWith(
                                      color: Theme.of(context)
                                          .colorScheme
                                          .onSurfaceVariant,
                                    ),
                          ),
                        ),
                      ],
                      const SizedBox(height: 16),

                      // New Password Field
                      if (viewModel.isPasswordResetting)
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            TextFormField(
                              key: const ValueKey('reset_new_password'),
                              controller: _newPasswordController,
                              focusNode: _newPasswordFocus,
                              readOnly: viewModel.isLoading,
                              autofillHints: const [AutofillHints.newPassword],
                              keyboardType: TextInputType.visiblePassword,
                              autocorrect: false,
                              enableSuggestions: false,
                              textInputAction: TextInputAction.next,
                              onFieldSubmitted: (_) =>
                                  _confirmPasswordFocus.requestFocus(),
                              obscureText: viewModel.obscureTextNewPassword,
                              decoration: InputDecoration(
                                labelText: "New Password",
                                hintText: "Enter new password",
                                suffixIcon: PasswordVisibilityButton(
                                  isObscured: viewModel.obscureTextNewPassword,
                                  onPressed: viewModel.isLoading
                                      ? null
                                      : viewModel.toggleNewPasswordVisibility,
                                ),
                              ),
                              onChanged: (text) {
                                newPassword = text;
                                setState(() {
                                  isNewPasswordValid = newPassword!.length >= 6;
                                });
                                checkConfirmInput();
                              },
                            ),
                            SizedBox(height: 4.0),

                            // Message aligned with the New Password input field
                            Align(
                              alignment: Alignment.centerLeft,
                              child: Padding(
                                padding: const EdgeInsets.only(left: 3.0),
                                child: Text(
                                  isNewPasswordValid
                                      ? ''
                                      : 'Password must be at least 6 characters long',
                                  style: TextStyle(
                                    color: isNewPasswordValid
                                        ? Colors.transparent
                                        : Theme.of(context)
                                            .colorScheme
                                            .onSurfaceVariant,
                                    fontSize: 14.0,
                                  ),
                                ),
                              ),
                            ),
                            SizedBox(height: 18),
                          ],
                        ),

                      // Confirm Password Field
                      if (viewModel.isPasswordResetting)
                        TextFormField(
                          key: const ValueKey('reset_password_confirmation'),
                          controller: _confirmPasswordController,
                          focusNode: _confirmPasswordFocus,
                          readOnly: viewModel.isLoading,
                          autofillHints: const [AutofillHints.newPassword],
                          keyboardType: TextInputType.visiblePassword,
                          autocorrect: false,
                          enableSuggestions: false,
                          textInputAction: TextInputAction.next,
                          onFieldSubmitted: (_) => _codeFocus.requestFocus(),
                          obscureText: viewModel.obscureTextConfirmPassword,
                          decoration: InputDecoration(
                            labelText: "Confirm Password",
                            hintText: "Re-enter your password",
                            suffixIcon: PasswordVisibilityButton(
                              isObscured: viewModel.obscureTextConfirmPassword,
                              onPressed: viewModel.isLoading
                                  ? null
                                  : viewModel.toggleConfirmPasswordVisibility,
                            ),
                          ),
                          validator: (value) {
                            if (value == null || value.isEmpty) {
                              return 'Please confirm your password';
                            }
                            if (value != _newPasswordController.text) {
                              return "The passwords do not match";
                            }
                            return null;
                          },
                        ),

                      if (viewModel.isPasswordResetting)
                        const SizedBox(height: 12),

                      // Confirmation Code Input
                      if (viewModel.isPasswordResetting)
                        TextFormField(
                          key: const ValueKey('reset_code'),
                          focusNode: _codeFocus,
                          readOnly: viewModel.isLoading,
                          autofillHints: const [AutofillHints.oneTimeCode],
                          textInputAction: TextInputAction.done,
                          onFieldSubmitted: (_) => _resetPassword(viewModel),
                          keyboardType: TextInputType.number,
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly,
                            LengthLimitingTextInputFormatter(6),
                          ],
                          controller: _confirmationCodeController,
                          decoration: InputDecoration(
                            labelText: "Confirmation Code",
                            prefixIcon: const Icon(Icons.pin_outlined),
                          ),
                          validator: (value) {
                            if (value == null || value.length != 6) {
                              return "Please enter a valid confirmation code to proceed";
                            }
                            return null;
                          },
                          onChanged: (value) {
                            checkConfirmInput();
                          },
                        ),

                      if (viewModel.isPasswordResetting) ...[
                        const SizedBox(height: 16),
                        LoginButton(
                          'Reset',
                          enable: confirmEnable && !viewModel.isLoading,
                          isLoading:
                              viewModel.isLoading && !viewModel.isSendingCode,
                          progressLabel: 'Resetting password',
                          onPressed: () => _resetPassword(viewModel),
                        ),
                      ],

                      if (viewModel.isPasswordResetting &&
                          viewModel.requestedEmail != null)
                        Wrap(
                          alignment: WrapAlignment.center,
                          spacing: 12,
                          children: [
                            TextButton(
                              key: const ValueKey('reset_resend_code'),
                              onPressed: viewModel.canResendCode
                                  ? () => _resendCode(viewModel)
                                  : null,
                              child: Text(viewModel.isSendingCode
                                  ? 'Sending code…'
                                  : viewModel.resendSecondsRemaining > 0
                                      ? 'Resend code in ${viewModel.resendSecondsRemaining}s'
                                      : 'Resend code'),
                            ),
                            TextButton(
                              key: const ValueKey('reset_change_email'),
                              onPressed: viewModel.isLoading
                                  ? null
                                  : () => _changeEmail(viewModel),
                              child: const Text('Change email'),
                            ),
                          ],
                        ),

                      if (!viewModel.isPasswordResetting)
                        LoginButton(
                          viewModel.cooldownForEmail(_emailController.text) > 0
                              ? 'Try again in ${viewModel.cooldownForEmail(_emailController.text)}s'
                              : 'Reset Password',
                          enable: isEmailValid &&
                              viewModel.cooldownForEmail(
                                      _emailController.text) ==
                                  0,
                          isLoading: viewModel.isLoading,
                          progressLabel: 'Sending reset code',
                          onPressed: () => _sendCode(viewModel),
                        ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  @override
  void dispose() {
    _emailController.dispose();
    _confirmationCodeController.dispose();
    _newPasswordController.dispose();
    _confirmPasswordController.dispose();
    _emailFocus.dispose();
    _newPasswordFocus.dispose();
    _confirmPasswordFocus.dispose();
    _codeFocus.dispose();
    super.dispose();
  }

  void checkConfirmInput() {
    setState(() {
      confirmEnable = _emailController.text.isNotEmpty &&
          (isEmailValid) &&
          (_newPasswordController.text.isNotEmpty &&
              _newPasswordController.text.length >= 6) &&
          (_confirmPasswordController.text == _newPasswordController.text) &&
          (_confirmationCodeController.text.isNotEmpty &&
              _confirmationCodeController.text.length == 6);
    });
  }
}
