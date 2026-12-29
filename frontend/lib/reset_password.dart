import 'package:flutter/material.dart';
import 'account_form.dart';
import 'accounts.dart';
import 'components.dart';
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
    with AccountRequest, AccountForm {
  bool sent = false;

  Future<void> submit() async {
    if (busy) return;
    setState(() => sent = false);
    if (!accepts(widget.email.text)) return;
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
          autovalidateMode: validation,
          child: EmailField(widget.email, focus: emailFocus, submit: submit),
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
          key: const ValueKey('submit'),
          sent ? s.signIn : s.sendResetLink,
          busy: busy,
          onPressed: sent ? widget.signIn : submit,
        ),
        if (sent) ...[
          const SizedBox(height: Space.sm),
          ActionLink(s.sendAgain, submit),
        ],
      ],
    );
  }
}
