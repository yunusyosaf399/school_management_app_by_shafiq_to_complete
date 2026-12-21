import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/school_profile.dart';
import '../../services/school_account_service.dart';
import '../../widgets/school_profile_fields.dart';

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});
  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final email = TextEditingController();
  final password = TextEditingController();
  final confirmPassword = TextEditingController();
  final form = GlobalKey<FormState>();
  SchoolProfile details = SchoolProfile(
    name: '',
    registrationYear: SchoolProfile.defaultAcademicYear(),
  );
  bool registering = false;
  bool busy = false;
  bool hide = true;
  String? message;
  bool isError = false;

  @override
  void dispose() {
    email.dispose();
    password.dispose();
    confirmPassword.dispose();
    super.dispose();
  }

  void changeMode() {
    setState(() {
      registering = !registering;
      message = null;
      password.clear();
      confirmPassword.clear();
    });
  }

  Future<void> submit() async {
    if (busy || !form.currentState!.validate()) return;
    form.currentState!.save();
    setState(() {
      busy = true;
      message = null;
      isError = false;
    });
    final auth = Supabase.instance.client.auth;
    try {
      if (registering) {
        final response = await auth.signUp(
          email: email.text.trim(),
          password: password.text,
          data: {SchoolAccountService.draftKey: details.registrationFields},
        );
        if (response.session == null && mounted) {
          setState(() {
            registering = false;
            password.clear();
            confirmPassword.clear();
            message =
                'Check your email to confirm the account, then sign in here. '
                'If you already have an account, sign in with your existing password.';
          });
        }
      } else {
        await auth.signInWithPassword(
          email: email.text.trim(),
          password: password.text,
        );
      }
    } on AuthException catch (e) {
      if (mounted)
        setState(() {
          message = e.message;
          isError = true;
        });
    } catch (_) {
      if (mounted)
        setState(() {
          message = 'Could not reach the school account service. Check your connection and try again.';
          isError = true;
        });
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Form(
                  key: form,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Icon(Icons.school, size: 50),
                      const SizedBox(height: 16),
                      Text(
                        registering
                            ? 'Register your school'
                            : 'School Management',
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.headlineSmall,
                      ),
                      const SizedBox(height: 20),
                      if (registering) ...[
                        SchoolProfileFields(
                          initial: details,
                          includeYear: true,
                          enabled: !busy,
                          onSaved: (profile) => details = profile,
                        ),
                        const SizedBox(height: 20),
                        Text(
                          'Administrator account',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        const SizedBox(height: 10),
                      ],
                      TextFormField(
                        controller: email,
                        enabled: !busy,
                        keyboardType: TextInputType.emailAddress,
                        autocorrect: false,
                        decoration: InputDecoration(
                          labelText: registering
                              ? 'Administrator email'
                              : 'Email',
                        ),
                        validator: (value) => (value ?? '').trim().isEmpty
                            ? 'Enter your email.'
                            : null,
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: password,
                        enabled: !busy,
                        obscureText: hide,
                        onFieldSubmitted: registering ? null : (_) => submit(),
                        decoration: InputDecoration(
                          labelText: 'Password',
                          suffixIcon: IconButton(
                            onPressed: () => setState(() => hide = !hide),
                            icon: Icon(
                              hide ? Icons.visibility : Icons.visibility_off,
                            ),
                          ),
                        ),
                        validator: (value) {
                          if ((value ?? '').isEmpty)
                            return 'Enter your password.';
                          if (registering && value!.length < 8)
                            return 'Use at least eight characters.';
                          return null;
                        },
                      ),
                      if (registering) ...[
                        const SizedBox(height: 12),
                        TextFormField(
                          controller: confirmPassword,
                          enabled: !busy,
                          obscureText: hide,
                          decoration: const InputDecoration(
                            labelText: 'Confirm password',
                          ),
                          onFieldSubmitted: (_) => submit(),
                          validator: (value) => value != password.text
                              ? 'Passwords must match.'
                              : null,
                        ),
                      ],
                      if (message != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 12),
                          child: Text(
                            message!,
                            style: TextStyle(
                              color: isError
                                  ? Theme.of(context).colorScheme.error
                                  : null,
                            ),
                          ),
                        ),
                      const SizedBox(height: 20),
                      FilledButton(
                        onPressed: busy ? null : submit,
                        child: Text(
                          busy
                              ? 'Please wait…'
                              : registering
                              ? 'Register school'
                              : 'Sign in',
                        ),
                      ),
                      TextButton(
                        onPressed: busy ? null : changeMode,
                        child: Text(
                          registering ? 'Back to sign in' : 'Register a school',
                        ),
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
