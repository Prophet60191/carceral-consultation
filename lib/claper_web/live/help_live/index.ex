defmodule ClaperWeb.HelpLive.Index do
  @moduledoc """
  Full-page Help handbook for signed-in facilitators and administrators
  (`/help` and `/help/:slug`, docs/HELP.md).

  Provides section-level search with optional chapter narrowing, browsable
  chapter/guide navigation, an "On this page" section outline, and shareable
  section links (`/help/:slug#:section`).
  """

  use ClaperWeb, :live_view

  alias Claper.Help

  on_mount(ClaperWeb.UserLiveAuth)
  on_mount(ClaperWeb.ReturnContextHook)

  @impl true
  def mount(_params, session, socket) do
    with %{"locale" => locale} <- session do
      Gettext.put_locale(ClaperWeb.Gettext, locale)
    end

    user = socket.assigns.current_user
    chapters = Help.book_for(user)

    {:ok,
     assign(socket,
       page_title: gettext("Help"),
       chapters: chapters,
       guide: nil,
       prev_guide: nil,
       next_guide: nil,
       query: "",
       chapter_filter: "",
       hits: nil,
       mobile_nav_open: false,
       reported_misses: MapSet.new()
     )}
  end

  @impl true
  def handle_params(%{"slug" => slug} = params, _uri, socket) do
    user = socket.assigns.current_user

    case Help.get_guide(slug, user) do
      nil ->
        {:noreply,
         socket
         |> put_flash(:error, gettext("Guide not found"))
         |> push_navigate(to: ~p"/help")}

      guide ->
        {prev_guide, next_guide} = Help.adjacent_guides(guide.slug, user)
        query = Map.get(params, "q", socket.assigns.query)

        {:noreply,
         socket
         |> assign(
           page_title: guide.title,
           guide: guide,
           prev_guide: prev_guide,
           next_guide: next_guide,
           mobile_nav_open: false,
           query: query,
           hits: maybe_search(query, user, socket.assigns.chapter_filter)
         )}
    end
  end

  def handle_params(params, _uri, socket) do
    user = socket.assigns.current_user
    query = Map.get(params, "q", "")
    chapter_filter = Map.get(params, "chapter", "")

    {:noreply,
     assign(socket,
       page_title: gettext("Help"),
       guide: nil,
       prev_guide: nil,
       next_guide: nil,
       mobile_nav_open: false,
       query: query,
       chapter_filter: chapter_filter,
       hits: maybe_search(query, user, chapter_filter)
     )}
  end

  @impl true
  def handle_event("search", params, socket) do
    query = Map.get(params, "query", socket.assigns.query)
    chapter_filter = Map.get(params, "chapter", socket.assigns.chapter_filter)
    hits = maybe_search(query, socket.assigns.current_user, chapter_filter)

    {:noreply, assign(socket, query: query, chapter_filter: chapter_filter, hits: hits)}
  end

  def handle_event("clear_search", _params, socket) do
    {:noreply, assign(socket, query: "", hits: nil)}
  end

  def handle_event("toggle_mobile_nav", _params, socket) do
    {:noreply, assign(socket, :mobile_nav_open, not socket.assigns.mobile_nav_open)}
  end

  def handle_event("record_miss", %{"query" => raw_query}, socket) do
    normalized = Claper.Help.Search.normalize(raw_query)
    unfiltered? = socket.assigns.chapter_filter in [nil, ""]
    hits = socket.assigns.hits

    if unfiltered? and is_list(hits) and hits == [] and String.length(normalized) >= 3 and
         not MapSet.member?(socket.assigns.reported_misses, normalized) do
      Help.record_search_miss(normalized, "help")

      {:noreply,
       assign(socket, :reported_misses, MapSet.put(socket.assigns.reported_misses, normalized))}
    else
      {:noreply, socket}
    end
  end

  defp maybe_search(query, user, chapter_filter) do
    trimmed = String.trim(query || "")

    if String.length(trimmed) < 2 do
      nil
    else
      Help.search(trimmed, user, chapter_id: chapter_filter)
    end
  end

  defp searching?(query), do: String.length(String.trim(query || "")) >= 2

  defp hit_href(hit) do
    base = ~p"/help/#{hit.guide_slug}"
    if hit.section_id, do: base <> "#" <> hit.section_id, else: base
  end
end
