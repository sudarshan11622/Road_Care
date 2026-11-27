
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../../app.dart';
import '../../widgets/common.dart';

class OtpScreen extends StatefulWidget {
  const OtpScreen({super.key});

  @override
  State<OtpScreen> createState() => _OtpScreenState();
}

class _OtpScreenState extends State<OtpScreen> {
  final controller = TextEditingController();
  final formKey = GlobalKey<FormState>();

  bool verifying = false;
  bool resending = false;
  bool argumentsLoaded = false;

  String? verificationId;
  String? phone;
  int? resendToken;

  int resendCountdown = 30;
  Timer? resendTimer;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();

    if (argumentsLoaded) return;
    argumentsLoaded = true;

    final arguments =
        ModalRoute.of(context)?.settings.arguments;

    if (arguments is Map<String, dynamic>) {
      verificationId = arguments['verificationId'] as String?;
      phone = arguments['phone'] as String?;

      final token = arguments['resendToken'];
      if (token is int) {
        resendToken = token;
      }

      _startCountdown();
    }
  }

  void _startCountdown() {
    resendTimer?.cancel();

    setState(() {
      resendCountdown = 30;
    });

    resendTimer = Timer.periodic(
      const Duration(seconds: 1),
      (timer) {
        if (!mounted) {
          timer.cancel();
          return;
        }

        if (resendCountdown <= 1) {
          timer.cancel();
          setState(() {
            resendCountdown = 0;
          });
        } else {
          setState(() {
            resendCountdown--;
          });
        }
      },
    );
  }

  void _showMessage(String message) {
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  Future<void> _completeSignIn(
    PhoneAuthCredential credential,
  ) async {
    if (!mounted || verifying) return;

    setState(() {
      verifying = true;
    });

    try {
      final result =
          await FirebaseAuth.instance.signInWithCredential(
        credential,
      );

      if (!mounted) return;

      final verifiedPhone = result.user?.phoneNumber;

      if (verifiedPhone == null || verifiedPhone.isEmpty) {
        throw FirebaseAuthException(
          code: 'missing-phone-number',
          message: 'Firebase could not retrieve your verified number.',
        );
      }

      await AppScope.of(context).loginCitizen(verifiedPhone);

      if (!mounted) return;

      Navigator.pushNamedAndRemoveUntil(
        context,
        '/citizen',
        (_) => false,
      );
    } on FirebaseAuthException catch (e) {
      if (!mounted) return;

      String message;

      switch (e.code) {
        case 'invalid-verification-code':
          message = 'Incorrect OTP. Please try again.';
          break;
        case 'session-expired':
          message = 'OTP expired. Please request a new code.';
          break;
        case 'too-many-requests':
          message = 'Too many attempts. Try again later.';
          break;
        case 'invalid-verification-id':
          message = 'Verification session is invalid. Request a new OTP.';
          break;
        default:
          message = e.message ?? 'Authentication failed.';
      }

      _showMessage(message);
      setState(() {
        verifying = false;
      });
    } catch (e) {
      if (!mounted) return;

      _showMessage('Error: $e');

      setState(() {
        verifying = false;
      });
    }
  }

  Future<void> verify() async {
    if (verifying) return;

    if (!(formKey.currentState?.validate() ?? false)) {
      return;
    }

    if (verificationId == null || verificationId!.isEmpty) {
      _showMessage(
        'Verification session expired. Please request a new OTP.',
      );
      return;
    }

    final credential = PhoneAuthProvider.credential(
      verificationId: verificationId!,
      smsCode: controller.text.trim(),
    );

    await _completeSignIn(credential);
  }

  Future<void> resendOtp() async {
    if (resending || verifying || resendCountdown > 0) {
      return;
    }

    if (phone == null || phone!.isEmpty) {
      _showMessage('Phone number not found. Please log in again.');
      return;
    }

    setState(() {
      resending = true;
    });

    try {
      await FirebaseAuth.instance.verifyPhoneNumber(
        phoneNumber: phone!,
        forceResendingToken: resendToken,

        verificationCompleted: (credential) async {
          await _completeSignIn(credential);
        },

        verificationFailed: (e) {
          if (!mounted) return;

          String message;

          switch (e.code) {
            case 'invalid-phone-number':
              message = 'The phone number is invalid.';
              break;
            case 'too-many-requests':
              message = 'Too many requests. Try again later.';
              break;
            case 'quota-exceeded':
              message = 'SMS quota exceeded. Try again later.';
              break;
            default:
              message = e.message ?? 'Could not resend OTP.';
          }

          setState(() {
            resending = false;
          });

          _showMessage(message);
        },

        codeSent: (newVerificationId, newResendToken) {
          if (!mounted) return;

          setState(() {
            verificationId = newVerificationId;
            resendToken = newResendToken;
            resending = false;
          });

          controller.clear();
          _startCountdown();

          _showMessage('A new OTP has been sent.');
        },

        codeAutoRetrievalTimeout: (newVerificationId) {
          if (!mounted) return;

          setState(() {
            verificationId = newVerificationId;
          });
        },
      );
    } on FirebaseAuthException catch (e) {
      if (!mounted) return;

      setState(() {
        resending = false;
      });

      _showMessage(e.message ?? 'Failed to resend OTP.');
    } catch (e) {
      if (!mounted) return;

      setState(() {
        resending = false;
      });

      _showMessage('Error: $e');
    }
  }

  @override
  void dispose() {
    resendTimer?.cancel();
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Verify number'),
      ),
      body: SingleChildScrollView(
        keyboardDismissBehavior:
            ScrollViewKeyboardDismissBehavior.onDrag,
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
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: const Color(0xFFE5E7EB),
                    ),
                  ),
                  child: const RoadCareLogo(
                    markSize: 40,
                    fontSize: 20,
                  ),
                ),
              ),

              const SizedBox(height: 22),

              const Text(
                'Enter the code',
                style: TextStyle(
                  fontSize: 25,
                  fontWeight: FontWeight.w800,
                ),
              ),

              const SizedBox(height: 8),

              const Text(
                'Enter the 6-digit verification code sent to your phone.',
                style: TextStyle(
                  color: Color(0xFF667085),
                ),
              ),

              const SizedBox(height: 28),

              TextFormField(
                controller: controller,
                keyboardType: TextInputType.number,
                maxLength: 6,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 28,
                  letterSpacing: 10,
                  fontWeight: FontWeight.w700,
                ),
                decoration: const InputDecoration(
                  counterText: '',
                  hintText: '••••••',
                ),
                validator: (value) {
                  if (value == null ||
                      !RegExp(r'^\d{6}$').hasMatch(value.trim())) {
                    return 'Enter the 6-digit OTP';
                  }

                  return null;
                },
              ),

              const SizedBox(height: 14),

              PrimaryButton(
                label: 'Verify & continue',
                onPressed: verify,
              ),

              if (verifying) ...[
                const SizedBox(height: 16),
                const Center(
                  child: CircularProgressIndicator(),
                ),
              ],

              const SizedBox(height: 22),

              Center(
                child: resending
                    ? const CircularProgressIndicator()
                    : TextButton(
                        onPressed:
                            resendCountdown == 0 &&
                                    !verifying
                                ? resendOtp
                                : null,
                        child: Text(
                          resendCountdown > 0
                              ? 'Resend OTP in ${resendCountdown}s'
                              : 'Resend OTP',
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}