---
slug: interactions-web-content
title: Embedding web content
summary: Embed videos, slides, or external websites into your presentation and handle sites that block framing.
chapter: interactions
section: Media & captions
areas: manage
audience: facilitator
order: 50
keywords: embed, web content, youtube, vimeo, canva, google slides, website, iframe, frame check, open in a new tab, blank frame
---

## How do I add web content to a slide?

1. On the Manage screen, open **Add an interaction** and choose **Web content**.
2. Enter a **Title**.
3. Pick a **Provider**:
   - **YouTube**, **Vimeo**, **Canva**, or **Google Slides** — paste the share address into **Link to the content**.
   - **Website** — paste the full `https://` address into **Web address**.
   - **Custom (iframe)** — paste the embed snippet into **Iframe code**.
4. Tick **Attendees can view the web content on their device** if you want phones to show the embedded content (not just Presenter view).
5. Click **Add web content**.

## What does the website frame check mean?

When you pick **Website** and enter an address, the app checks automatically whether that site permits embedding inside another page:

- **This site can be shown here.** — the site will load inside Presenter view and attendee phones.
- **This site does not allow other sites to show it** — the embedded frame will stay blank because of that website's security headers. You can still save it: attendees and presenters will have an **Open in a new tab** button that opens the site cleanly.
- **Could not reach this site to check it** — the server could not test the address; verify the spelling and test it before your session.

> **Note:** For security, embedded addresses must use `http://` or `https://` and cannot point to local or private network addresses.
