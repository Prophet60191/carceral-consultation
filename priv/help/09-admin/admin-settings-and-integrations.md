---
slug: admin-settings-and-integrations
title: Global settings, transcription, LTI 1.3, and OIDC
summary: Configure server-wide Mistral transcription, require two-step sign-in, enable and approve LTI 1.3 LMS platforms, and manage OIDC providers.
chapter: admin
section: Settings & integrations
areas: admin-settings
audience: admin
order: 40
keywords: settings, transcription settings, mistral api key, default language, clear api key, lti settings, enable lti, lti platforms, approve, revoke, two-step sign-in, require two-step, oidc providers, sso, lms
---

## How do I configure global Transcription settings?

Open **Admin › Settings** (`/admin/settings`). Under **Transcription settings**:

1. Turn on **Enable transcription feature globally** (when off, facilitators do not see **Transcription** in **Add an interaction**).
2. Enter your **Mistral API Key** (stored encrypted; leave blank on later saves to keep the existing key, or click **Clear** to remove it).
3. Pick a **Default language** for new transcription sessions (facilitators can override this per event).
4. Click **Save settings**.

## How do I require two-step sign-in for everyone?

Under **Sign-in security** on **Admin › Settings**:

1. Turn on **Require two-step sign-in for everyone** and click **Save settings** (requires a sign-in within the last 15 minutes).
2. When enabled, every password-based account — administrators included — must set up an authenticator app and cannot turn two-step sign-in off.
3. Users signing in through an outside provider (OIDC or an LMS) are not prompted, as their identity provider handles sign-in checks.

## How do I enable LTI 1.3 and approve LMS platforms?

1. Under **LTI Settings** on **Admin › Settings**, turn on **Enable LTI globally** and click **Save settings**. When disabled, all LTI launches and outbound LMS calls are blocked while existing registrations and quiz data are preserved.
2. Once LTI is enabled, **LTI Platforms** (`/admin/lti_platforms`) appears in the Admin sidebar.
3. Platforms registered by non-administrators start in **Pending** status and cannot launch or sign users in until an administrator clicks **Approve**.
4. Click **Revoke** (and confirm **Revoke this platform?**) to block a previously approved platform immediately.

## How do I configure OIDC single sign-on providers?

OIDC providers are managed at `/admin/oidc_providers` (accessible directly by administrators):

- Click **New provider** (or **Edit** on an existing row) to configure **Name**, **Issuer URL**, **Client ID**, **Client Secret** (never recorded in Audit Logs), **Redirect URI**, **Scope** (defaults to `openid email profile`), **Response Type**, **Response Mode**, and the **Active** checkbox.
- Use **Search providers...** to locate existing configurations and toggle **Active** to enable or pause a provider without deleting it.
