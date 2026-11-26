import 'package:domain/auth/entities/user.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../app/injection_container.dart';
import 'signup_view_model.dart';
import 'widgets/auth_form_body.dart';
import 'widgets/login_button.dart';

class SignupPage extends StatelessWidget {
  const SignupPage({super.key});

  @override
  Widget build(BuildContext context) {
    // Provide the SignupViewModel to the widget tree
    return ChangeNotifierProvider(
      create: (_) => sl<SignupViewModel>(),
      child: const SignupForm(),
    );
  }
}

class SignupForm extends StatefulWidget {
  const SignupForm({super.key});

  @override
  State<SignupForm> createState() => _SignupFormState();
}

class _SignupFormState extends State<SignupForm> {
  final _formKey = GlobalKey<FormState>();
  String name = '';
  String email = '';
  String password = '';
  String confirmPassword = '';
  bool isLoading = false;
  final TextEditingController _nicknameController = TextEditingController();
  final TextEditingController _emailController = TextEditingController();
  bool isButtonEnabled = false;
  bool isPasswordValid = false;
  bool isEmailValid = false;
  final FocusNode _emailFocus = FocusNode();
  final FocusNode _nameFocus = FocusNode();
  final FocusNode _passwordFocus = FocusNode();
  final FocusNode _confirmPasswordFocus = FocusNode();

  void _checkFields() {
    setState(() {
      name = _nicknameController.text.trim();
      isButtonEnabled = email.isNotEmpty &&
          RegExp(r'^[^@]+@[^@]+\.[^@]+').hasMatch(email) &&
          name.isNotEmpty &&
          password.isNotEmpty &&
          password.length >= 6 &&
          confirmPassword == password;
    });
  }

  @override
  void initState() {
    super.initState();
    _emailController.addListener(_validateEmail);
    _nicknameController.addListener(_checkFields);
  }

  @override
  void dispose() {
    _nicknameController.dispose();
    _emailController.dispose();
    _emailFocus.dispose();
    _nameFocus.dispose();
    _passwordFocus.dispose();
    _confirmPasswordFocus.dispose();
    super.dispose();
  }

  void _validateEmail() {
    email = _emailController.text;
    final isValid = RegExp(r'^[^@]+@[^@]+\.[^@]+').hasMatch(email);
    if (isValid != isEmailValid) {
      setState(() {
        isEmailValid = isValid;
      });
    }
  }

