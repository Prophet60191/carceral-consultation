---
slug: admin-brand-icons-and-legal
title: Browser icons, phone home-screen icons, About, and Privacy
summary: Upload a browser and phone home-screen icon, set the home-screen label, and configure the AGPL-3.0 About source link and Privacy contact.
chapter: admin
section: Branding & appearance
areas: admin-brand
audience: admin
order: 35
keywords: browser icon, favicon, home screen, apple-touch-icon, home-screen name, short name, manifest, source code, source code address, about page, agpl, license, privacy, privacy contact email, emails, lms icon
---

## How do I set the Browser icon and phone home-screen icon?

Open **Admin › Brand** (`/admin/brand`) and scroll to the **Browser icon** card:

1. Upload a **square PNG** up to **1 MB** (at least **64 × 64 px**; **180 × 180 px or larger** is required for phones, and **512 × 512 px** gives the sharpest result). Unlike Logo and Mark, the Browser icon is shown in its original colors.
2. Check the live previews right inside the card: three tab/bookmark sizes on the left, and the rounded **phone home-screen icon** with its label on the right.
3. Click **Replace image** to update it or **Remove** to revert to the default icon.

> **Tip:** If your uploaded icon is smaller than 180 × 180 px (or if no icon is uploaded), the app automatically generates a solid-background phone home-screen icon using your **Short mark** letters so iPhones never fill transparency with black.

## How do I change the Home-screen name?

When someone saves the app to an iPhone or Android home screen, a short label appears beneath the icon:

1. In the **Name and description** card on **Admin › Brand**, enter a **Home-screen name** (up to **12 characters** — phones truncate longer labels).
2. Click **Save**.

If left blank, the app uses your **Organization name** when it fits within 12 characters, or falls back to your **Short mark**.

## How do I update the Source code link on the About page?

This application is licensed under the GNU Affero General Public License v3 (AGPL-3.0), which requires anyone running a modified copy over a network to provide a link to its source code:

1. Scroll to the **Source code** card on **Admin › Brand**.
2. Enter your repository URL in **Source code address** and click **Save**.
3. Click **See the About page** (`/about`) to verify the public credits, license notice, and **Get the source code** link.

## How do I set the Privacy contact email?

1. Scroll to the **Privacy** card on **Admin › Brand**.
2. Enter the address where users or attendees can send privacy questions or deletion requests under **Privacy contact email**.
3. Click **Save**, then click **See the privacy page** (`/privacy`) to check how it reads. If left blank, the contact line is omitted from the privacy page.

## How does branding appear in emails, LMS tools, and error pages?

- **Emails:** Because email clients cannot recolor monochrome mask logos reliably, outbound emails display your **Organization name** in plain text. The sender display name uses `MAIL_FROM_NAME` if set on the server, otherwise your **Organization name**.
- **LMS / LTI registrations:** Your **Browser icon** and **Organization name** are shared when registering the app with a learning management system.
- **Error pages (404 / 500):** Error pages intentionally skip database brand lookups so they still render cleanly if the database is temporarily unavailable.
