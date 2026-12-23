import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/l10n/locale_provider.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_feedback.dart';
import '../../../core/widgets/password_fields.dart';
import '../../auth/data/auth_api.dart';
import '../../auth/data/auth_provider.dart';

/// Shown right after login when the school requires a new password.
class TeacherForcePasswordScreen extends StatefulWidget {
  const TeacherForcePasswordScreen({super.key});

  @override
  State<TeacherForcePasswordScreen> createState() =>
      _TeacherForcePasswordScreenState();
}

class _TeacherForcePasswordScreenState
    extends State<TeacherForcePasswordScreen> {
  final _current = TextEditingController();
  final _next = TextEditingController();
  final _confirm = TextEditingController();
  bool _saving = false;

  @override
  void dispose() {
    _current.dispose();
    _next.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final l = context.read<LocaleProvider>();
    final auth = context.read<AuthProvider>();
    if (_current.text.isEmpty) {
      showAppToast(
        context,
        l.t('Weka nenosiri la sasa', 'Enter the current password'),
        error: true,
      );
      return;
    }
    if (_next.text.length < 8) {
      showAppToast(
        context,
        l.t(
          'Nenosiri jipya liwe na herufi 8 au zaidi',
          'New password must be at least 8 characters',
        ),
        error: true,
      );
      return;
    }
    if (_next.text != _confirm.text) {
      showAppToast(
        context,
        l.t('Manenosiri hayafanani', 'Passwords do not match'),
        error: true,
      );
      return;
    }
    setState(() => _saving = true);
    try {
      await context.read<AuthApi>().changePassword(
        currentPassword: _current.text,
        password: _next.text,
        confirmation: _confirm.text,
      );
      // The router moves on to the home screen once this flag is cleared.
      await auth.clearForcePasswordChange();
    } catch (e) {
      if (!mounted) return;
      showAppToast(context, friendlyError(e), error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.watch<LocaleProvider>();
    final auth = context.read<AuthProvider>();
    return Scaffold(
      backgroundColor: context.palette.page,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 24, 20, 24),
          children: [
            const Icon(
              Icons.lock_reset_rounded,
              size: 56,
              color: AppColors.primary,
            ),
            const SizedBox(height: 14),
            Text(
              l.t('Badilisha nenosiri lako', 'Change your password'),
              style: const TextStyle(
                fontFamily: 'Century Gothic',
                fontSize: 20,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              l.t(
                'Umeingia kwa nenosiri la awali. Weka nenosiri jipya ili kuendelea.',
                'You signed in with the default password. Set a new one to continue.',
              ),
              style: TextStyle(
                fontFamily: 'Century Gothic',
                color: context.palette.muted,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 22),
            ChangePasswordFields(
              current: _current,
              next: _next,
              confirm: _confirm,
            ),
            const SizedBox(height: 24),
            SizedBox(
              height: 52,
              child: ElevatedButton(
                onPressed: _saving ? null : _submit,
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                child: _saving
                    ? const SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : Text(
                        l.t('Hifadhi na uendelee', 'Save and continue'),
                        style: const TextStyle(
                          fontFamily: 'Century Gothic',
                          fontWeight: FontWeight.w800,
                        ),
                      ),
              ),
            ),
            const SizedBox(height: 8),
            TextButton(
              onPressed: () => auth.logout(),
              child: Text(l.t('Toka', 'Sign out')),
            ),
          ],
        ),
      ),
    );
  }
}
