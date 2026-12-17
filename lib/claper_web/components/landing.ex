defmodule ClaperWeb.Landing do
  @moduledoc """
  The landing page (Jose, 2026-11-15): the front door for everyone. The
  brand's photo fills the screen with its name and description (Brand
  page); "Join event" and "Log in" (top right) open a panel on the right
  and the photo narrows to make room. On phones the photo shrinks to a
  banner and the panel comes up below it.

  One page, three addresses: `/` (closed), `/join` (Join open, the live
  page `ClaperWeb.EventLive.Join`) and `/users/log_in` (Log in open, a
  regular page so a wrong password re-renders with its error). Opening a
  panel from the page adds `#join` / `#log-in` to the address, so Back
  closes it (assets/js/landing.js, styles in assets/css/landing.css).

  Both forms work with or without LiveView: the join form submits to
  `/join?event[code]=…` (LiveView catches it first where it runs), and the
  login form posts to `/users/log_in`.
  """
  use Phoenix.Component
  use Gettext, backend: ClaperWeb.Gettext

  use Phoenix.VerifiedRoutes,
    endpoint: ClaperWeb.Endpoint,
    router: ClaperWeb.Router,
    statics: ClaperWeb.static_paths()

  import PhoenixHTMLHelpers.Link, only: [link: 2]

  alias Claper.Branding

  @position %{"left" => "bg-left", "center" => "bg-center", "right" => "bg-right"}

  # The organization's own links (WEBSITE_URL, BOOKING_URL); nil when not set
  defp link_setting(key) do
    case Application.get_env(:claper, __MODULE__, [])[key] do
      "http" <> _ = url -> url
      _ -> nil
    end
  end

  attr :initial, :atom, values: [:none, :join, :login], default: :none
  attr :current_user, :any, default: nil
  attr :error_message, :string, default: nil
  attr :last_event, :any, default: nil

  def page(assigns) do
    brand = Branding.get()

    assigns =
      assign(assigns,
        brand: brand,
        photo: brand.photo_src,
        position: Map.get(@position, brand.photo_position || "center", "bg-center"),
        description: Branding.description(brand),
        oidc: Application.get_env(:claper, :oidc) || [],
        website_url: link_setting(:website_url),
        booking_url: link_setting(:booking_url)
      )

    ~H"""
    <div class="landing-page">
      <div class="landing" data-landing-root data-landing-initial={@initial}>
        <%!-- Over the photo: drawn in its (dark) theme --%>
        <nav
          class="landing-bar bg-transparent"
          data-theme={@photo && "carceral"}
          aria-label={gettext("Join or log in")}
        >
          <button
            type="button"
            data-landing-open="join"
            aria-controls="landing-panel"
            class="btn btn-primary"
          >
            {gettext("Join event")}
          </button>
          <.link :if={@current_user} href={~p"/events"} class="btn btn-outline">
            {gettext("My events")}
          </.link>
          <button
            :if={!@current_user}
            type="button"
            data-landing-open="login"
            aria-controls="landing-panel"
            class="btn btn-outline"
          >
            {gettext("Log in")}
          </button>
        </nav>

        <section
          data-theme={@photo && "carceral"}
          class={["landing-photo text-base-content", @photo && @position, !@photo && "bg-base-200"]}
          style={@photo && "background-image: url('#{@photo}');"}
        >
          <%!-- A soft shade along the top keeps the buttons readable on any photo --%>
          <div
            :if={@photo}
            class="absolute inset-x-0 top-0 h-28 bg-linear-to-b from-scrim/60 to-transparent"
          >
          </div>
          <%!-- Darkened under the text so it stays readable --%>
          <div
            :if={@photo}
            class="absolute inset-0 bg-linear-to-tr from-scrim/90 via-scrim/45 to-transparent"
          >
          </div>
          <div class="landing-photo-text space-y-4">
            <ClaperWeb.Wordmark.mark
              size={:none}
              class="w-full text-base-content [--wm-h:clamp(2rem,4vw,4rem)]"
            />
            <p class="landing-photo-extra text-base leading-7 text-base-content lg:text-lg lg:leading-8">
              {@description}
            </p>
            <p class="landing-photo-extra flex flex-wrap items-center gap-x-5 gap-y-2 text-sm">
              <a
                href="#see-the-app"
                class="inline-flex items-center gap-1.5 font-medium text-base-content underline-offset-4 hover:underline"
              >
                <span>{gettext("See the app")}</span>
                <span aria-hidden="true">↓</span>
              </a>
              <a
                href="/about"
                class="text-muted underline-offset-4 hover:text-base-content hover:underline"
              >
                {gettext("About this app")}
              </a>
              <a
                href={ClaperWeb.Privacy.url()}
                class="text-muted underline-offset-4 hover:text-base-content hover:underline"
              >
                {gettext("Privacy")}
              </a>
            </p>
          </div>
        </section>

        <section id="landing-panel" class="landing-panel" aria-label={gettext("Join or log in")}>
          <div class="landing-panel-body">
            <div class="w-full max-w-md">
              <button
                type="button"
                data-landing-close
                class="btn btn-ghost btn-sm mb-6 -ml-3"
                aria-label={gettext("Close")}
                data-overflow-ok="nudged left so its arrow lines up with the text; stays in the panel"
              >
                <svg
                  class="size-4"
                  fill="none"
                  stroke="currentColor"
                  viewBox="0 0 24 24"
                  aria-hidden="true"
                >
                  <path
                    stroke-linecap="round"
                    stroke-linejoin="round"
                    stroke-width="2"
                    d="M15 19l-7-7 7-7"
                  />
                </svg>
                {gettext("Back")}
              </button>

              <div class="landing-form" data-landing-panel="join">
                <.join_form last_event={@last_event} />
              </div>
              <div class="landing-form" data-landing-panel="login">
                <.login_form error_message={@error_message} oidc={@oidc} />
              </div>

              <%!-- On phones the banner shows only the name; the license
                 notices stay within reach here (AGPL-3.0, section 13) --%>
              <p class="mt-10 flex justify-center gap-4 text-sm md:hidden">
                <a href="/about" class="text-muted hover:text-base-content">
                  {gettext("About this app")}
                </a>
                <a href={ClaperWeb.Privacy.url()} class="text-muted hover:text-base-content">
                  {gettext("Privacy")}
                </a>
              </p>
            </div>
          </div>
        </section>
      </div>

      <section id="see-the-app" class="landing-showcase" aria-labelledby="showcase-heading">
        <div class="landing-showcase-inner">
          <header class="max-w-2xl">
            <p class="landing-eyebrow">{gettext("Inside a live session")}</p>
            <h2
              id="showcase-heading"
              class="mt-3 text-3xl font-bold tracking-tight text-base-content sm:text-4xl lg:text-5xl"
            >
              {gettext("Built for rooms where everyone participates.")}
            </h2>
            <p class="mt-4 text-base leading-7 text-muted sm:text-lg sm:leading-8">
              {gettext(
                "Participants join from their phones with a room code—no download, no account required. Follow the slides live, vote in real time, and ask the questions people hesitate to say out loud."
              )}
            </p>
          </header>

          <div class="mt-14 space-y-16 lg:mt-20 lg:space-y-24">
            <article class="landing-feature">
              <div class="landing-feature-copy">
                <p class="landing-eyebrow">{gettext("01 · Live polls")}</p>
                <h3 class="mt-2 text-2xl font-bold text-base-content sm:text-3xl">
                  {gettext("Gauge the room in seconds.")}
                </h3>
                <p class="mt-3 text-base leading-7 text-muted">
                  {gettext(
                    "Launch a question right over the current slide. Attendees tap their answer on their phone while the percentages update live on screen."
                  )}
                </p>
              </div>
              <figure class="landing-frame">
                <img
                  src={~p"/images/landing/poll-desktop.webp"}
                  alt={
                    gettext(
                      "Live poll overlay on a workshop slide showing real-time audience percentages"
                    )
                  }
                  width="1024"
                  height="640"
                  loading="lazy"
                  decoding="async"
                />
              </figure>
            </article>

            <article class="landing-feature landing-feature-reverse">
              <div class="landing-feature-copy">
                <p class="landing-eyebrow">{gettext("02 · Word clouds")}</p>
                <h3 class="mt-2 text-2xl font-bold text-base-content sm:text-3xl">
                  {gettext("Surface the language in the room.")}
                </h3>
                <p class="mt-3 text-base leading-7 text-muted">
                  {gettext(
                    "Invite a word or short phrase from every seat. Shared themes grow in real time so the conversation starts from what the audience actually thinks."
                  )}
                </p>
              </div>
              <figure class="landing-frame">
                <img
                  src={~p"/images/landing/wordcloud-desktop.webp"}
                  alt={
                    gettext(
                      "Live audience word cloud displaying weighted responses over a workshop slide"
                    )
                  }
                  width="1024"
                  height="640"
                  loading="lazy"
                  decoding="async"
                />
              </figure>
            </article>

            <div class="landing-phones-grid">
              <article class="landing-phone-card">
                <figure class="landing-phone-frame">
                  <img
                    src={~p"/images/landing/quiz-mobile.webp"}
                    alt={
                      gettext("Mobile attendee view of an interactive multiple-choice workshop quiz")
                    }
                    width="473"
                    height="1024"
                    loading="lazy"
                    decoding="async"
                  />
                </figure>
                <div class="mt-6">
                  <p class="landing-eyebrow">{gettext("03 · Knowledge checks")}</p>
                  <h3 class="mt-2 text-xl font-bold text-base-content sm:text-2xl">
                    {gettext("Quizzes & guided exercises")}
                  </h3>
                  <p class="mt-2 text-base leading-7 text-muted">
                    {gettext(
                      "Turn dense legal and policy material into active discussion with multiple-choice checks, case studies, and breakout prompts."
                    )}
                  </p>
                </div>
              </article>

              <article class="landing-phone-card">
                <figure class="landing-phone-frame">
                  <img
                    src={~p"/images/landing/qa-mobile.webp"}
                    alt={
                      gettext(
                        "Mobile attendee view of the anonymous live Q&A stream with pinned and upvoted questions"
                      )
                    }
                    width="473"
                    height="1024"
                    loading="lazy"
                    decoding="async"
                  />
                </figure>
                <div class="mt-6">
                  <p class="landing-eyebrow">{gettext("04 · Anonymous Q&A")}</p>
                  <h3 class="mt-2 text-xl font-bold text-base-content sm:text-2xl">
                    {gettext("Every seat has a voice")}
                  </h3>
                  <p class="mt-2 text-base leading-7 text-muted">
                    {gettext(
                      "Participants submit questions anonymously or by name, upvote peers, and send live reactions—so quiet rooms open up."
                    )}
                  </p>
                </div>
              </article>
            </div>
          </div>

          <section class="landing-story mt-20" aria-labelledby="story-heading">
            <div class="max-w-2xl">
              <p class="landing-eyebrow">{gettext("Under the hood")}</p>
              <h3 id="story-heading" class="mt-2 text-2xl font-bold text-base-content sm:text-3xl">
                {gettext("Built on open source, redesigned for real workshops.")}
              </h3>
              <p class="mt-3 text-base leading-7 text-muted" phx-no-format>
                {gettext("This platform began as")} <a
                  href="https://github.com/ClaperCo/Claper"
                  target="_blank"
                  rel="noopener noreferrer"
                  class="text-base-content underline underline-offset-4 hover:opacity-80"
                >Claper</a>{gettext(", an open-source audience-response tool (AGPL-3.0). Jose rebuilt the interface and extended the software to fit the realities of live teaching, law-school clinics, and community workshops.")}
              </p>
            </div>

            <dl class="landing-story-grid mt-8">
              <div class="landing-story-item">
                <dt class="text-base font-semibold text-base-content">
                  {gettext("Redesigned for calm & clarity")}
                </dt>
                <dd class="mt-2 text-sm leading-6 text-muted">
                  {gettext(
                    "Replaced the original layout with a warm, high-contrast editorial interface in light and dark themes, phone-first controls, and zero account friction for attendees."
                  )}
                </dd>
              </div>
              <div class="landing-story-item">
                <dt class="text-base font-semibold text-base-content">
                  {gettext("Extended beyond simple polls")}
                </dt>
                <dd class="mt-2 text-sm leading-6 text-muted">
                  {gettext(
                    "Added structured breakout groups and case-study packets, live word clouds, anonymous Q&A moderation, live captions, take-home reading materials, and signed portable workshop bundles."
                  )}
                </dd>
              </div>
              <div class="landing-story-item">
                <dt class="text-base font-semibold text-base-content">
                  {gettext("Self-hosted & privacy-first")}
                </dt>
                <dd class="mt-2 text-sm leading-6 text-muted">
                  {gettext(
                    "Hosted on our own server: no third-party trackers, no ads, and no attendee data sold."
                  )}
                </dd>
              </div>
            </dl>

            <p class="mt-6 text-sm">
              <a
                href="/about"
                class="inline-flex items-center gap-1.5 font-medium text-base-content underline-offset-4 hover:underline"
              >
                <span>{gettext("Read about the open-source license & source code")}</span>
                <span aria-hidden="true">→</span>
              </a>
            </p>
          </section>

          <footer class="landing-showcase-cta mt-12">
            <div>
              <h3 class="text-2xl font-bold text-base-content sm:text-3xl">
                {gettext("Ready to join a session or host one?")}
              </h3>
              <p class="mt-2 text-base text-muted">
                {gettext(
                  "Enter a room code to join right now, or explore presentations and workshops."
                )}
              </p>
            </div>
            <div class="flex flex-wrap gap-3">
              <button
                type="button"
                data-landing-open="join"
                aria-controls="landing-panel"
                class="btn btn-primary"
              >
                {gettext("Join event")}
              </button>
              <a
                :if={@booking_url}
                href={@booking_url}
                target="_blank"
                rel="noopener noreferrer"
                class="btn btn-outline"
              >
                {gettext("Book a workshop")}
              </a>
            </div>
          </footer>

          <div class="mt-10 flex flex-wrap items-center justify-between gap-4 border-t border-line pt-6 text-sm text-muted">
            <span>{Branding.name(@brand)}</span>
            <div class="flex flex-wrap gap-x-5 gap-y-2">
              <a
                :if={@website_url}
                href={@website_url}
                class="hover:text-base-content hover:underline underline-offset-4"
              >
                {URI.parse(@website_url).host}
              </a>
              <a href="/about" class="hover:text-base-content hover:underline underline-offset-4">
                {gettext("About this app")}
              </a>
              <a
                href={ClaperWeb.Privacy.url()}
                class="hover:text-base-content hover:underline underline-offset-4"
              >
                {gettext("Privacy")}
              </a>
            </div>
          </div>
        </div>
      </section>
    </div>
    """
  end

  attr :last_event, :any, default: nil

  defp join_form(assigns) do
    ~H"""
    <div class="space-y-6">
      <div>
        <h2 class="text-3xl font-bold text-base-content lg:text-4xl">
          {gettext("Join the event")}
        </h2>
        <p class="mt-3 text-base text-muted">{gettext("Enter the code shared by the presenter")}</p>
      </div>

      <form id="join-form" action={~p"/join"} method="get" phx-submit="join" class="space-y-6">
        <div class="flex items-center gap-3">
          <span class="text-3xl font-semibold text-muted">#</span>
          <input
            id="join-code"
            name="event[code]"
            type="text"
            required
            maxlength="10"
            autocomplete="off"
            autocapitalize="characters"
            spellcheck="false"
            placeholder="ABCD1234"
            aria-label={gettext("Event code")}
            class="join-code-input w-full px-0 py-3 text-center text-3xl font-bold uppercase tracking-[0.28em] text-base-content"
          />
        </div>
        <button type="submit" class="btn btn-primary btn-lg w-full">{gettext("Join")}</button>
      </form>

      <div :if={@last_event} class="border-t border-line pt-6">
        <p class="text-sm text-muted">{gettext("Return to your last event")}</p>
        <.link
          href={~p"/e/#{@last_event.code}"}
          class="mt-2 inline-flex items-center gap-2 text-base font-medium text-base-content hover:text-info transition-colors"
        >
          <span>{@last_event.name}</span>
          <svg class="size-4" fill="none" stroke="currentColor" viewBox="0 0 24 24" aria-hidden="true">
            <path
              stroke-linecap="round"
              stroke-linejoin="round"
              stroke-width="2"
              d="M17 7l-10 10M8 7h9v9"
            />
          </svg>
        </.link>
      </div>
    </div>
    """
  end

  attr :error_message, :string, default: nil
  attr :oidc, :list, default: []

  defp login_form(assigns) do
    assigns =
      assign(assigns, :password_login_disabled, assigns.oidc[:disable_password_login] == true)

    ~H"""
    <div class="space-y-6">
      <h2 class="text-3xl font-bold text-base-content lg:text-4xl">{gettext("Log in")}</h2>

      <ClaperWeb.Component.Alert.error :if={@error_message} message={@error_message} />

      <.form
        :if={!@password_login_disabled}
        for={%{}}
        as={:user}
        action={~p"/users/log_in"}
        id="login-form"
        class="space-y-4"
      >
        <input type="hidden" name="remember" value="true" />
        <div>
          <label for="user_email" class="block text-sm font-medium text-base-content">
            {gettext("Email address")}
          </label>
          <input
            id="user_email"
            name="user[email]"
            type="email"
            autocomplete="username"
            required
            class="input mt-1"
          />
        </div>
        <div>
          <label for="user_password" class="block text-sm font-medium text-base-content">
            {gettext("Password")}
          </label>
          <div class="relative mt-1">
            <input
              id="user_password"
              name="user[password]"
              type="password"
              autocomplete="current-password"
              required
              class="input pr-11"
            />
            <ClaperWeb.Component.PasswordReveal.button for="user_password" />
          </div>
        </div>
        <button type="submit" class="btn btn-primary w-full">{gettext("Log in")}</button>
      </.form>

      <div :if={@oidc[:enabled]}>
        <a href={~p"/users/oidc"} class="btn btn-outline w-full">
          <img width="24" src={@oidc[:logo_url]} alt="" />
          <span>{gettext("Log in with %{provider}", provider: @oidc[:provider_name])}</span>
        </a>
      </div>

      <div
        :if={!@password_login_disabled}
        class="space-y-3 border-t border-line pt-6 text-sm text-muted"
      >
        <p>
          {link(gettext("Forgot your password?"),
            to: ~p"/users/reset_password",
            class: "font-semibold text-primary transition hover:text-primary"
          )}
        </p>
        <p :if={Application.get_env(:claper, :enable_account_creation)}>
          {gettext("Need a new account?")}
          {link(gettext("Create account"),
            to: ~p"/users/register",
            class: "font-semibold text-primary transition hover:text-primary"
          )}
        </p>
      </div>
    </div>
    """
  end
end
