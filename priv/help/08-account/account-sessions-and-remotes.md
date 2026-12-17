---
slug: account-sessions-and-remotes
title: Managing active sessions, devices, and linked remotes
summary: See every browser signed into your account, sign out remote devices, link or unlink CC Remotes, and review recent account activity.
chapter: account
section: Security
areas: account
audience: facilitator
order: 30
keywords: sessions, activity, where you're signed in, sign out everywhere else, recent activity, remotes, link remote, confirm it's you, sudo mode, new device email, accounts linked
---

## How do I see where I am signed in and sign out other devices?

Open **My account** › **Sessions and activity** (**View**, `/users/settings/security`):

- **Where you're signed in** lists every active browser session with its browser name, sign-in timestamp (UTC), IP address, and a **This browser** badge on your current session.
- Click **Sign out** on any other session to end it immediately, or click **Sign out everywhere else** and confirm to disconnect every other browser and phone right away.

When you sign in from a browser the app has not seen before, you automatically receive a new-device alert email.

## How do I manage linked remotes and review recent activity?

- **Remotes** — enter an 8-letter pairing code and click **Link remote** to pair a [CC Remote puck](/help/presenter-remote), or click **Unlink** to revoke an existing remote immediately.
- **Recent activity** — shows the 30 most recent security and account events from the Audit Log for your account (including any actions an administrator took on your account).

## Why does the app sometimes ask me to "Confirm it's you"?

Sensitive account actions require a sign-in from the last **15 minutes** (often called re-confirmation). If your session is older than 15 minutes, the app opens **Confirm it's you** (`/users/confirm_password`) asking for your password (and authenticator code if two-step sign-in is on), then returns you right where you were.

Actions that ask you to confirm include changing your email, deleting your account, toggling two-step sign-in, and generating new backup codes.

## What is the Accounts linked card?

If your account is connected to an outside single sign-on provider (OIDC) or a learning management system (LTI), **My account** displays an **Accounts linked** card showing each connection and its approval status. If unlinking is enabled on your server and you unlink your last external login, the app prompts you to **Set a new password** first so you are never locked out.
