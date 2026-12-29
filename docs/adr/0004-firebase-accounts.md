# 0004: Use Firebase Authentication for accounts

Date: 2026-12-28. Status: accepted.

## Context

People signed in through a Cloudflare Access page that emails a new code each time. The owner wants an ordinary email and password. That needs password storage, email confirmation and password reset. The Render database is on a free plan that expires after 30 days, and free Render services cannot send email over SMTP.

## Decision

Firebase Authentication holds the accounts and sends the emails. The Flutter app signs in through the official SDK. The Cloudflare Worker verifies the ID token before any API request, and only a confirmed email is accepted. FastAPI and the database do not change. The whole beta stays behind sign-in until the plant content has been reviewed.

## Alternatives

- Accounts in our own database: full control, but we would maintain password security ourselves, add an email provider and risk losing accounts with the free database.
- Supabase Auth: its built-in email sender is meant for testing, so it also needs an email provider.
- Keep Cloudflare Access: no work, but no passwords, and a limit of 50 free users.

## Consequences

Google stores the email addresses and password hashes. The app loads the Firebase script from Google when it starts. The Flutter files become public, and the API does not. The `users` table stays unused. When saved plants are built, they need a column for the Firebase user ID.