  void _signup(SignupViewModel viewModel) async {
    if (isLoading || viewModel.isLoading || !isButtonEnabled) return;
    name = _nicknameController.text.trim();
    if (_formKey.currentState!.validate()) {
      setState(() => isLoading = true);
      User? user = await viewModel.signUp(
        name,
        email,
        password,
        profileImageUrl: viewModel.profileImageDataUrl,
      );
      if (!mounted) return;
      setState(() => isLoading = false);

      if (user != null) {
        TextInput.finishAutofillContext(shouldSave: true);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text("Sign-up complete! You have been logged in."),
            duration: Duration(seconds: 3),
          ),
        );
        Navigator.pop(context, user);
      } else if (viewModel.errorMessage != null) {
        // Sign-up failed
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(viewModel.errorMessage!)));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final viewModel = Provider.of<SignupViewModel>(
      context,
    ); //access an already provided instance of SignupViewModel
    final submitting = isLoading || viewModel.isLoading;
    return PopScope(
      canPop: !submitting,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Sign up'),
          automaticallyImplyLeading: !submitting,
        ),
        body: AuthFormBody(
          child: AutofillGroup(
            onDisposeAction: AutofillContextAction.cancel,
            child: Form(
              key: _formKey,
              autovalidateMode: AutovalidateMode.onUserInteraction,
              child: Column(
                children: [
                  // Profile image picker (optional)
                  Row(
                    children: [
                      CircleAvatar(
                        radius: 26,
                        backgroundColor:
                            Theme.of(context).colorScheme.primaryContainer,
                        backgroundImage: viewModel.profileImageBytes == null
                            ? null
                            : MemoryImage(viewModel.profileImageBytes!),
                        child: viewModel.profileImageBytes == null
                            ? Icon(Icons.person_outline_rounded,
                                color: Theme.of(context)
                                    .colorScheme
                                    .onPrimaryContainer)
                            : null,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            TextButton(
                              onPressed: viewModel.isLoading
                                  ? null
                                  : () async {
                                      await viewModel.pickProfileImage();
                                      if (!context.mounted) return;
                                      if (viewModel.errorMessage != null &&
                                          viewModel.errorMessage!.isNotEmpty) {
                                        ScaffoldMessenger.of(context)
                                            .showSnackBar(
                                          SnackBar(
                                            content: Text(
                                              viewModel.errorMessage!,
                                            ),
                                          ),
                                        );
                                      }
                                    },
                              child: Text(
                                viewModel.profileImageBytes == null
                                    ? 'Add profile photo'
                                    : 'Change photo',
                              ),
                            ),
                            if (viewModel.profileImageBytes != null)
                              TextButton(
                                onPressed: viewModel.isLoading
                                    ? null
                                    : () {
                                        viewModel.clearProfileImage();
                                      },
                                child: const Text('Remove'),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),

                  // Username Field
                  TextFormField(
                    key: const ValueKey('signup_email'),
                    controller: _emailController,
                    focusNode: _emailFocus,
                    readOnly: submitting,
                    autofillHints: const [
                      AutofillHints.username,
                      AutofillHints.email
                    ],
                    autocorrect: false,
                    textInputAction: TextInputAction.next,
                    onFieldSubmitted: (_) => _nameFocus.requestFocus(),
                    decoration: InputDecoration(
                      labelText: 'Email',
                      prefixIcon: const Icon(Icons.mail_outline_rounded),
                    ),
                    onChanged: (value) {
                      email = value.trim();
                      _checkFields();
                    },
                    keyboardType: TextInputType.emailAddress,
                    validator: (value) {
                      if (value == null || value.isEmpty) {
                        return 'Please enter your email';
                      }
                      if (!RegExp(r'^[^@]+@[^@]+\.[^@]+').hasMatch(value)) {
                        return 'Enter a valid email';
                      }
                      return null;
                    },
                  ),
                  SizedBox(height: 16.0),

                  // Name Field
                  TextFormField(
                    key: const ValueKey('signup_name'),
                    controller: _nicknameController,
                    focusNode: _nameFocus,
                    readOnly: submitting,
                    autofillHints: const [AutofillHints.name],
                    keyboardType: TextInputType.name,
                    textInputAction: TextInputAction.next,
                    onFieldSubmitted: (_) => _passwordFocus.requestFocus(),
                    decoration: const InputDecoration(
                      labelText: 'Name',
                      prefixIcon: Icon(Icons.person_outline_rounded),
                    ),
                    onChanged: (value) {
                      name = value.trim();
                      _checkFields();
                    },
                    validator: (value) {
                      if (value == null || value.trim().isEmpty) {
                        return 'Please enter your name';
                      }
                      return null;
                    },
                  ),
                  SizedBox(height: 16.0),

                  // Password Field
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      TextFormField(
                        key: const ValueKey('signup_password'),
                        focusNode: _passwordFocus,
                        readOnly: submitting,
                        autofillHints: const [AutofillHints.newPassword],
                        keyboardType: TextInputType.visiblePassword,
                        autocorrect: false,
                        enableSuggestions: false,
                        textInputAction: TextInputAction.next,
                        onFieldSubmitted: (_) =>
                            _confirmPasswordFocus.requestFocus(),
                        decoration: InputDecoration(
                          labelText: 'Password',
                          prefixIcon: const Icon(Icons.lock_outline_rounded),
                          suffixIcon: PasswordVisibilityButton(
                            isObscured: viewModel.obscureTextNewPassword,
                            onPressed: viewModel.isLoading
                                ? null
                                : viewModel.toggleNewPasswordVisibility,
                          ),
                        ),
                        obscureText: viewModel.obscureTextNewPassword,
                        onChanged: (text) {
                          password = text;
                          setState(() {
                            isPasswordValid = password.length >= 6;
                          });
                          _checkFields();
                        },
                      ),
                      SizedBox(height: 4.0),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Padding(
                          padding: const EdgeInsets.only(left: 3.0),
                          child: Text(
                            isPasswordValid
                                ? ''
                                : 'Password must be at least 6 characters long',
                            style: TextStyle(
                              color: isPasswordValid
                                  ? Colors.transparent
                                  : Theme.of(context)
                                      .colorScheme
                                      .onSurfaceVariant,
                              fontSize: 14.0,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  SizedBox(height: 16.0),

                  // Confirm Password Field
                  TextFormField(
                    key: const ValueKey('signup_password_confirmation'),
                    focusNode: _confirmPasswordFocus,
                    readOnly: submitting,
                    autofillHints: const [AutofillHints.newPassword],
                    keyboardType: TextInputType.visiblePassword,
                    autocorrect: false,
                    enableSuggestions: false,
                    textInputAction: TextInputAction.done,
                    onFieldSubmitted: (_) => _signup(viewModel),
                    decoration: InputDecoration(
                      labelText: 'Confirm Password',
                      errorText: confirmPassword == password
                          ? null
                          : 'Passwords do not match',
                      suffixIcon: PasswordVisibilityButton(
                        isObscured: viewModel.obscureTextConfirmPassword,
                        onPressed: viewModel.isLoading
                            ? null
                            : viewModel.toggleConfirmPasswordVisibility,
                      ),
                    ),
                    obscureText: viewModel.obscureTextConfirmPassword,
                    onChanged: (value) {
                      setState(() {
                        confirmPassword = value;
                      });
                      _checkFields();
                    },
                  ),
                  SizedBox(height: 16.0),

                  LoginButton(
                    'Create account',
                    enable: isButtonEnabled,
                    isLoading: submitting,
                    progressLabel: 'Creating account',
                    onPressed: () => _signup(viewModel),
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
