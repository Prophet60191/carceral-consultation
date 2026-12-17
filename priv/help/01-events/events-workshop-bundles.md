---
slug: events-workshop-bundles
title: Exporting and importing workshop bundles
summary: Back up or share an entire workshop as a portable .zip file containing slides, intro page, interactions, breakouts, and materials.
chapter: events
section: Collaboration
areas: events
audience: facilitator
order: 40
keywords: bundle, zip, export workshop, import workshop, portable, backup, share workshop, verified bundle, unverified bundle
---

## What is inside a workshop bundle?

A workshop bundle is a portable `.zip` file that packages everything needed to run an event again or share it with a colleague:

- Your presentation slides PDF
- All slide interactions (polls, quizzes, word clouds, forms, web content)
- All breakouts and their material packets
- Your intro page and intro interactions
- Your handout and take-home material PDFs
- Presentation and message settings

Attendee answers, chat messages, and user accounts are **never** included in an exported bundle.

## How do I export an event as a bundle?

1. On **My events**, find an event you own (in either the **Active** or **Done** tab).
2. Click **More options** (`⋮`) on the event card and choose **Export**.
3. Your browser downloads a `.zip` file signed by your server.

## How do I import a workshop bundle?

1. On **My events** (on a computer), click **Import** in the top bar.
2. In the **Import workshop bundle** window, choose a `.zip` file (up to 50 MB).
3. Click **Import** and wait for the upload to complete.

A brand-new event is created in your **Active** tab with all slides, interactions, breakouts, intro blocks, and PDFs ready to use.

## Why does an import say verified or unverified bundle?

Every exported bundle includes cryptographic checksums for its PDFs and a server signature:

- **Verified bundle** — the `.zip` was exported from this same server and passed integrity checks.
- **Unverified bundle** — the `.zip` came from another server or was built externally (for example, by a local workshop kit). If your administrator requires signed bundles, unverified bundles are blocked.

> **Note:** For security, imports are limited to 10 per hour per account, accept only `workshop.json`, `slides.pdf`, and numbered PDFs under `materials/`, and reject PDFs containing embedded scripts.
