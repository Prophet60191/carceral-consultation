---
slug: admin-dashboard-and-events
title: Admin dashboard and managing all events
summary: Monitor platform growth on the Admin dashboard, open or manage any facilitator's event, and export or delete transcriptions.
chapter: admin
section: Overview & events
areas: admin-events
audience: admin
order: 10
keywords: admin, dashboard, total users, total events, active events, user growth, event creation, recent events, admin events, open event, delete event, delete transcription, back to event
---

## What is on the Admin dashboard?

Open **Account menu** › **Admin** (`/admin`) to view platform health at a glance. Charts refresh automatically every 30 seconds:

- **Summary cards:** **Total users**, **Total events** (each with month-over-month change), and **Active events** (*"Currently running"*).
- **30-day charts:** **User growth** and **Event creation**.
- **Recent events:** The five most recent events with owner, join code, peak attendance, status (**Completed**, **Scheduled**, or **Active**), an **Edit** button, and a **View all events** link.

Use **Back to event** (or **Back to app**) at the bottom of the left sidebar — or the breadcrumb trail below the top bar — to return directly to the event you came from.

## How do I view, open, edit, or delete any event?

Open **Events** (`/admin/events`) in the Admin sidebar:

- Type in **Search events...** to filter by event name, code, or owner.
- Click **Open** on any row to jump straight into that event's Manage screen (`/e/CODE/manage`) as an administrator.
- Click an event to open **Event details**, where you can click **Open event**, **Edit** (to change **Name**, **Code**, **Started at**, or **Expired at** without changing the owner), or **Delete permanently** (asks for confirmation and removes all slides, interactions, and responses).
- When creating an event from Admin, choose the owner using **Assigned user**.

## How do I export or delete event transcriptions as an administrator?

On an event's **Event details** page (`/admin/events/:id`), scroll to the **Transcriptions** table:

- Click **Export** to download the plain-text transcript (`transcription-<code>.txt`).
- Click the trash icon (**Delete transcription**) on any entry and confirm **Delete this transcription?** to remove it permanently (recorded in the Audit Log).
