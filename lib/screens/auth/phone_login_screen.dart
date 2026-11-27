
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../../app.dart';
import '../../theme/app_theme.dart';
import '../../widgets/common.dart';

class PhoneLoginScreen extends StatefulWidget {
  const PhoneLoginScreen({super.key});

  @override
  State<PhoneLoginScreen> createState() => _PhoneLoginScreenState();
}

class _PhoneLoginScreenState extends State<PhoneLoginScreen> {
  final controller = TextEditingController();
  final formKey = GlobalKey<FormState>();

  bool sending = false;

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  Future<void> next() async {
    if (sending) return;
    if (!(formKey.currentState?.validate() ?? false)) return;

    final digits = controller.text.replaceAll(RegExp(r'\D'), '');
    final fullPhone = '+91$digits';

    setState(() => sending = true);

    try {
      await FirebaseAuth.instance.verifyPhoneNumber(
        phoneNumber: fullPhone,
        timeout: const Duration(seconds: 60),

        // Automatically verifies the phone number when supported.
        verificationCompleted: (PhoneAuthCredential credential) async {
          try {
            final result = await FirebaseAuth.instance
                .signInWithCredential(credential);

            if (!mounted) return;

            final verifiedPhone = result.user?.phoneNumber ?? fullPhone;

            await AppScope.of(context).loginCitizen(verifiedPhone);

            if (!mounted) return;

            Navigator.pushNamedAndRemoveUntil(
              context,
              '/citizen',
              (_) => false,
            );
          } on FirebaseAuthException catch (e) {
            if (!mounted) return;

            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(e.message ?? 'Verification failed'),
              ),
            );

            setState(() => sending = false);
          } catch (e) {
            if (!mounted) return;

            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text('Error: $e')),
            );

            setState(() => sending = false);
          }
        },

        // Displays an error if Firebase cannot verify the number.
        verificationFailed: (FirebaseAuthException e) {
          if (!mounted) return;

          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                e.message ?? 'Could not send verification code',
              ),
            ),
          );

          setState(() => sending = false);
        },

        // Opens the OTP screen after Firebase sends the code.
        codeSent: (String verificationId, int? resendToken) {
          if (!mounted) return;

          setState(() => sending = false);

          Navigator.pushNamed(
            context,
            '/otp',
            arguments: {
              'phone': fullPhone,
              'verificationId': verificationId,
              'resendToken': resendToken,
            },
          );
        },

        // Called when automatic SMS retrieval times out.
        codeAutoRetrievalTimeout: (String verificationId) {},
      );
    } on FirebaseAuthException catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.message ?? 'Unable to send OTP')),
      );

      setState(() => sending = false);
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error: $e')),
      );

      setState(() => sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Track your reports'),
      ),
      body: SingleChildScrollView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: const EdgeInsets.fromLTRB(22, 20, 22, 22),
        child: Form(
          key: formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppTheme.surface,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: AppTheme.border),
                  ),
                  child: const RoadCareLogo(
                    markSize: 40,
                    fontSize: 20,
                  ),
                ),
              ),
              const SizedBox(height: 22),
              const Text(
                'What’s your number?',
                style: TextStyle(
                  fontSize: 25,
                  fontWeight: FontWeight.w800,
                  color: AppTheme.text,
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                'We’ll send a one-time code to find your submitted reports.',
                style: TextStyle(
                  color: AppTheme.muted,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 28),
              TextFormField(
                controller: controller,
                keyboardType: TextInputType.phone,
                maxLength: 10,
                decoration: const InputDecoration(
                  prefixText: '+91  ',
                  labelText: 'Mobile number',
                  counterText: '',
                ),
                validator: (value) {
                  final v =
                      value?.replaceAll(RegExp(r'\D'), '') ?? '';

                  if (v.length != 10) {
                    return 'Enter a valid 10-digit number';
                  }

                  return null;
                },
              ),
              const SizedBox(height: 28),
              PrimaryButton(
                label: 'Next',
                onPressed: next,
              ),
              if (sending) ...[
                const SizedBox(height: 16),
                const Center(
                  child: CircularProgressIndicator(),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
