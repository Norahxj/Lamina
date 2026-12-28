import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'account_form.dart';
import 'accounts.dart';
import 'components.dart';
import 'l10n/generated/strings.dart';
import 'theme.dart';

class SignInPage extends StatefulWidget {
  const SignInPage({
    super.key,
    required this.accounts,
    required this.email,
    required this.toggle,
    required this.create,
    required this.forgot,
  });
  final Accounts accounts;
  final TextEditingController email;
  final VoidCallback toggle, create, forgot;

  @override
  State<SignInPage> createState() => _SignInPageState();
}

class _SignInPageState extends State<SignInPage> with AccountRequest {
  final form = GlobalKey<FormState>();
  final password = TextEditingController();
  bool attempted = false;

  @override
  void dispose() {
    password.dispose();
    super.dispose();
  }

  Future<void> submit() async {
    setState(() => attempted = true);
    if (busy || !form.currentState!.validate()) return;
    final done = await run(
      () => widget.accounts.signIn(widget.email.text.trim(), password.text),
    );
    if (done) TextInput.finishAutofillContext();
  }

  @override
  Widget build(BuildContext context) {
    final s = Strings.of(context);
    return AccountPage(
      title: s.signIn,
      note: s.signInNote,
      toggle: widget.toggle,
      children: [
        Form(
          key: form,
          autovalidateMode: attempted
              ? AutovalidateMode.onUserInteraction
              : AutovalidateMode.disabled,
          child: AutofillGroup(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: Space.lg,
              children: [
                EmailField(widget.email),
                PasswordField(
                  password,
                  submit: submit,
                  validator: (value) =>
                      value!.isEmpty ? s.passwordMissing : null,
                ),
              ],
            ),
          ),
        ),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: ActionLink(s.forgotPassword, widget.forgot),
        ),
        const SizedBox(height: Space.sm),
        if (failure case final Object error) ...[
          AccountNotice(accountMessage(s, error), isError: true),
          const SizedBox(height: Space.lg),
        ],
        SubmitButton(s.signIn, busy: busy, onPressed: submit),
        const SizedBox(height: Space.lg),
        Wrap(
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(s.noAccount),
            ActionLink(s.createAccount, widget.create),
          ],
        ),
      ],
    );
  }
}
