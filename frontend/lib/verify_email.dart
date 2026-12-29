import 'package:flutter/material.dart';
import 'account_form.dart';
import 'accounts.dart';
import 'components.dart';
import 'l10n/generated/strings.dart';
import 'theme.dart';

class VerifyEmailPage extends StatefulWidget {
  const VerifyEmailPage({
    super.key,
    required this.accounts,
    required this.email,
    required this.toggle,
    required this.sendNow,
  });
  final Accounts accounts;
  final String email;
  final VoidCallback toggle;
  final bool sendNow;

  @override
  State<VerifyEmailPage> createState() => _VerifyEmailPageState();
}

class _VerifyEmailPageState extends State<VerifyEmailPage> with AccountRequest {
  late final AppLifecycleListener returned;
  bool sent = false;
  bool pending = false;

  @override
  void initState() {
    super.initState();
    returned = AppLifecycleListener(onResume: checkOnReturn);
    if (widget.sendNow) {
      WidgetsBinding.instance.addPostFrameCallback((_) => send());
    }
  }

  @override
  void dispose() {
    returned.dispose();
    super.dispose();
  }

  Future<void> send() async {
    final language = Strings.of(context).localeName;
    setState(() => sent = pending = false);
    final done = await run(() => widget.accounts.sendVerification(language));
    if (mounted) setState(() => sent = done);
  }

  Future<void> check() async {
    var verified = false;
    setState(() => pending = false);
    final done = await run(
      () async => verified = await widget.accounts.refresh(),
    );
    if (mounted) setState(() => pending = done && !verified);
  }

  Future<void> checkOnReturn() async {
    try {
      await widget.accounts.refresh();
    } on AccountFailure {
      return;
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = Strings.of(context);
    return AccountPage(
      title: s.verifyEmail,
      note: s.verifyEmailNote,
      toggle: widget.toggle,
      children: [
        Text(
          widget.email,
          textDirection: TextDirection.ltr,
          textAlign: s.localeName == 'ar' ? TextAlign.right : TextAlign.left,
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: Space.lg),
        if (pending)
          AccountNotice(s.stillUnverified, isError: true)
        else if (failure case final Object error)
          AccountNotice(accountMessage(s, error), isError: true)
        else if (sent)
          AccountNotice(s.verificationSent),
        const SizedBox(height: Space.lg),
        SubmitButton(s.verified, busy: busy, onPressed: check),
        const SizedBox(height: Space.sm),
        ActionLink(sent ? s.sendAgain : s.sendVerification, busy ? null : send),
        ActionLink(
          s.otherEmail,
          busy ? null : () => run(widget.accounts.signOut),
        ),
      ],
    );
  }
}
