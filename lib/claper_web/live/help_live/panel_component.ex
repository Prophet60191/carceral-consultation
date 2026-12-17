defmodule ClaperWeb.HelpLive.PanelComponent do
  @moduledoc """
  Non-modal slide-out Help drawer ("Help beside the work") for signed-in
  facilitators and administrators (docs/HELP.md).

  Opens from the Help button in the top bar without blocking the page behind it
  on desktop. Shows the chapter for the current page first and expanded, lets
  users search across every sectioned guide, and scrolls directly to matched
  section headings when opened from search.
  """

  use ClaperWeb, :live_component

  alias Claper.Help

  @impl true
  def mount(socket) do
    {:ok,
     assign(socket,
       open: false,
       query: "",
       hits: nil,
       reading: nil,
       target_section: nil,
       expanded_chapters: MapSet.new(),
       reported_misses: MapSet.new(),
       chapters: [],
       area: nil,
       user: nil
     )}
  end

  @impl true
  def update(assigns, socket) do
    prev_area = socket.assigns[:area]
    socket = assign(socket, assigns)
    area = socket.assigns[:area]
    user = socket.assigns[:user]

    chapters = if user, do: Help.book_for(user, area: area), else: []

    expanded =
      if area != prev_area or MapSet.size(socket.assigns.expanded_chapters) == 0 do
        chapters
        |> Enum.filter(& &1.here)
        |> Enum.map(& &1.chapter.id)
        |> MapSet.new()
      else
        socket.assigns.expanded_chapters
      end

    socket =
      socket
      |> assign(:chapters, chapters)
      |> assign(:expanded_chapters, expanded)

    {:ok, socket}
  end

  @impl true
  def handle_event("open", _params, socket) do
    {:noreply, assign(socket, :open, true)}
  end

  def handle_event("close", _params, socket) do
    {:noreply, assign(socket, :open, false)}
  end

  def handle_event("search", %{"query" => raw_query}, socket) do
    query = String.trim(raw_query)

    if String.length(query) < 2 do
      {:noreply, assign(socket, query: raw_query, hits: nil)}
    else
      hits = Help.search(query, socket.assigns.user, area: socket.assigns.area)
      {:noreply, assign(socket, query: raw_query, hits: hits, reading: nil, target_section: nil)}
    end
  end

  def handle_event("clear_search", _params, socket) do
    {:noreply, assign(socket, query: "", hits: nil)}
  end

  def handle_event("toggle_chapter", %{"id" => chapter_id}, socket) do
    expanded = socket.assigns.expanded_chapters

    next =
      if MapSet.member?(expanded, chapter_id) do
        MapSet.delete(expanded, chapter_id)
      else
        MapSet.put(expanded, chapter_id)
      end

    {:noreply, assign(socket, :expanded_chapters, next)}
  end

  def handle_event("read_guide", %{"slug" => slug} = params, socket) do
    section_id =
      case Map.get(params, "section") do
        "" -> nil
        nil -> nil
        sec -> sec
      end

    case Help.get_guide(slug, socket.assigns.user) do
      nil ->
        {:noreply, socket}

      guide ->
        socket =
          socket
          |> assign(open: true, reading: guide, target_section: section_id)
          |> push_event("help:scroll-to", %{container: "help-panel-body", section: section_id})

        {:noreply, socket}
    end
  end

  def handle_event("back_to_list", _params, socket) do
    {:noreply, assign(socket, reading: nil, target_section: nil)}
  end

  def handle_event("record_miss", %{"query" => raw_query}, socket) do
    normalized = Claper.Help.Search.normalize(raw_query)
    hits = socket.assigns.hits

    if is_list(hits) and hits == [] and String.length(normalized) >= 3 and
         not MapSet.member?(socket.assigns.reported_misses, normalized) do
      Help.record_search_miss(normalized, socket.assigns.area)

      {:noreply,
       assign(socket, :reported_misses, MapSet.put(socket.assigns.reported_misses, normalized))}
    else
      {:noreply, socket}
    end
  end

  defp full_guide_href(guide, nil), do: ~p"/help/#{guide.slug}"
  defp full_guide_href(guide, section), do: ~p"/help/#{guide.slug}" <> "#" <> section

  defp searching?(query), do: String.length(String.trim(query || "")) >= 2

  @impl true
  def render(assigns) do
    ~H"""
    <div
      id={@id}
      phx-hook="HelpPanel"
      phx-target={@myself}
      data-help-panel
      data-open={if @open, do: "true", else: "false"}
      data-miss-query={
        if searching?(@query) and @hits == [] and String.length(String.trim(@query)) >= 3,
          do: String.trim(@query),
          else: ""
      }
    >
      <%!-- Subtle scrim on phones/tablets only; desktop stays non-modal --%>
      <div
        :if={@open}
        class="fixed inset-0 help-panel-scrim lg:hidden"
        phx-click="close"
        phx-target={@myself}
        aria-hidden="true"
      />

      <aside :if={@open} class="help-panel" role="complementary" aria-label={gettext("Help")}>
        <div class="help-panel-header">
          <div class="flex min-w-0 items-center gap-2">
            <svg
              xmlns="http://www.w3.org/2000/svg"
              viewBox="0 0 24 24"
              fill="none"
              stroke="currentColor"
              stroke-width="2"
              class="size-4 shrink-0 text-muted"
              aria-hidden="true"
            >
              <circle cx="12" cy="12" r="10" />
              <path
                stroke-linecap="round"
                stroke-linejoin="round"
                d="M9.09 9a3 3 0 0 1 5.83 1c0 2-3 3-3 3"
              />
              <path stroke-linecap="round" d="M12 17h.01" />
            </svg>
            <h2 class="truncate text-base font-semibold text-base-content">
              {gettext("Help")}
            </h2>
          </div>

          <div class="flex shrink-0 items-center gap-1">
            <.link
              navigate={if @reading, do: full_guide_href(@reading, @target_section), else: ~p"/help"}
              class="btn btn-ghost btn-sm"
              data-help-open-full
            >
              {gettext("Full guide")}
            </.link>
            <button
              type="button"
              class="btn btn-ghost btn-square btn-sm"
              phx-click="close"
              phx-target={@myself}
              aria-label={gettext("Close help")}
              data-help-close
            >
              &times;
            </button>
          </div>
        </div>

        <div id="help-panel-body" class="help-panel-body">
          <%= if @reading do %>
            <div class="flex items-center justify-between gap-2">
              <button
                type="button"
                class="btn btn-ghost btn-sm"
                phx-click="back_to_list"
                phx-target={@myself}
                data-help-back
              >
                &larr; {gettext("All guides")}
              </button>
              <span :if={@reading.audience == :admin} class="badge badge-outline">
                {gettext("Admin only")}
              </span>
            </div>

            <div class="mt-1">
              <p class="text-xs font-medium text-muted">{@reading.chapter_title}</p>
              <h3 class="mt-0.5 text-lg font-semibold text-base-content">{@reading.title}</h3>
              <p class="mt-1 text-sm text-muted">{@reading.summary}</p>
            </div>

            <nav
              :if={length(@reading.outline) > 1}
              class="help-inline-toc"
              aria-label={gettext("Sections in this guide")}
            >
              <p class="text-xs font-semibold text-muted">{gettext("In this guide")}</p>
              <ul class="mt-1.5 flex flex-col gap-0.5">
                <li :for={item <- @reading.outline}>
                  <button
                    type="button"
                    class="menu-item w-full text-left"
                    phx-click="read_guide"
                    phx-value-slug={@reading.slug}
                    phx-value-section={item.id}
                    phx-target={@myself}
                  >
                    <span class="truncate text-xs text-base-content">{item.heading}</span>
                  </button>
                </li>
              </ul>
            </nav>

            <article class="help-prose" data-help-entry={@reading.slug}>
              {raw(@reading.html)}
            </article>
          <% else %>
            <form phx-change="search" phx-submit="search" phx-target={@myself} class="relative">
              <label class="input w-full">
                <svg
                  xmlns="http://www.w3.org/2000/svg"
                  viewBox="0 0 24 24"
                  fill="none"
                  stroke="currentColor"
                  stroke-width="2"
                  class="size-4 shrink-0 text-muted"
                  aria-hidden="true"
                >
                  <circle cx="11" cy="11" r="8" />
                  <path stroke-linecap="round" d="m21 21-4.3-4.3" />
                </svg>
                <input
                  type="search"
                  name="query"
                  value={@query}
                  placeholder={gettext("Search guides and sections...")}
                  aria-label={gettext("Search help guides")}
                  autocomplete="off"
                  phx-debounce="200"
                  data-help-search
                />
                <button
                  :if={@query != ""}
                  type="button"
                  class="pressable text-muted"
                  phx-click="clear_search"
                  phx-target={@myself}
                  aria-label={gettext("Clear search")}
                >
                  &times;
                </button>
              </label>
            </form>

            <%= if searching?(@query) do %>
              <%= if @hits == [] do %>
                <div class="help-empty" data-help-no-hits>
                  <p class="text-sm font-medium text-base-content">
                    {gettext("No guide matches \"%{query}\".", query: String.trim(@query))}
                  </p>
                  <p class="mt-1 text-xs text-muted">
                    {gettext(
                      "Try a simpler word (such as poll, breakout, slides, or invite) or browse the chapters below."
                    )}
                  </p>
                </div>
              <% else %>
                <ul class="help-list" data-help-hits>
                  <li :for={hit <- @hits || []}>
                    <button
                      type="button"
                      class="menu-item help-hit-row w-full text-left"
                      phx-click="read_guide"
                      phx-value-slug={hit.guide_slug}
                      phx-value-section={hit.section_id || ""}
                      phx-target={@myself}
                      data-help-hit={hit.guide_slug}
                    >
                      <div class="min-w-0 flex-1">
                        <div class="flex items-start justify-between gap-2">
                          <span class="text-sm font-medium text-base-content">
                            {hit.guide_title}
                          </span>
                          <span :if={hit.here} class="badge badge-secondary" data-help-hit-here>
                            {gettext("This page")}
                          </span>
                        </div>
                        <p class="text-xs text-muted">{hit.chapter_title}</p>
                        <p
                          :if={hit.section_heading}
                          class="mt-0.5 text-xs font-medium text-info"
                          data-help-hit-section={hit.section_id}
                        >
                          &crarr; {hit.section_heading}
                        </p>
                        <p :if={hit.snippet} class="mt-0.5 line-clamp-2 text-xs text-muted">
                          {hit.snippet}
                        </p>
                      </div>
                    </button>
                  </li>
                </ul>
              <% end %>
            <% else %>
              <div class="flex flex-col gap-3">
                <section
                  :for={item <- @chapters}
                  data-help-chapter={item.chapter.id}
                  data-help-here={if item.here, do: "yes"}
                >
                  <% expanded? = MapSet.member?(@expanded_chapters, item.chapter.id) %>
                  <button
                    type="button"
                    class="menu-item w-full justify-between text-left"
                    phx-click="toggle_chapter"
                    phx-value-id={item.chapter.id}
                    phx-target={@myself}
                    aria-expanded={to_string(expanded?)}
                    data-help-chapter-toggle={item.chapter.id}
                  >
                    <span class="flex min-w-0 flex-1 items-center gap-2">
                      <svg
                        xmlns="http://www.w3.org/2000/svg"
                        viewBox="0 0 20 20"
                        fill="currentColor"
                        class={[
                          "size-4 shrink-0 text-muted transition-transform",
                          expanded? && "rotate-90"
                        ]}
                        aria-hidden="true"
                      >
                        <path
                          fill-rule="evenodd"
                          d="M7.21 14.77a.75.75 0 01.02-1.06L11.168 10 7.23 6.29a.75.75 0 111.04-1.08l4.5 4.25a.75.75 0 010 1.08l-4.5 4.25a.75.75 0 01-1.06-.02z"
                          clip-rule="evenodd"
                        />
                      </svg>
                      <span class="truncate text-xs font-semibold uppercase tracking-wide text-muted">
                        {item.chapter.title}
                      </span>
                    </span>
                    <span class="flex shrink-0 items-center gap-1.5">
                      <span :if={item.here} class="badge badge-secondary">
                        {gettext("This page")}
                      </span>
                      <span :if={item.chapter.audience == :admin} class="badge badge-outline">
                        {gettext("Admin")}
                      </span>
                      <span class="text-xs text-muted">{length(item.guides)}</span>
                    </span>
                  </button>

                  <div :if={expanded?} class="mt-1.5 pl-2">
                    <p class="mb-2 px-1 text-xs text-muted">{item.chapter.description}</p>
                    <div :for={group <- item.sections} class="mb-2 last:mb-0">
                      <p :if={group.name} class="mb-1 px-1 text-xs font-semibold text-muted">
                        {group.name}
                      </p>
                      <ul class="help-list">
                        <li :for={guide <- group.guides}>
                          <button
                            type="button"
                            class="menu-item help-guide-row w-full text-left"
                            phx-click="read_guide"
                            phx-value-slug={guide.slug}
                            phx-target={@myself}
                            data-help-guide={guide.slug}
                          >
                            <div class="min-w-0 flex-1">
                              <span class="block text-sm font-medium text-base-content">
                                {guide.title}
                              </span>
                              <span class="block text-xs text-muted">{guide.summary}</span>
                            </div>
                          </button>
                        </li>
                      </ul>
                    </div>
                  </div>
                </section>
              </div>
            <% end %>
          <% end %>
        </div>
      </aside>
    </div>
    """
  end
end
