---
slug: admin-users-and-invitations
title: Managing users, roles, and invitations
summary: Invite facilitators and administrators, resend invitations, change roles, disable or delete accounts, and reset two-step sign-in.
chapter: admin
section: People & access
areas: admin-users
audience: admin
order: 20
keywords: users, invite someone, invitation, resend invitation, facilitator, administrator, role, disable user, enable user, delete user, password reset, sign out everywhere, turn off two-step sign-in, locked out
---

## How do I invite a new facilitator or administrator?

1. Open **Admin › Users** (`/admin/users`) and click **Invite someone**.
2. Enter **First name**, **Last name**, and **Email**.
3. Choose their **Role**: **Facilitator** or **Administrator**.
4. Click **Send invitation**.

The app emails a sealed invitation link valid for **7 days** so the person chooses their own password. Inviting someone (or resending an invitation) does not ask you to re-confirm your own password, and every invitation is recorded in the Audit Log.

## How do I check user status or edit an account?

The **Users** table shows each person's **Role**, **Status** (**Active**, **Invited**, **Disabled**, or **Unconfirmed**), **Two-step** state (**On**, **Needed**, or **Off**), and **Last sign-in**. Use **Search users...** to filter quickly.

Click any user to open **User details**, then click **Edit** to update their name, email address (which sends a confirmation link or re-sends a pending invitation), or role. Changing a user's role signs them out everywhere immediately.

> **Note:** Editing, disabling, enabling, or deleting accounts — as well as sending password resets, signing users out, or resetting their two-step sign-in — requires a recent sign-in (within the last 15 minutes).

## How do I help a locked-out user or revoke access?

From **User details**, use the **Access** card and top-bar actions:

- **Send the invitation again** — resends the 7-day setup link for pending **Invited** accounts.
- **Send a password reset link** — emails a one-time reset link to an **Active** user.
- **Sign out everywhere** — ends all open browser sessions and disconnects live tabs immediately.
- **Turn off two-step sign-in** — unlocks a user who lost both their phone and backup codes. It signs them out everywhere and emails them a security notice.
- **Disable** / **Enable** — suspends sign-in immediately without deleting the user's events, or restores access later.
- **Delete permanently** — permanently deletes the user and all events they own (interactions in other people's events stay anonymous).

## What built-in safety guards protect administrator accounts?

To prevent accidental lockouts, the app refuses to let you demote, disable, or delete **yourself**, and always prevents demoting, disabling, or deleting the **last active administrator**.
