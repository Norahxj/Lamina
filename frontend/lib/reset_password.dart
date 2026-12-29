import 'package:flutter/material.dart';
import 'account_form.dart';
import 'accounts.dart';
import 'l10n/generated/strings.dart';
import 'theme.dart';

class ResetPasswordPage extends StatefulWidget {
  const ResetPasswordPage({
    super.key,
    required this.accounts,
    required this.email,
    required this.toggle,
    required this.signIn,
  });
  final Accounts accounts;
  final TextEditingController email;
  final VoidCallback toggle, signIn;

  @override
  State<ResetPasswordPage> createState() => _ResetPasswordPageState();
}

class _ResetPasswordPageState extends State<ResetPasswordPage>
    with AccountRequest {
  final form = GlobalKey<FormState>();
  bool attempted = false;
  bool sent = false;

  Future<void> submit() async {
    setState(() {
      attempted = true;
      sent = false;
    });
    if (busy || !form.currentState!.validate()) return;
    final language = Strings.of(context).localeName;
    final done = await run(
      () =>
          widget.accounts.sendPasswordReset(widget.email.text.trim(), language),
    );
    if (mounted) setState(() => sent = done);
  }

  @override
  Widget build(BuildContext context) {
    final s = Strings.of(context);
    return AccountPage(
      title: s.resetPassword,
      note: s.resetPasswordNote,
      toggle: widget.toggle,
      back: widget.signIn,
      children: [
        Form(
          key: form,
          autovalidateMode: attempted
              ? AutovalidateMode.onUserInteraction
              : AutovalidateMode.disabled,
          child: EmailField(widget.email, submit: submit),
        ),
        const SizedBox(height: Space.lg),
        if (sent) ...[
          AccountNotice(s.resetSent),
          const SizedBox(height: Space.lg),
        ],
        if (failure case final Object error) ...[
          AccountNotice(accountMessage(s, error), isError: true),
          const SizedBox(height: Space.lg),
        ],
        SubmitButton(
          sent ? s.sendAgain : s.sendResetLink,
          busy: busy,
          onPressed: submit,
        ),
      ],
    );
  }
}
