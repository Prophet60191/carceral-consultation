---
slug: account-two-factor
title: Setting up two-step sign-in
summary: Protect your account with an authenticator app, save single-use backup codes, and know what to do if you lose your phone.
chapter: account
section: Security
areas: account
audience: facilitator
order: 20
keywords: two-step, two-factor, 2fa, mfa, totp, authenticator app, qr code, backup codes, recovery codes, locked out, required by administrator
---

## How do I turn on two-step sign-in?

1. Open **My account** (`/users/settings`).
2. Under **Personal information**, turn on the **Two-step sign-in** switch (or open **Two-step sign-in** and click **Set up two-step sign-in**). If you signed in more than 15 minutes ago, confirm your password first.
3. Open an authenticator app on your phone and scan the QR code (or type the manual key).
4. Enter the 6-digit code from your app and click **Turn on**.
5. **Save your backup codes:** Ten single-use backup codes appear **once**. Store them in a safe place (such as a password manager or printed copy) and click **I've saved them**.

## How do I manage or replace backup codes?

Open **My account** › **Backup codes** (`/users/settings/two_factor`) to see how many unused backup codes remain (`N left`).

Click **Make new codes** (requires a recent sign-in) to generate a fresh set of 10 codes. Creating new codes invalidates any unused older codes immediately.

## How do I turn off two-step sign-in — or recover if locked out?

- **Turn off:** Toggle **Two-step sign-in** off on **My account** (or click **Turn off two-step sign-in** on the Two-step page), confirm your password, and confirm the dialog. A security notice is emailed to your address.
- **When required by your administrator:** If your administrator turned on **Require two-step sign-in for everyone**, the switch shows *"Required by your administrator"* and cannot be turned off. Anyone who signs in without 2FA set up is taken straight to the setup page.
- **Lost phone and no backup codes:** Ask an administrator to open your profile under **Admin › Users** and click **Turn off two-step sign-in**.
