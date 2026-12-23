import 'package:flutter/foundation.dart';

import 'register_form_options.dart';

class RegisterProvider extends ChangeNotifier {
  bool loadingOptions = false;
  bool sendingCode = false;
  bool submitting = false;
  String? error;
  RegisterFormOptions? options;
  String? phoneDisplay;
  int resendSecondsLeft = 0;
  bool get canResend => resendSecondsLeft <= 0 && !sendingCode;

  Future<void> loadOptions() async {
    loadingOptions = true;
    error = null;
    notifyListeners();
    await Future<void>.delayed(const Duration(milliseconds: 400));
    options = RegisterFormOptions.demo();
    loadingOptions = false;
    notifyListeners();
  }

  Future<bool> sendCode({
    required String name,
    required String phone,
    required String email,
    required String region,
    required String district,
    required String address,
    required String schoolType,
  }) async {
    sendingCode = true;
    error = null;
    notifyListeners();
    await Future<void>.delayed(const Duration(milliseconds: 800));
    phoneDisplay = phone.startsWith('+') ? phone : '+$phone';
    sendingCode = false;
    resendSecondsLeft = 60;
    _tickResend();
    notifyListeners();
    return true;
  }

  void _tickResend() async {
    while (resendSecondsLeft > 0) {
      await Future<void>.delayed(const Duration(seconds: 1));
      resendSecondsLeft -= 1;
      notifyListeners();
    }
  }

  Future<String?> submit({
    required String name,
    required String phone,
    required String email,
    required String region,
    required String district,
    required String address,
    required String schoolType,
    required String verificationCode,
  }) async {
    submitting = true;
    error = null;
    notifyListeners();
    await Future<void>.delayed(const Duration(milliseconds: 900));
    if (verificationCode != '123456' && verificationCode.length != 6) {
      submitting = false;
      error = 'Invalid verification code';
      notifyListeners();
      return null;
    }
    submitting = false;
    notifyListeners();
    return 'School registered successfully';
  }

  void resetCodeStep() {
    error = null;
    submitting = false;
    notifyListeners();
  }
}
