import 'package:flutter/material.dart';
import 'accounts.dart';
import 'create_account.dart';
import 'reset_password.dart';
import 'sign_in.dart';
import 'verify_email.dart';

enum AccountStep { signIn, create, reset }

class AccountGate extends StatefulWidget {
  const AccountGate({
    super.key,
    required this.accounts,
    required this.account,
    required this.toggle,
  });
  final Accounts accounts;
  final Account? account;
  final VoidCallback toggle;

  @override
  State<AccountGate> createState() => _AccountGateState();
}

class _AccountGateState extends State<AccountGate> {
  final email = TextEditingController();
  AccountStep step = AccountStep.signIn;

  @override
  void dispose() {
    email.dispose();
    super.dispose();
  }

  void show(AccountStep value) => setState(() => step = value);

  @override
  Widget build(BuildContext context) {
    if (widget.account case final Account account) {
      return VerifyEmailPage(
        accounts: widget.accounts,
        email: account.email,
        toggle: widget.toggle,
        sendNow: step == AccountStep.create,
      );
    }
    return PopScope(
      canPop: step == AccountStep.signIn,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) show(AccountStep.signIn);
      },
      child: switch (step) {
        AccountStep.signIn => SignInPage(
          accounts: widget.accounts,
          email: email,
          toggle: widget.toggle,
          create: () => show(AccountStep.create),
          forgot: () => show(AccountStep.reset),
        ),
        AccountStep.create => CreateAccountPage(
          accounts: widget.accounts,
          email: email,
          toggle: widget.toggle,
          signIn: () => show(AccountStep.signIn),
        ),
        AccountStep.reset => ResetPasswordPage(
          accounts: widget.accounts,
          email: email,
          toggle: widget.toggle,
          signIn: () => show(AccountStep.signIn),
        ),
      },
    );
  }
}
