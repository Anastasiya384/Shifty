import 'package:flutter/material.dart';

import '../services/authentication_service.dart';
import '../validators.dart';
import '../widgets/auth_page_scaffold.dart';
import '../widgets/auth_text_field.dart';
import '../widgets/primary_auth_button.dart';

class RegistrationScreen extends StatefulWidget {
  const RegistrationScreen({
    required this.authenticationService,
    super.key,
  });

  final AuthenticationService authenticationService;

  @override
  State<RegistrationScreen> createState() => _RegistrationScreenState();
}

class _RegistrationScreenState extends State<RegistrationScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmationController = TextEditingController();
  bool _isLoading = false;
  bool _obscurePassword = true;
  bool _obscureConfirmation = true;

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _confirmationController.dispose();
    super.dispose();
  }

  Future<void> _createAccount() async {
    if (!_formKey.currentState!.validate()) {
      return;
    }

    setState(() => _isLoading = true);
    try {
      await widget.authenticationService.createAccount(
        name: _nameController.text.trim(),
        email: _emailController.text.trim(),
        password: _passwordController.text,
      );
      if (mounted) {
        Navigator.of(context).popUntil((route) => route.isFirst);
      }
    } on AuthException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(error.message)),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AuthPageScaffold(
      title: 'Create your account',
      subtitle: 'Use your details to get started with Shifty.',
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AuthTextField(
              controller: _nameController,
              label: 'Full name',
              icon: Icons.person_outline,
              keyName: 'register-name',
              textInputAction: TextInputAction.next,
              autofillHints: const [AutofillHints.name],
              validator: (value) => AuthValidators.requiredText(value, 'name'),
            ),
            const SizedBox(height: 16),
            AuthTextField(
              controller: _emailController,
              label: 'Email address',
              icon: Icons.email_outlined,
              keyName: 'register-email',
              keyboardType: TextInputType.emailAddress,
              textInputAction: TextInputAction.next,
              autofillHints: const [AutofillHints.email],
              validator: AuthValidators.email,
            ),
            const SizedBox(height: 16),
            AuthTextField(
              controller: _passwordController,
              label: 'Password',
              icon: Icons.lock_outline,
              keyName: 'register-password',
              textInputAction: TextInputAction.next,
              obscureText: _obscurePassword,
              onToggleObscure: () {
                setState(() => _obscurePassword = !_obscurePassword);
              },
              validator: AuthValidators.password,
            ),
            const SizedBox(height: 16),
            AuthTextField(
              controller: _confirmationController,
              label: 'Confirm password',
              icon: Icons.lock_outline,
              keyName: 'register-confirm-password',
              textInputAction: TextInputAction.done,
              obscureText: _obscureConfirmation,
              onToggleObscure: () {
                setState(
                  () => _obscureConfirmation = !_obscureConfirmation,
                );
              },
              validator: (value) {
                if (value == null || value.isEmpty) {
                  return 'Confirm your password.';
                }
                if (value != _passwordController.text) {
                  return 'The passwords do not match.';
                }
                return null;
              },
            ),
            const SizedBox(height: 24),
            PrimaryAuthButton(
              key: const ValueKey('register-submit'),
              label: 'Create account',
              isLoading: _isLoading,
              onPressed: _createAccount,
            ),
            const SizedBox(height: 12),
            Text(
              'Passwords must be at least 8 characters and include a letter '
              'and a number.',
              style: Theme.of(context).textTheme.bodySmall,
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}
