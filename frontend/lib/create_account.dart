import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'account_form.dart';
import 'accounts.dart';
import 'components.dart';
import 'l10n/generated/strings.dart';
import 'theme.dart';

const minimumPasswordLength = 8;

class CreateAccountPage extends StatefulWidget {
  const CreateAccountPage({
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
  State<CreateAccountPage> createState() => _CreateAccountPageState();
}

class _CreateAccountPageState extends State<CreateAccountPage>
    with AccountRequest, AccountForm {
  final password = TextEditingController();

  @override
  void dispose() {
    password.dispose();
    super.dispose();
  }

  Future<void> submit() async {
    if (busy || !accepts(widget.email.text)) return;
    final done = await run(
      () => widget.accounts.create(widget.email.text.trim(), password.text),
    );
    if (done) TextInput.finishAutofillContext();
  }

  @override
  Widget build(BuildContext context) {
    final s = Strings.of(context);
    return AccountPage(
      title: s.createAccount,
      note: s.createAccountNote,
      toggle: widget.toggle,
      back: widget.signIn,
      children: [
        Form(
          key: form,
          autovalidateMode: validation,
          child: AutofillGroup(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: Space.lg,
              children: [
                EmailField(widget.email, focus: emailFocus),
                PasswordField(
                  password,
                  isNew: true,
                  focus: passwordFocus,
                  submit: submit,
                  validator: (value) => value!.length < minimumPasswordLength
                      ? s.passwordRule
                      : null,
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: Space.lg),
        if (failure case final Object error) ...[
          AccountNotice(
            accountMessage(s, error),
            isError: true,
            actionLabel: isEmailInUse(error) ? s.signIn : null,
            action: widget.signIn,
          ),
          const SizedBox(height: Space.lg),
        ],
        SubmitButton(s.createAccount, busy: busy, onPressed: submit),
        const SizedBox(height: Space.md),
        Text(s.accountPrivacy, style: Theme.of(context).textTheme.bodyMedium),
        const SizedBox(height: Space.sm),
        Wrap(
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [Text(s.haveAccount), ActionLink(s.signIn, widget.signIn)],
        ),
      ],
    );
  }
}
