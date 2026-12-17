# Help guide — design record and implementation plan

Built-in, searchable help for signed-in **facilitators** (presenters and activity leaders) and **administrators**. Modeled on Daylight App's contextual Help shelf and expanded with section-level search indexing and an admin search-miss report.

**Status:** Implemented & verified (2026-12-17)

---

## Decisions

1. **Audience: facilitators and administrators only.**
   - Every help surface requires an authenticated account (`:require_authenticated_user`).
   - Participant screens (`/`, `/join`, `/e/:code`, `/e/:code/take-home`) never show Help.
   - The projected big screen (`/e/:code/presenter`) never shows Help, so nothing extra appears on a projector.
   - Admin-only chapters and guides (`audience: admin`) are filtered out server-side for facilitators in the chapter list, search results, and direct `/help/:slug` URLs.
2. **In-repo Markdown, compiled at build time (`priv/help/`).**
   - Guides live as version-controlled Markdown files with YAML-style frontmatter under `priv/help/<chapter>/<slug>.md`.
   - No database CMS or seed scripts: guides ship with the code, stay in sync with features via Git, and work immediately for any self-hoster.
   - Zero new Hex dependencies: a dedicated, escaping Markdown compiler (`Claper.Help.Markdown`) renders safe HTML, assigns deterministic slug IDs to every `##` and `###` heading, and extracts searchable plain-text sections.
3. **Sectioned for precision search.**
   - Every guide is broken into focused `##` / `###` sections.
   - Search indexes both **guides** and **individual sections**, returning the exact section heading, breadcrumb, and highlighted snippet.
   - Ranking prioritizes: (1) matches in the current page's chapter (`This page` badge), (2) guide title & exact phrase matches, (3) section heading matches, (4) keywords & everyday synonyms, (5) section body matches—with multi-word tokenization, prefix matching, and single-edit typo tolerance for longer words.
   - Clicking a section hit inside the Help drawer scrolls straight to that heading and briefly highlights it; full-page links use `/help/:slug#:section_id`.
4. **Two surfaces, one source of truth.**
   - **Slide-out Help drawer (`ClaperWeb.HelpLive.PanelComponent`):** Mounted via `ClaperWeb.HelpHook` in `live.html.heex` and `admin_app.html.heex`, opened from a **Help** button beside the Account menu in `AppHeader.header`, `AdminBar.bar`, and `EventLive.Manage`. Non-modal on desktop so facilitators can read steps while clicking controls beside it; full-width sheet on phones.
   - **Full Help handbook (`/help` and `/help/:slug`, `ClaperWeb.HelpLive.Index`):** Reached from the Account menu (**Help**) or **Open full page** inside the drawer. Includes live search with chapter filter, chapter sidebar, readable prose layout, right-hand "On this page" outline, and shareable section links.
5. **Search-miss logging (`help_search_misses` + `/admin/help_searches`).**
   - Unfiltered searches of 3+ characters that return zero hits (after a short typing pause, deduplicated per session) are recorded in `help_search_misses` with normalized query, page area, hit count, and timestamps.
   - Administrators review and dismiss misses at **Admin › Help searches** (`/admin/help_searches`).
6. **Plain-language writing standard.**
   - Plain words, short paragraphs (2–3 sentences), bold exact UI labels as written in the app, numbered lists only for sequential steps, bulleted lists for parallel items, headings phrased as practical tasks or questions, one-line answer summaries, and no private/personal data (public AGPL-3.0 repo).
7. **Design-system and mobile compliance.**
   - All styles live in `assets/css/help.css` (imported by `app.css` and `admin.css`), using theme roles from `theme-config.css` and standard controls from `buttons.css`, `badges.css`, `fields.css`, and `panels.css`. Must pass `scripts/theme/check_theme.sh` and `mix format --check-formatted`.

---

## Architecture & File Map

| Layer | Files | Responsibility |
|---|---|---|
| Markdown & compiler | `lib/claper/help/markdown.ex` | Safe HTML rendering, deterministic heading slugs, section splitting, plain-text extraction |
| Data structs | `lib/claper/help/chapter.ex`, `guide.ex`, `section.ex`, `search_hit.ex` | Typed structs for chapters, guides, sections, and ranked search hits |
| Catalog | `lib/claper/help/catalog.ex` | Compile-time loading of `priv/help/**/*.md` with `@external_resource` tracking and chapter definitions |
| Search engine | `lib/claper/help/search.ex` | Tokenized, synonym-aware, typo-tolerant, area-boosted section search with snippet extraction |
| Context & misses | `lib/claper/help.ex`, `lib/claper/help/search_miss.ex` | Public API (role filtering, chapter tree, search, miss recording/listing/dismissal) |
| Migration | `priv/repo/migrations/20261217120000_create_help_search_misses.exs` | Creates `help_search_misses` table with unique index on `query` |
| Route-to-area hook | `lib/claper_web/live/help_hook.ex` | `on_mount` hook mapping LiveView modules to `:help_area` and `:help_panel_enabled` |
| Slide-out drawer | `lib/claper_web/live/help_live/panel_component.ex` | Non-modal contextual Help shelf with search, chapter accordion, inline reader, and jump-to-section |
| Full Help page | `lib/claper_web/live/help_live/index.ex`, `index.html.heex` | `/help` and `/help/:slug` browsable handbook with search, chapter filter, TOC, and outline |
| Admin search misses | `lib/claper_web/live/admin_live/help_searches_live.ex`, `.html.heex` | `/admin/help_searches` live view for reviewing & dismissing unanswered Help searches |
| Header & layout wiring | `app_header.ex`, `admin_bar.ex`, `manage.html.heex`, `live.html.heex`, `admin_app.html.heex`, `nav_hook.ex`, `layout_view.ex`, `router.ex` | Consistent Help button, Account menu link, sidebar link, and panel mounting |
| Client hook & CSS | `assets/js/help_panel.js`, `assets/js/app.js`, `assets/css/help.css`, `app.css`, `admin.css` | Section scroll + highlight flash, Escape-to-close, responsive drawer & prose styling |
| Guides | `priv/help/**/*.md` | 9 chapters, 34 sectioned guides covering every facilitator and admin page and function |
| Tests | `test/claper/help_test.exs`, `test/claper_web/live/help_live_test.exs`, `test/claper_web/live/admin_live/help_searches_live_test.exs` | Unit tests for markdown/search/gating/misses + LiveView integration tests |

