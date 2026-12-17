defmodule Claper.Help.Search do
  @moduledoc """
  Section-level search engine for the Help guide.

  Indexes every `##` / `###` section (and guide intro) so searches land on the
  exact task or answer the user needs. Supports:

    * Multi-word queries in any order
    * Prefix matching ("break" finds "breakout")
    * Domain synonym expansion ("projector" -> "presenter", "puck" -> "remote")
    * Single-edit typo tolerance for words of 5+ characters
    * Page-context boosting: matches in the chapter for the page the user is
      currently viewing rank first and are tagged `here: true`
    * Role filtering: admin-only sections are never returned to facilitators
  """

  alias Claper.Help.{SearchHit, Section}

  # Everyday words mapped to app terms (bidirectional expansion at query time).
  @synonym_groups [
    ["projector", "big screen", "presenter", "screen", "display", "second screen"],
    ["clicker", "puck", "remote", "bluetooth", "cc remote"],
    ["kick", "ban", "remove person", "block", "unblock", "mute"],
    ["cohost", "co-host", "cofacilitator", "co-facilitator", "leader", "activity leader"],
    ["2fa", "mfa", "totp", "authenticator", "two-step", "backup codes", "recovery codes"],
    ["subtitles", "captions", "transcription", "microphone", "mistral", "voxtral"],
    ["slides", "deck", "pdf", "powerpoint", "thumbnails"],
    ["zip", "bundle", "export", "import", "backup", "portable"],
    ["sso", "oidc", "single sign-on", "openid"],
    ["lms", "lti", "canvas", "moodle", "blackboard", "grades", "gradebook"],
    ["handout", "handouts", "worksheet", "take-home", "materials", "download"],
    ["waiting", "waiting room", "ticket", "welcome", "intro", "pre-event"],
    ["chat", "q&a", "qa", "messages", "questions", "replies", "pin", "reactions"],
    ["small groups", "tables", "breakout", "breakouts", "note-taker", "packet"],
    [
      "logo",
      "icon",
      "home screen",
      "photo",
      "brand",
      "branding",
      "dark mode",
      "light mode",
      "theme"
    ],
    ["analytics", "report", "reports", "csv", "stats", "statistics", "qti"],
    ["invite", "invitation", "accounts", "users", "role", "admin", "disable"],
    ["sudo", "reauth", "confirm password", "sessions", "devices", "sign out"]
  ]

  @max_results 25

  @doc """
  Searches `sections` for `query`.

  Options:
    * `:admin?` — boolean (default `false`); when false, `:admin` sections are excluded
    * `:area` — current page area string (e.g. `"manage"`); boosts matching chapters
    * `:chapter_id` — optional chapter filter string
    * `:limit` — max hits returned (default #{@max_results})
  """
  def search(sections, query, opts \\ []) when is_list(sections) and is_binary(query) do
    trimmed = normalize(query)

    if String.length(trimmed) < 2 do
      []
    else
      admin? = Keyword.get(opts, :admin?, false)
      area = Keyword.get(opts, :area)
      chapter_id = Keyword.get(opts, :chapter_id)
      limit = Keyword.get(opts, :limit, @max_results)

      tokens = tokenize(trimmed)
      expanded = expand_tokens(tokens)

      sections
      |> Enum.filter(fn sec ->
        (admin? or sec.audience == :facilitator) and
          (is_nil(chapter_id) or chapter_id == "" or sec.chapter_id == chapter_id)
      end)
      |> Enum.reduce([], fn sec, acc ->
        case score_section(sec, trimmed, tokens, expanded, area) do
          nil -> acc
          hit -> [hit | acc]
        end
      end)
      |> Enum.sort_by(fn hit ->
        {
          if(hit.here, do: 0, else: 1),
          -hit.score,
          if(hit.heading_hit, do: 0, else: 1),
          hit.guide_title
        }
      end)
      |> dedupe_by_guide()
      |> Enum.take(limit)
    end
  end

  @doc """
  Normalizes a user search string for consistent matching and search-miss logging.
  """
  def normalize(raw) when is_binary(raw) do
    raw
    |> String.downcase()
    |> String.replace(~r/\s+/, " ")
    |> String.trim()
  end

  defp tokenize(normalized) do
    normalized
    |> String.replace(~r/[^a-z0-9\s-]/u, " ")
    |> String.split(~r/\s+/, trim: true)
    |> Enum.uniq()
  end

  defp expand_tokens(tokens) do
    phrase = Enum.join(tokens, " ")

    synonym_extras =
      @synonym_groups
      |> Enum.flat_map(fn group ->
        matched? =
          Enum.any?(group, fn term ->
            term == phrase or
              Enum.any?(tokens, fn t ->
                String.length(t) >= 3 and (term == t or String.starts_with?(term, t))
              end)
          end)

        if matched?, do: group, else: []
      end)
      |> Enum.flat_map(&tokenize/1)
      |> Enum.uniq()

    %{primary: tokens, synonyms: synonym_extras -- tokens}
  end

  defp score_section(%Section{} = sec, phrase, tokens, expanded, area) do
    title_norm = normalize(sec.guide_title)
    heading_norm = if sec.heading, do: normalize(sec.heading), else: ""
    summary_norm = normalize(sec.summary || "")
    keywords_norm = Enum.map_join(sec.keywords, " ", &normalize/1)
    body_norm = normalize(sec.plain_text)

    title_words = tokenize(title_norm)
    heading_words = tokenize(heading_norm)
    keyword_words = tokenize(keywords_norm)
    summary_words = tokenize(summary_norm)
    body_words = tokenize(body_norm)

    {primary_hits, primary_score, heading_hit?} =
      Enum.reduce(tokens, {0, 0, false}, fn token, {hits, score, h_hit} ->
        t_score = field_token_score(token, title_norm, title_words, 50)
        h_score = field_token_score(token, heading_norm, heading_words, 46)
        k_score = field_token_score(token, keywords_norm, keyword_words, 32)
        s_score = field_token_score(token, summary_norm, summary_words, 24)
        b_score = field_token_score(token, body_norm, body_words, 14)

        best = max(max(max(t_score, h_score), max(k_score, s_score)), b_score)

        if best > 0 do
          # Add full best + small bonus for appearing in multiple fields
          total = t_score + h_score + k_score + div(s_score, 2) + div(b_score, 2)
          {hits + 1, score + total, h_hit or h_score > 0}
        else
          {hits, score, h_hit}
        end
      end)

    synonym_score =
      Enum.reduce(expanded.synonyms, 0, fn syn, acc ->
        cond do
          String.contains?(heading_norm, syn) -> acc + 26
          String.contains?(title_norm, syn) -> acc + 24
          String.contains?(keywords_norm, syn) -> acc + 20
          String.contains?(body_norm, syn) -> acc + 10
          true -> acc
        end
      end)

    # Require either:
    # - all primary tokens matched (for 1-2 word queries),
    # - at least ceil(length * 0.6) primary tokens matched (for 3+ word queries), or
    # - a strong synonym match when the user used an alternate name like "puck" or "2fa"
    min_required =
      case length(tokens) do
        n when n <= 2 -> n
        n -> ceil(n * 0.6)
      end

    qualifies? = primary_hits >= min_required or synonym_score >= 20

    if qualifies? and primary_score + synonym_score > 0 do
      phrase_bonus =
        cond do
          String.contains?(heading_norm, phrase) -> 90
          String.contains?(title_norm, phrase) -> 80
          String.contains?(keywords_norm, phrase) -> 45
          String.contains?(body_norm, phrase) -> 30
          true -> 0
        end

      here? = is_binary(area) and area != "" and area in sec.areas
      total_score = primary_score + synonym_score + phrase_bonus

      # Prefer a snippet from the section body centered on a matched token
      snippet = extract_snippet(sec.plain_text, tokens ++ expanded.synonyms)

      %SearchHit{
        guide_slug: sec.guide_slug,
        guide_title: sec.guide_title,
        chapter_id: sec.chapter_id,
        chapter_title: sec.chapter_title,
        section_id: sec.id,
        section_heading: sec.heading,
        summary: sec.summary || "",
        snippet: snippet,
        here: here?,
        audience: sec.audience,
        score: total_score,
        heading_hit: heading_hit?
      }
    else
      nil
    end
  end

  defp field_token_score(_token, "", _words, _weight), do: 0

  defp field_token_score(token, field_norm, words, weight) do
    cond do
      token in words ->
        weight

      Enum.any?(words, &String.starts_with?(&1, token)) ->
        round(weight * 0.85)

      String.length(token) >= 3 and String.contains?(field_norm, token) ->
        round(weight * 0.7)

      String.length(token) >= 5 and Enum.any?(words, &close_typo?(token, &1)) ->
        round(weight * 0.55)

      true ->
        0
    end
  end

  # Fast edit-distance <= 1 check (handles single substitution, insertion, deletion, or swap)
  defp close_typo?(a, b) do
    la = String.length(a)
    lb = String.length(b)

    if abs(la - lb) > 1 or lb < 4 do
      false
    else
      edit_distance_at_most_one?(String.graphemes(a), String.graphemes(b))
    end
  end

  defp edit_distance_at_most_one?([], []), do: true
  defp edit_distance_at_most_one?([_], []), do: true
  defp edit_distance_at_most_one?([], [_]), do: true

  defp edit_distance_at_most_one?([x | xs], [x | ys]),
    do: edit_distance_at_most_one?(xs, ys)

  defp edit_distance_at_most_one?([x, y | xs], [y, x | ys]), do: xs == ys
  defp edit_distance_at_most_one?([_ | xs], [_ | ys]) when length(xs) == length(ys), do: xs == ys
  defp edit_distance_at_most_one?([_ | xs], ys) when length(xs) == length(ys), do: xs == ys
  defp edit_distance_at_most_one?(xs, [_ | ys]) when length(xs) == length(ys), do: xs == ys
  defp edit_distance_at_most_one?(_, _), do: false

  # Keep the best matching section per guide; allow a second section from the
  # same guide only when its heading also directly matched.
  defp dedupe_by_guide(hits) do
    {rev_kept, _counts} =
      Enum.reduce(hits, {[], %{}}, fn hit, {acc, counts} ->
        seen = Map.get(counts, hit.guide_slug, 0)

        cond do
          seen == 0 ->
            {[hit | acc], Map.put(counts, hit.guide_slug, 1)}

          seen == 1 and hit.heading_hit and not is_nil(hit.section_id) ->
            {[hit | acc], Map.put(counts, hit.guide_slug, 2)}

          true ->
            {acc, counts}
        end
      end)

    Enum.reverse(rev_kept)
  end

  defp extract_snippet("", _terms), do: nil

  defp extract_snippet(plain_text, terms) do
    lower = String.downcase(plain_text)

    match_pos =
      terms
      |> Enum.filter(&(String.length(&1) >= 2))
      |> Enum.map(fn term ->
        case :binary.match(lower, term) do
          {idx, _len} -> idx
          :nomatch -> nil
        end
      end)
      |> Enum.reject(&is_nil/1)
      |> Enum.min(fn -> nil end)

    case match_pos do
      nil ->
        truncate(plain_text, 145)

      byte_idx ->
        # Convert byte offset safely via prefix slicing
        char_idx =
          lower
          |> binary_part(0, byte_idx)
          |> String.length()

        start_at = max(0, char_idx - 42)
        slice = String.slice(plain_text, start_at, 150) |> String.trim()
        prefix = if start_at > 0, do: "…", else: ""
        suffix = if start_at + 150 < String.length(plain_text), do: "…", else: ""
        prefix <> slice <> suffix
    end
  end

  defp truncate(text, max_len) do
    if String.length(text) <= max_len do
      text
    else
      String.slice(text, 0, max_len) |> String.trim_trailing() |> Kernel.<>("…")
    end
  end
end
