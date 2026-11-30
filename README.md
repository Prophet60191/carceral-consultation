# Carceral Consultation

**A self-hosted app for interactive workshops and presentations.** The audience joins from their phones with a code, follows the slides, and takes part: messages, polls, quizzes, forms, word clouds, reactions and small-group work. The facilitator runs it all from a laptop. No app to install, and no account needed to join.

It was built for workshops on incarceration, parole and clemency led by formerly incarcerated people, and it works for any workshop or training. It is a fork of [Claper](https://github.com/ClaperCo/Claper) (AGPL-3.0), reworked in November 2026. Every copy sets its own name, logo, photo and colors on the Brand page, without code.

## What this fork adds to Claper

[Claper](https://github.com/ClaperCo/Claper) provides the core: joining by code, slides, messages, polls, quizzes, forms, word clouds, live captions, reactions, the manager and presenter views, and statistics and CSV exports. This fork starts from Claper's `dev` branch at [`30b5a08`](https://github.com/ClaperCo/Claper/commit/30b5a081c1ada3873212f1da6c8cc09acc519219) (2026-11-10; see [NOTICE.md](NOTICE.md)) and adds:

- **Breakout groups**: a builder, a reusable library, a control room while groups work, a phone view for each group, and results with CSV export ([BREAKOUT.md](docs/BREAKOUT.md)).
- **Intro page before the start**: a page builder with a live phone preview, a library of reusable pages and a pre-start messenger ([INTRO.md](docs/INTRO.md)).
- **Materials**: handouts during a workshop and PDFs to take home afterward, with download counts ([MATERIALS.md](docs/MATERIALS.md)).
- **Room layouts for phones, tablets and laptops**, and a phone-friendly manage screen ([ROOM.md](docs/ROOM.md)).
- **Blocking that can be undone**, and confirmations before deleting ([BLOCKING.md](docs/BLOCKING.md)).
- **Account security**: email invitations instead of admin-set passwords, two-step sign-in, breached-password checks, sign-in limits, new-device emails, an Audit Log and automatic deletion of old sign-in records ([SECURITY.md](docs/SECURITY.md)).
- **A Brand page** so each copy sets its own name, logo and colors without code, plus dark and warm light themes ([BRAND.md](docs/BRAND.md), [THEME.md](docs/THEME.md)).
- **A presenter remote**: a Bluetooth "puck" pairs through a device code and follows the event open in the browser ([INTRO.md](docs/INTRO.md#starting-from-the-puck-2026-11-23-jose)).
- **Administrators can open and run any event** while the owner stays the owner.

The full list of features, original and added, follows.

## What it does

**For the people in the room**
- Join with a short code or a QR code, on any phone.
- Follow the slides, send messages and replies, react, and answer polls, quizzes, forms and word clouds.
- Work in breakout groups: tasks one at a time, a shared group answer, a timer.
- See an intro page before the event starts: the event's ticket with a countdown, then cards with the welcome, images, key numbers, the agenda, links and questions to answer.

**For facilitators**
- Upload slides (PDF or PowerPoint) or show videos, Google Slides, Canva or any website.
- A manager view with the slides, the interactions on each slide, and live results. A presenter view for the big screen.
- **Breakout groups:** a builder and a library for breakout material, a control room while groups work, and results with a CSV export.
- **Intro page:** a page builder for before the start, with a live phone preview, a library of reusable pages, an optional banner, and a switch to hide the brand. Start Event when you're ready.
- Statistics and exports after the event.

**For administrators**
- **Brand page:** name, short mark, description, logo, mark, browser icon, landing photo, home-screen name, privacy contact and source code link.
- Users invited by email (no admin-set passwords), with roles, sign-out-everywhere and two-step reset.
- See and run every event (Admin › Events › Open): manage, present, edit, end or delete any event, while the owner stays the owner.
- An Audit Log of sign-ins, account changes and admin actions.

**Security and privacy**
- Passwords of 15+ characters with breached-password checks, and optional two-step sign-in (authenticator app and backup codes; administrators can require it for everyone).
- Sign-in limits, new-device emails, a sessions-and-activity page and security notices.
- Strict security headers, real visitor addresses behind a trusted proxy, and HTTPS settings.
- A privacy page that describes what the copy keeps. Sign-in records are deleted automatically after a year (adjustable).
- Saving to a phone's home screen gives a proper icon and name.

**Design**
- Dark and warm light themes (Dark | Light | System), every color a checked, readable theme role.
- One look for every control, from shadcn/ui's base-nova style: buttons, switches, form fields, toasts and tooltips (on hover and keyboard focus). A check enforces it (`scripts/theme/check_theme.sh`).
- Show/hide buttons on every password field, and browsers suggest strong passwords when choosing one.

The design and the reasons behind it are in [`docs/`](docs/):
- [THEME.md](docs/THEME.md): colors and controls
- [BRAND.md](docs/BRAND.md): branding, the landing page, the home screen
- [SECURITY.md](docs/SECURITY.md): sign-in, the Audit Log, privacy and retention
- [BREAKOUT.md](docs/BREAKOUT.md): breakout groups
- [INTRO.md](docs/INTRO.md): the intro page
- [INTERACTIONS.md](docs/INTERACTIONS.md): interactions
- [MATERIALS.md](docs/MATERIALS.md): handouts and take-home PDFs
- [ROOM.md](docs/ROOM.md): the live room on each device
- [BLOCKING.md](docs/BLOCKING.md): keeping someone out of an event, and letting them back in

## Run your own copy

You need Docker with Compose.

```sh
git clone https://github.com/Prophet60191/carceral-consultation.git
cd carceral-consultation
cp .env.sample .env
```

Edit `.env`. At least:

- `SECRET_KEY_BASE` (required; the sample leaves it empty and the app will not start without it): a new random value of at least 64 bytes, for example from `openssl rand -base64 48`. **Keep it.** Two-step sign-in secrets and stored settings are locked with it, and changing it later breaks them.
- `BASE_URL`: the address people will use, e.g. `https://workshops.example.org`. With `https`, the app turns on secure cookies and HSTS.
- `MAIL_TRANSPORT` and its settings (`resend`, `smtp` or `postmark`), so invitations and password emails can be sent.

Then:

```sh
docker compose up -d --build
```

The app listens on port **4100**, on this machine only (`APP_BIND` defaults to `127.0.0.1` in `docker-compose.override.yml`). To let phones and laptops on your network join, set `APP_BIND=0.0.0.0` in `.env` deliberately. Database migrations run on start. There is no default account. Invite the first administrator from the command line:

```sh
docker compose exec app bin/claper rpc 'Claper.Release.create_admin("you@example.org")'
```

It prints a one-time link (also emailed, if email is set up). Open it to choose your password, then invite everyone else from Admin › Users.

**Behind Cloudflare Tunnel or another proxy:**
- Set `REMOTE_IP_HEADERS` (e.g. `cf-connecting-ip`) and `REMOTE_IP_PROXIES` (the address the proxy connects from), so sign-in limits and the Audit Log see real visitors.
- The other settings, all commented, are in [`.env.sample`](.env.sample).

## Develop

The test suite runs in throwaway Docker containers, so you need no Elixir on your machine:

```sh
scripts/test/run_tests.sh              # all tests
scripts/test/run_tests.sh test/claper  # some
scripts/theme/check_theme.sh           # color and controls checks, before any UI change
```

Built with Elixir, Phoenix LiveView, PostgreSQL, Oban, Tailwind CSS and daisyUI.

## License and credit

Copyright © 2022–2026 Alexandre Lion and the Claper contributors; changes © 2026 the Carceral Consultation contributors.

This program is free software: you can redistribute it and/or modify it under the terms of the **GNU Affero General Public License**, version 3 or (at your option) any later version. See [LICENSE.txt](LICENSE.txt). It comes with no warranty.

If you run a changed copy for others, the license asks you to offer them its source code. The app's About page links to it; set your own address on the Brand page.