---

## Route-to-Area Mapping (`ClaperWeb.HelpHook`)

| LiveView(s) | `:help_area` | Help panel enabled |
|---|---|---|
| `EventLive.Index` | `"events"` | Yes |
| `EventLive.Manage` | `"manage"` | Yes |
| `EventLive.Presenter` | `nil` | **No** (projected screen) |
| `BreakoutLive.Library`, `Builder`, `Control` | `"breakouts"` | Yes |
| `IntroLive.Library`, `Builder`, `Preview` | `"intros"` | Yes |
| `StatLive.Index` | `"stats"` | Yes |
| `UserSettingsLive.Show`, `TwoFactor`, `Security` | `"account"` | Yes |
| `AdminLive.DashboardLive`, `EventLive` | `"admin-events"` | Yes |
| `AdminLive.UserLive` | `"admin-users"` | Yes |
| `AdminLive.BrandLive` | `"admin-brand"` | Yes |
| `AdminLive.SettingsLive`, `LtiPlatformLive`, `OidcProviderLive` | `"admin-settings"` | Yes |
| `AdminLive.AuditLogLive`, `HelpSearchesLive` | `"admin-audit"` | Yes |
| `HelpLive.Index` | `nil` | **No** (already on `/help`) |

---

## Content Plan (Chapters & Guides)

Every guide below is divided into focused `##` sections so search returns exact answers.

### 1. My events (`events` · facilitator)
- `events-overview` — Creating, finding, and organizing events
- `events-slides-and-code` — Uploading slides, event codes, and join links
- `events-activity-leaders` — Adding co-facilitators (Activity leaders)
- `events-workshop-bundles` — Exporting and importing workshop bundles

### 2. Managing a live event (`manage` · facilitator)
- `manage-workspace` — Navigating the Manage screen and keyboard shortcuts
- `manage-presentation-controls` — Starting the event and controlling what attendees see
- `manage-audience-messages` — Moderating audience messages, replies, and reactions
- `manage-blocking-attendees` — Blocking and unblocking participants
- `manage-reordering-and-importing` — Reordering interactions and importing from another event

### 3. Live interactions (`manage` · facilitator)
- `interactions-polls` — Running polls
- `interactions-quizzes` — Running quizzes
- `interactions-word-clouds` — Running word clouds
- `interactions-forms` — Running forms
- `interactions-web-content` — Embedding web content
- `interactions-transcription` — Using live transcription and captions
- `interactions-materials` — Sharing handouts and take-home PDFs

### 4. Presenting and remote control (`presenter` · facilitator)
- `presenter-big-screen` — Projecting Presenter view on a big screen
- `presenter-remote` — Linking and using a Bluetooth remote (CC Remote)

### 5. Intro pages (`intros` · facilitator)
- `intros-building` — Building an event's intro page
- `intros-interactions-and-preview` — Adding intro interactions and previewing on a phone
- `intros-library` — Reusing intro pages with the Intro library

### 6. Breakout groups (`breakouts` · facilitator)
- `breakouts-building` — Building a breakout and its material packets
- `breakouts-running-live` — Running a live breakout session
- `breakouts-library` — Reusing breakouts with the Breakout library

### 7. Reports and exports (`stats` · facilitator)
- `stats-and-exports` — Reading event stats and exporting results

### 8. My account and security (`account` · facilitator)
- `account-profile-and-password` — Updating your profile, email, password, and theme
- `account-two-factor` — Setting up two-step sign-in
- `account-sessions-and-remotes` — Managing active sessions, devices, and linked remotes

### 9. Administration (`admin` · admin-only)
- `admin-dashboard-and-events` — Admin dashboard and managing all events
- `admin-users-and-invitations` — Managing users, roles, and invitations
- `admin-brand-identity-and-images` — Customizing your organization's name, logo, mark, and sign-in photo
- `admin-brand-icons-and-legal` — Browser icons, phone home-screen icons, About, and Privacy
- `admin-settings-and-integrations` — Global settings, transcription, LTI 1.3, and OIDC
- `admin-audit-logs-and-searches` — Reviewing Audit Logs and Help searches

---

## Implementation Tracker

- [x] Architecture & UI audit against live codebase
- [x] Document technical & content plan (`docs/HELP.md`)
- [x] Core Help engine (`Claper.Help.*`: Markdown, Catalog, Search, SearchMiss)
- [x] Migration `create_help_search_misses` + Admin Help Searches LiveView (`/admin/help_searches`)
- [x] Slide-out `HelpPanel` + `HelpHook` + header/menu wiring + JS hook + `help.css`
- [x] Full `/help` and `/help/:slug` handbook LiveView
- [x] Author all 34 sectioned guides across 9 chapters in `priv/help/`
- [x] Automated unit & LiveView tests + `check_theme.sh` + `mix format --check-formatted`
