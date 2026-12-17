defmodule Claper.Help do
  @moduledoc """
  In-app Help guide for facilitators and administrators.

  Guides live as Markdown files under `priv/help/**/*.md` and are compiled at
  build time by `Claper.Help.Catalog`. Admin-only chapters and guides are
  hidden from facilitators everywhere: chapter lists, search, and direct links.
  """

  import Ecto.Query

  alias Claper.Accounts
  alias Claper.Help.{Catalog, Search, SearchMiss}
  alias Claper.Repo

  @doc "Returns true when the user has the administrator role."
  def admin?(nil), do: false
  def admin?(user), do: Accounts.user_has_role?(user, "admin")

  @doc """
  Returns the Help book (chapters with their guides) visible to `user`.

  When `:area` is given, chapters matching that area are floated to the top
  and marked `here: true`. Empty chapters are omitted.
  """
  def book_for(user, opts \\ []) do
    is_admin = admin?(user)
    area = Keyword.get(opts, :area)

    guides_by_chapter =
      Catalog.guides()
      |> Enum.filter(fn g -> is_admin or g.audience == :facilitator end)
      |> Enum.group_by(& &1.chapter_id)

    chapters =
      Catalog.chapters()
      |> Enum.filter(fn c -> is_admin or c.audience == :facilitator end)
      |> Enum.map(fn chapter ->
        guides = Map.get(guides_by_chapter, chapter.id, [])
        here? = is_binary(area) and area != "" and area in chapter.areas

        %{
          chapter: chapter,
          guides: guides,
          sections: group_guides_by_section(guides),
          here: here?
        }
      end)
      |> Enum.reject(&(&1.guides == []))

    if is_binary(area) and area != "" do
      {here, rest} = Enum.split_with(chapters, & &1.here)
      here ++ rest
    else
      chapters
    end
  end

  @doc """
  Returns all guides visible to `user` in canonical chapter/order sequence.
  """
  def list_guides(user) do
    is_admin = admin?(user)

    Catalog.guides()
    |> Enum.filter(fn g -> is_admin or g.audience == :facilitator end)
  end

  @doc """
  Fetches a single guide by slug if `user` is permitted to read it.
  """
  def get_guide(slug, user) when is_binary(slug) do
    case Catalog.get_guide(slug) do
      nil ->
        nil

      %{audience: :admin} = guide ->
        if admin?(user), do: guide, else: nil

      guide ->
        guide
    end
  end

  def get_guide(_, _), do: nil

  @doc """
  Returns `{prev_guide, next_guide}` relative to `slug` in the user's visible book.
  """
  def adjacent_guides(slug, user) do
    guides = list_guides(user)

    case Enum.find_index(guides, &(&1.slug == slug)) do
      nil ->
        {nil, nil}

      idx ->
        prev = if idx > 0, do: Enum.at(guides, idx - 1), else: nil
        next = Enum.at(guides, idx + 1)
        {prev, next}
    end
  end

  @doc """
  Searches Help sections visible to `user`.
  """
  def search(query, user, opts \\ []) when is_binary(query) do
    Search.search(
      Catalog.sections(),
      query,
      Keyword.put(opts, :admin?, admin?(user))
    )
  end

  # ---- Search misses ----

  @doc """
  Records a Help search query that returned zero hits.

  Queries shorter than 3 characters (after normalization) are ignored so
  half-typed prefixes never clutter the admin list.
  """
  def record_search_miss(raw_query, area \\ nil) when is_binary(raw_query) do
    query =
      raw_query
      |> Search.normalize()
      |> String.slice(0, 160)

    if String.length(query) < 3 do
      {:ignored, :too_short}
    else
      now = DateTime.utc_now() |> DateTime.truncate(:second)
      clean_area = if is_binary(area) and area != "", do: String.slice(area, 0, 64), else: nil

      attrs = %{
        query: query,
        area: clean_area,
        count: 1,
        first_seen_at: now,
        last_seen_at: now,
        dismissed_at: nil
      }

      %SearchMiss{}
      |> SearchMiss.changeset(attrs)
      |> Repo.insert(
        on_conflict: [
          inc: [count: 1],
          set: [last_seen_at: now, dismissed_at: nil, area: clean_area, updated_at: now]
        ],
        conflict_target: :query,
        returning: true
      )
    end
  end

  @doc """
  Lists active (non-dismissed) Help search misses, most frequent and newest first.
  """
  def list_search_misses(opts \\ []) do
    limit = Keyword.get(opts, :limit, 100)

    from(m in SearchMiss,
      where: is_nil(m.dismissed_at),
      order_by: [desc: m.count, desc: m.last_seen_at],
      limit: ^limit
    )
    |> Repo.all()
  end

  @doc """
  Counts active (non-dismissed) Help search misses.
  """
  def count_search_misses do
    from(m in SearchMiss, where: is_nil(m.dismissed_at))
    |> Repo.aggregate(:count, :id)
  end

  @doc """
  Dismisses a search miss so it leaves the active list until searched for again.
  """
  def dismiss_search_miss(id) do
    case Repo.get(SearchMiss, id) do
      nil ->
        {:error, :not_found}

      miss ->
        now = DateTime.utc_now() |> DateTime.truncate(:second)

        miss
        |> SearchMiss.changeset(%{dismissed_at: now})
        |> Repo.update()
    end
  end

  defp group_guides_by_section(guides) do
    # Preserve order of first appearance for section groups
    {order, grouped} =
      Enum.reduce(guides, {[], %{}}, fn guide, {ord, map} ->
        key = guide.section_group
        ord = if Map.has_key?(map, key), do: ord, else: [key | ord]
        map = Map.update(map, key, [guide], &[guide | &1])
        {ord, map}
      end)

    order
    |> Enum.reverse()
    |> Enum.map(fn group_name ->
      %{name: group_name, guides: grouped |> Map.fetch!(group_name) |> Enum.reverse()}
    end)
  end
end
