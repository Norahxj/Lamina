import 'package:flutter/material.dart';
import 'accounts.dart';
import 'l10n/generated/strings.dart';
import 'theme.dart';

final _email = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

String? checkEmail(Strings s, String? value) =>
    _email.hasMatch(value?.trim() ?? '') ? null : s.emailInvalid;

String accountMessage(Strings s, Object failure) {
  final error = failure is AccountFailure
      ? failure.error
      : AccountError.unknown;
  return switch (error) {
    AccountError.wrongCredentials => s.wrongCredentials,
    AccountError.emailInUse => s.emailInUse,
    AccountError.invalidEmail => s.emailInvalid,
    AccountError.weakPassword => s.passwordRule,
    AccountError.tooManyAttempts => s.tooManyAttempts,
    AccountError.offline => s.offline,
    AccountError.unknown => s.accountError,
  };
}

bool isEmailInUse(Object failure) =>
    failure is AccountFailure && failure.error == AccountError.emailInUse;

mixin AccountRequest<T extends StatefulWidget> on State<T> {
  bool busy = false;
  Object? failure;

  Future<bool> run(Future<void> Function() action) async {
    setState(() {
      busy = true;
      failure = null;
    });
    try {
      await action();
    } catch (error) {
      failure = error;
    }
    if (mounted) setState(() => busy = false);
    return failure == null;
  }
}

mixin AccountForm<T extends StatefulWidget> on AccountRequest<T> {
  final form = GlobalKey<FormState>();
  final emailFocus = FocusNode();
  final passwordFocus = FocusNode();
  bool attempted = false;

  AutovalidateMode get validation => attempted
      ? AutovalidateMode.onUserInteraction
      : AutovalidateMode.disabled;

  @override
  void dispose() {
    emailFocus.dispose();
    passwordFocus.dispose();
    super.dispose();
  }

  bool accepts(String email) {
    setState(() => attempted = true);
    if (form.currentState!.validate()) return true;
    final emailIsValid = checkEmail(Strings.of(context), email) == null;
    (emailIsValid ? passwordFocus : emailFocus).requestFocus();
    return false;
  }
}

class AccountPage extends StatelessWidget {
  const AccountPage({
    super.key,
    required this.title,
    required this.note,
    required this.toggle,
    required this.children,
    this.back,
  });
  final String title, note;
  final VoidCallback toggle;
  final VoidCallback? back;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final s = Strings.of(context);
    final t = Theme.of(context).textTheme;
    final wide = MediaQuery.sizeOf(context).width >= 680;
    return Scaffold(
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: SingleChildScrollView(
            padding: EdgeInsets.symmetric(
              horizontal: Space.lg,
              vertical: wide ? Space.xxl * 2 : Space.sm,
            ),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      if (back != null) BackButton(onPressed: back),
                      const Expanded(child: Wordmark()),
                      IconButton(
                        tooltip: s.localeName == 'ar' ? 'English' : 'العربية',
                        onPressed: toggle,
                        icon: const Icon(Icons.translate),
                      ),
                    ],
                  ),
                  const SizedBox(height: Space.xl),
                  Semantics(
                    header: true,
                    child: Text(title, style: t.headlineSmall),
                  ),
                  const SizedBox(height: Space.xs),
                  Text(note, style: t.bodyLarge),
                  const SizedBox(height: Space.xl),
                  ...children,
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class Wordmark extends StatelessWidget {
  const Wordmark({super.key, this.color = Palette.green});
  final Color color;

  @override
  Widget build(BuildContext context) => Row(
    spacing: Space.sm,
    children: [
      const CircleAvatar(
        radius: 18,
        backgroundColor: Palette.yellow,
        child: Icon(Icons.spa_outlined, color: Palette.green, size: 21),
      ),
      Flexible(
        child: Text(
          'Lamina',
          style: TextStyle(
            fontFamily: 'Inter',
            fontWeight: FontWeight.w600,
            fontSize: 21,
            color: color,
          ),
        ),
      ),
    ],
  );
}

class EmailField extends StatelessWidget {
  const EmailField(
    this.controller, {
    super.key,
    required this.focus,
    this.submit,
  });
  final TextEditingController controller;
  final FocusNode focus;
  final VoidCallback? submit;

