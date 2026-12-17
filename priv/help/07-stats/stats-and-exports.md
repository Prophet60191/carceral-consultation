---
slug: stats-and-exports
title: Reading event stats and exporting results
summary: Review attendance and engagement metrics on the Report page and export CSV spreadsheets, transcripts, QTI quizzes, and bundles.
chapter: stats
section: Reports & exports
areas: stats, events
audience: facilitator
order: 10
keywords: stats, statistics, report, view report, engagement rate, unique attendees, export, csv, download results, breakout export, messages export, transcription export, qti
---

## How do I open an event's Report page?

- For any finished event, open the **Done** tab on **My events** and click **View report**.
- You can also open `/events/<event-uuid>/stats` directly at any time while you own or co-facilitate the event.

At the top of **Report**, four summary cards highlight key figures:

- **Most attendees at once** — the highest simultaneous live attendance.
- **Unique attendees** — total distinct participants who joined.
- **Messages** — total messages sent and how many people posted them.
- **Engagement rate** — average share of joined attendees who participated across messages, polls, quizzes, forms, and word clouds.

## What tabs appear on the Report page?

Only tabs that have recorded data for your event appear:

- **Messages** — complete read-only message feed.
- **Polls** — vote bar charts and totals for each poll.
- **Forms** — every submission for each form.
- **Web content** — list of embedded web content used in the event.
- **Quizzes** — average score, submission count, and per-question answer breakdown with right answers highlighted.
- **Word clouds** — participant count, visual word cloud, and word frequency list.
- **Breakouts** — every breakout run (newest first) with start time, group/person counts, and full group answers.
- **Materials** — **Downloads** table showing download counts for each handout, take-home PDF, and Slides (counts only, never who downloaded).
- **Transcriptions** — chronological UTC transcript timeline (25 entries per page with **Load more**).

## How do I export results and transcripts?

Click **Export (CSV)** inside any tab to download a UTF-8 spreadsheet:

| Tab / Source | What is exported |
|---|---|
| **Messages** | Attendee identifier, email (if signed in), name, message, pinned flag, slide number, UTC timestamp |
| **Polls** | Poll name, multiple-choice flag, slide number, and counts per choice |
| **Forms** | One column per form field for every submission |
| **Quizzes** | Attendee identifier, email, each question's answer, and total score (`correct/total`) |
| **Word clouds** | Attendee identifier, email, word, hidden flag, and UTC timestamp |
| **Breakouts** | Per-run rows by group, task, person (or `Group (note-taker)`), question/field, answer, and timestamp |
| **Transcriptions** | Timestamp (UTC), language, and spoken text |

> **Tip:** Looking for **QTI (XML)** quiz export? Open the quiz's **Edit** modal on the Manage screen and click **Export to QTI (XML)**. Looking for a reusable `.zip` workshop backup? Open **More options** (`⋮`) › **Export** on **My events**.
