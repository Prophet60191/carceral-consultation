---
slug: admin-audit-logs-and-searches
title: Reviewing Audit Logs and Help searches
summary: Inspect security and moderation events in Audit Logs, understand record retention, and review unanswered Help searches.
chapter: admin
section: Monitoring
areas: admin-audit
audience: admin
order: 50
keywords: audit logs, audit log, security log, retention, record retention, help searches, unanswered searches, search misses, clear search
---

## How do I review Audit Logs?

Open **Admin › Audit Logs** (`/admin/audit_logs`) to inspect an immutable record of security, account, moderation, and administrative actions across the app — including:

- Sign-ins, password resets, two-step sign-in changes, session revocations, and remote linking/unlinking
- Invitations, role changes, account disables/enables, and deletions
- Event endings, deletions, bundle imports, message/reply/response deletions, and participant blocks/unblocks
- Global settings, Brand, LTI, and transcription changes

Click any log row to inspect its details (actor, timestamp, IP address, and non-sensitive metadata). Sensitive values such as passwords, API keys, and deleted message bodies are never written to Audit Logs.

## How long are Audit Logs and sign-in records kept?

A daily retention job removes Audit Log entries, expired tokens, and remembered devices older than the server's `RECORD_RETENTION_DAYS` setting (365 days by default; `0` keeps records indefinitely). Events, slides, and user accounts are never deleted by retention — they stay until deleted explicitly.

## How do I use Help searches to improve the Help guide?

Open **Admin › Help searches** (`/admin/help_searches`) to see queries that facilitators or administrators typed into Help and received **zero matches** for.

- Each row shows the exact search phrase, how many times it came up empty (`×N`), which page area the person searched from, and the latest timestamp.
- Use this list to spot missing topics or everyday words to add as keywords in the corresponding guide under `priv/help/`.
- Once you have addressed a query (or decided it does not need a guide), click **Clear** to dismiss it from the list. If someone searches for the same phrase again later, it reappears automatically.