  @override
  Widget build(BuildContext context) {
    final s = Strings.of(context);
    return TextFormField(
      controller: controller,
      focusNode: focus,
      style: const TextStyle(color: Palette.ink),
      textDirection: TextDirection.ltr,
      keyboardType: TextInputType.emailAddress,
      textInputAction: submit == null
          ? TextInputAction.next
          : TextInputAction.done,
      autofillHints: const [AutofillHints.username, AutofillHints.email],
      autocorrect: false,
      validator: (value) => checkEmail(s, value),
      onFieldSubmitted: submit == null ? null : (_) => submit!(),
      decoration: fieldDecoration(context, s.email),
    );
  }
}

class PasswordField extends StatefulWidget {
  const PasswordField(
    this.controller, {
    super.key,
    required this.focus,
    required this.submit,
    required this.validator,
    this.isNew = false,
  });
  final TextEditingController controller;
  final FocusNode focus;
  final VoidCallback submit;
  final FormFieldValidator<String> validator;
  final bool isNew;

  @override
  State<PasswordField> createState() => _PasswordFieldState();
}

class _PasswordFieldState extends State<PasswordField> {
  bool visible = false;

  @override
  Widget build(BuildContext context) {
    final s = Strings.of(context);
    return TextFormField(
      controller: widget.controller,
      focusNode: widget.focus,
      style: const TextStyle(color: Palette.ink),
      textDirection: TextDirection.ltr,
      obscureText: !visible,
      textInputAction: TextInputAction.done,
      autofillHints: [
        widget.isNew ? AutofillHints.newPassword : AutofillHints.password,
      ],
      validator: widget.validator,
      onFieldSubmitted: (_) => widget.submit(),
      decoration: fieldDecoration(context, s.password).copyWith(
        helperText: widget.isNew ? s.passwordRule : null,
        suffixIcon: IconButton(
          tooltip: visible ? s.hidePassword : s.showPassword,
          onPressed: () => setState(() => visible = !visible),
          icon: Icon(
            visible ? Icons.visibility_off_outlined : Icons.visibility_outlined,
          ),
        ),
      ),
    );
  }
}

InputDecoration fieldDecoration(BuildContext context, String label) {
  final error = Theme.of(context).colorScheme.error;
  OutlineInputBorder border(Color color, [double width = 1]) =>
      OutlineInputBorder(
        borderRadius: BorderRadius.circular(Space.md),
        borderSide: BorderSide(color: color, width: width),
      );
  return InputDecoration(
    labelText: label,
    floatingLabelBehavior: FloatingLabelBehavior.always,
    filled: true,
    fillColor: Palette.white,
    errorMaxLines: 3,
    helperMaxLines: 3,
    enabledBorder: border(Palette.muted),
    focusedBorder: border(Palette.green, 2),
    errorBorder: border(error),
    focusedErrorBorder: border(error, 2),
  );
}

class SubmitButton extends StatelessWidget {
  const SubmitButton(
    this.label, {
    super.key,
    required this.busy,
    required this.onPressed,
  });
  final String label;
  final bool busy;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => FilledButton(
    style: FilledButton.styleFrom(minimumSize: const Size(48, 52)),
    onPressed: busy ? () {} : onPressed,
    child: Row(
      mainAxisAlignment: MainAxisAlignment.center,
      spacing: Space.sm,
      children: [
        if (busy)
          const SizedBox.square(
            dimension: 18,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: Palette.white,
            ),
          ),
        Flexible(child: Text(label)),
      ],
    ),
  );
}

class AccountNotice extends StatelessWidget {
  const AccountNotice(
    this.message, {
    super.key,
    this.isError = false,
    this.actionLabel,
    this.action,
  });
  final String message;
  final bool isError;
  final String? actionLabel;
  final VoidCallback? action;

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: DecoratedBox(
      decoration: BoxDecoration(
        color: isError ? Palette.butter : Palette.sage,
        borderRadius: BorderRadius.circular(Space.md),
      ),
      child: Padding(
        padding: const EdgeInsets.all(Space.md),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: Space.sm,
          children: [
            Icon(
              isError ? Icons.error_outline : Icons.mark_email_read_outlined,
              color: Palette.ink,
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(message, style: const TextStyle(color: Palette.ink)),
                  if (actionLabel case final String label) ...[
                    const SizedBox(height: Space.sm),
                    OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Palette.ink,
                        minimumSize: const Size(48, 48),
                      ),
                      onPressed: action,
                      child: Text(label),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
