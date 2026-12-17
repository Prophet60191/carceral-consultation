---
slug: admin-brand-identity-and-images
title: Customizing your organization's name, logo, mark, and sign-in photo
summary: Set your organization name, short mark, description, transparent logo and mark masks, and sign-in photo framing in Admin › Brand.
chapter: admin
section: Branding & appearance
areas: admin-brand
audience: admin
order: 30
keywords: brand, branding, organization name, short mark, monogram, description, logo, mark, transparent png, webp, monochrome, dark theme, light theme, sign-in photo, keep in view, crop, landing page, svg
---

## Where does your brand appear across the app?

Open **Admin › Brand** (`/admin/brand`) to configure how your copy of the app looks to facilitators, administrators, and attendees — without editing code. Any field left empty falls back to a plain, neutral default:

| Setting | Where it appears | Default when empty |
|---|---|---|
| **Organization name** | Browser page titles, email sender/subjects, sign-in panel, About page, and in type wherever no logo is uploaded | *"Your organization"* |
| **Short mark** | Round tile beside the name and event cards without slides (when no **Mark** image is uploaded) | Initials of the organization name |
| **Description** | Landing page and sign-in pages, over the bottom-left of the photo | A short neutral sentence |
| **Logo** | Join page, attendee menu, sign-in panel, LMS pages, and About page | **Organization name** in type |
| **Mark** | Round lockup tile on phone intro pages, Presenter join screen, and event cards without slides | **Short mark** letters |
| **Sign-in photo** | Full-screen background on the landing page and beside the sign-in, sign-up, and password forms | Plain themed panel |

> **Note:** Theme colors are intentionally fixed to the app's neutral Dark and Light palettes so contrast stays readable everywhere. You do not need separate color settings for branding.

## How do I change the organization name, short mark, and description?

1. Open **Admin › Brand** (`/admin/brand`) and locate the **Name and description** card.
2. Enter your **Organization name** (up to 80 characters).
3. Optionally enter a **Short mark** (up to 3 letters, used in compact spots when no **Mark** image is set).
4. Optionally update **Home-screen name** (up to 12 characters — see [Browser icons, home-screen icons, About, and Privacy](/help/admin-brand-icons-and-legal#how-do-i-change-the-home-screen-name)).
5. Enter your **Description** (up to 600 characters) for the landing and sign-in pages.
6. Click **Save**. Changes take effect immediately across the app.

## How do Logo and Mark images work in Dark and Light themes?

The **Logo** and **Mark** cards accept **PNG** or **WebP** images with a **transparent background** (up to **4 MB**). Uploads save automatically the moment you pick a file.

- **Single-color mask rendering:** The app uses your image's silhouette as a mask drawn in the current theme's text color (light ink on Dark theme, dark ink on Light theme). That lets one file look crisp in both themes.
- **Avoid full-color rectangles:** A multi-color logo or an image with a solid background will turn into a single solid shape. Export a clean logo or emblem on a transparent background instead.
- **Check both previews:** Both cards show live previews in Dark and Light themes side by side so you can verify legibility right away.
- **Replacing or removing:** Click **Replace image** to upload a new file (the old file is deleted automatically) or **Remove** to fall back to text or initials.

> **Note:** For security, the server checks every upload's actual file bytes (renaming a file will not bypass checks) and **never accepts SVG files**.

## How do I upload and frame the Sign-in photo?

1. On **Admin › Brand**, open the **Sign-in photo** card and choose a **JPG**, **JPEG**, **PNG**, or **WebP** image (up to **8 MB**).
2. Tall photos work best on computers; phones display a horizontal banner strip of the photo, and the bottom-left edge is darkened automatically so the organization name and description remain easy to read.
3. Once uploaded, use the **Keep in view** segmented tabs (**Left**, **Center**, or **Right**) to choose which side of the photo stays visible when narrower screens crop it.
4. Click **Replace image** to swap the photo or **Remove** to return to a plain background.

## How do I hide or show branding on a specific event's intro page?

On any event's [Intro page builder](/help/intros-building#how-do-i-customize-the-brand-header-and-banner), facilitators can toggle **Show the brand at the top** off when they want a neutral intro card without the organization lockup above it.
