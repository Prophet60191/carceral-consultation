defmodule Claper.Help.Markdown do
  @moduledoc """
  Zero-dependency Markdown compiler for Help guides (`priv/help/**/*.md`).

  Parses YAML-style frontmatter, renders escaped safe HTML, stamps deterministic
  slug IDs on every `##` and `###` heading, and splits the document into
  independently searchable sections for `Claper.Help.Search`.
  """

  @doc """
  Parses a Markdown document with `---` frontmatter into `{metadata, body}`.
  """
  def parse_frontmatter(raw) when is_binary(raw) do
    normalized = String.replace(raw, "\r\n", "\n")

    case Regex.run(~r/\A---\n(.*?)\n---\n(.*)\z/s, normalized) do
      [_, front, body] ->
        meta =
          front
          |> String.split("\n", trim: true)
          |> Enum.reduce(%{}, fn line, acc ->
            case String.split(line, ":", parts: 2) do
              [key, value] ->
                Map.put(acc, String.trim(key), String.trim(value))

              _ ->
                acc
            end
          end)

        {meta, String.trim(body)}

      _ ->
        {%{}, String.trim(normalized)}
    end
  end

  @doc """
  Compiles Markdown body text into:
    * `:html` — full rendered HTML string
    * `:plain_text` — stripped text across the whole guide
    * `:outline` — list of `%{id, heading, level}` for `##` and `###` headings
    * `:sections` — list of `%{id, heading, level, html, plain_text}` split at headings
  """
  def compile(body) when is_binary(body) do
    blocks = parse_blocks(body)
    {rendered_blocks, outline} = stamp_headings(blocks)

    sections = build_sections(rendered_blocks)

    full_html =
      rendered_blocks
      |> Enum.map_join("\n", &render_block/1)

    plain_text =
      sections
      |> Enum.map_join("\n\n", fn s ->
        [s.heading, s.plain_text]
        |> Enum.reject(&is_nil/1)
        |> Enum.reject(&(&1 == ""))
        |> Enum.join("\n")
      end)
      |> String.trim()

    %{
      html: full_html,
      plain_text: plain_text,
      outline: outline,
      sections: sections
    }
  end

  @doc """
  Converts heading text into a URL-safe slug.
  """
  def slugify(text) when is_binary(text) do
    text
    |> String.downcase()
    |> String.replace(~r/[^a-z0-9]+/u, "-")
    |> String.trim("-")
    |> String.slice(0, 64)
    |> case do
      "" -> "section"
      slug -> slug
    end
  end

  @doc """
  Strips inline Markdown syntax to produce clean plain text for search and snippets.
  """
  def strip_inline(text) when is_binary(text) do
    text
    |> String.replace(~r/\[([^\]]+)\]\([^)]+\)/, "\\1")
    |> String.replace(~r/\*\*([^*]+)\*\*/, "\\1")
    |> String.replace(~r/\*([^*]+)\*/, "\\1")
    |> String.replace(~r/`([^`]+)`/, "\\1")
    |> String.replace(~r/\s+/, " ")
    |> String.trim()
  end

  # ---- Block parser ----

  defp parse_blocks(body) do
    lines = String.split(body, "\n")
    do_parse_blocks(lines, []) |> Enum.reverse()
  end

  defp do_parse_blocks([], acc), do: acc

  defp do_parse_blocks([line | rest], acc) do
    trimmed = String.trim(line)

    cond do
      trimmed == "" ->
        do_parse_blocks(rest, acc)

      Regex.match?(~r/^-{3,}$/, trimmed) ->
        do_parse_blocks(rest, [{:hr} | acc])

      match = Regex.run(~r/^(\#{2,3})\s+(.+)$/, trimmed) ->
        [_, hashes, text] = match
        level = String.length(hashes)
        do_parse_blocks(rest, [{:heading, level, String.trim(text)} | acc])

      String.starts_with?(trimmed, ">") ->
        {quote_lines, remaining} = take_while_prefix([line | rest], ">")

        text =
          quote_lines
          |> Enum.map(fn l ->
            l |> String.trim_leading() |> String.replace_prefix(">", "") |> String.trim()
          end)
          |> Enum.join(" ")

        do_parse_blocks(remaining, [{:blockquote, text} | acc])

      table_start?([line | rest]) ->
        {table_lines, remaining} = take_table([line | rest])
        {headers, rows} = parse_table(table_lines)
        do_parse_blocks(remaining, [{:table, headers, rows} | acc])

      Regex.match?(~r/^[-*]\s+/, trimmed) ->
        {items, remaining} = take_list([line | rest], ~r/^\s*[-*]\s+(.*)$/)
        do_parse_blocks(remaining, [{:ul, items} | acc])

      Regex.match?(~r/^\d+\.\s+/, trimmed) ->
        {items, remaining} = take_list([line | rest], ~r/^\s*\d+\.\s+(.*)$/)
        do_parse_blocks(remaining, [{:ol, items} | acc])

      true ->
        {para_lines, remaining} = take_paragraph([line | rest])
        text = para_lines |> Enum.map(&String.trim/1) |> Enum.join(" ")
        do_parse_blocks(remaining, [{:paragraph, text} | acc])
    end
  end

  defp take_while_prefix(lines, prefix) do
    Enum.split_while(lines, fn line ->
      String.starts_with?(String.trim_leading(line), prefix)
    end)
  end

  defp table_start?([header, sep | _]) do
    String.contains?(header, "|") and
      Regex.match?(~r/^\s*\|?\s*:?-{2,}:?\s*(\|\s*:?-{2,}:?\s*)+\|?\s*$/, sep)
  end

  defp table_start?(_), do: false

  defp take_table(lines) do
    Enum.split_while(lines, fn line ->
      trimmed = String.trim(line)
      trimmed != "" and String.contains?(trimmed, "|")
    end)
  end

  defp parse_table([header, _sep | rows]) do
    {split_table_row(header), Enum.map(rows, &split_table_row/1)}
  end

  defp split_table_row(line) do
    line
    |> String.trim()
    |> String.trim_leading("|")
    |> String.trim_trailing("|")
    |> String.split("|")
    |> Enum.map(&String.trim/1)
  end

  defp take_list(lines, item_regex) do
    do_take_list(lines, item_regex, [])
  end

  defp do_take_list([], _regex, acc), do: {Enum.reverse(acc), []}

  defp do_take_list([line | rest] = all, regex, acc) do
    case Regex.run(regex, line) do
      [_, content] ->
        do_take_list(rest, regex, [String.trim(content) | acc])

      nil ->
        # Continuation line indented under the previous list item
        if acc != [] and Regex.match?(~r/^\s{2,}\S/, line) and not block_boundary?(line) do
          [prev | tail] = acc
          do_take_list(rest, regex, [prev <> " " <> String.trim(line) | tail])
        else
          {Enum.reverse(acc), all}
        end
    end
  end

  defp take_paragraph(lines) do
    Enum.split_while(lines, fn line ->
      trimmed = String.trim(line)
      trimmed != "" and not block_boundary?(line)
    end)
  end

  defp block_boundary?(line) do
    trimmed = String.trim(line)

    Regex.match?(~r/^\#{2,3}\s+/, trimmed) or
      Regex.match?(~r/^-{3,}$/, trimmed) or
      String.starts_with?(trimmed, ">") or
      Regex.match?(~r/^[-*]\s+/, trimmed) or
      Regex.match?(~r/^\d+\.\s+/, trimmed)
  end

  # ---- Heading slugs & section splitting ----

  defp stamp_headings(blocks) do
    {rev_blocks, rev_outline, _seen} =
      Enum.reduce(blocks, {[], [], %{}}, fn
        {:heading, level, text}, {b_acc, o_acc, seen} ->
          clean_text = strip_inline(text)
          base = slugify(clean_text)
          count = Map.get(seen, base, 0) + 1
          id = if count == 1, do: base, else: "#{base}-#{count}"
          seen = Map.put(seen, base, count)

          block = {:heading, level, text, id}
          outline_item = %{id: id, heading: clean_text, level: level}
          {[block | b_acc], [outline_item | o_acc], seen}

        block, {b_acc, o_acc, seen} ->
          {[block | b_acc], o_acc, seen}
      end)

    {Enum.reverse(rev_blocks), Enum.reverse(rev_outline)}
  end

  defp build_sections(blocks) do
    {current, rev_sections} =
      Enum.reduce(blocks, {new_section(nil, nil, 0), []}, fn
        {:heading, level, text, id} = block, {cur, acc} ->
          acc = maybe_push_section(cur, acc)
          next = %{id: id, heading: strip_inline(text), level: level, blocks: [block]}
          {next, acc}

        block, {cur, acc} ->
          {%{cur | blocks: [block | cur.blocks]}, acc}
      end)

    rev_sections
    |> then(&maybe_push_section(current, &1))
    |> Enum.reverse()
    |> Enum.map(fn sec ->
      ordered = Enum.reverse(sec.blocks)
      html = Enum.map_join(ordered, "\n", &render_block/1)

      plain_text =
        ordered
        |> Enum.reject(&match?({:heading, _, _, _}, &1))
        |> Enum.map_join(" ", &block_plain_text/1)
        |> String.replace(~r/\s+/, " ")
        |> String.trim()

      %{
        id: sec.id,
        heading: sec.heading,
        level: sec.level,
        html: html,
        plain_text: plain_text
      }
    end)
  end

  defp new_section(id, heading, level), do: %{id: id, heading: heading, level: level, blocks: []}

  defp maybe_push_section(%{blocks: []}, acc), do: acc
  defp maybe_push_section(sec, acc), do: [sec | acc]

  defp block_plain_text({:paragraph, text}), do: strip_inline(text)
  defp block_plain_text({:blockquote, text}), do: strip_inline(text)
  defp block_plain_text({:ul, items}), do: Enum.map_join(items, " ", &strip_inline/1)
  defp block_plain_text({:ol, items}), do: Enum.map_join(items, " ", &strip_inline/1)

  defp block_plain_text({:table, headers, rows}) do
    [headers | rows] |> List.flatten() |> Enum.map_join(" ", &strip_inline/1)
  end

  defp block_plain_text(_), do: ""

  # ---- HTML rendering ----

  defp render_block({:heading, 2, text, id}) do
    ~s(<h2 id="#{escape_attr(id)}" data-help-heading="#{escape_attr(id)}">#{render_inline(text)}</h2>)
  end

  defp render_block({:heading, 3, text, id}) do
    ~s(<h3 id="#{escape_attr(id)}" data-help-heading="#{escape_attr(id)}">#{render_inline(text)}</h3>)
  end

  defp render_block({:paragraph, text}) do
    "<p>#{render_inline(text)}</p>"
  end

  defp render_block({:blockquote, text}) do
    ~s(<blockquote class="help-callout"><p>#{render_inline(text)}</p></blockquote>)
  end

  defp render_block({:hr}), do: "<hr />"

  defp render_block({:ul, items}) do
    inner = Enum.map_join(items, "\n", fn item -> "<li>#{render_inline(item)}</li>" end)
    "<ul>\n#{inner}\n</ul>"
  end

  defp render_block({:ol, items}) do
    inner = Enum.map_join(items, "\n", fn item -> "<li>#{render_inline(item)}</li>" end)
    "<ol>\n#{inner}\n</ol>"
  end

  defp render_block({:table, headers, rows}) do
    head =
      "<thead><tr>" <>
        Enum.map_join(headers, "", fn h -> "<th>#{render_inline(h)}</th>" end) <>
        "</tr></thead>"

    body =
      "<tbody>" <>
        Enum.map_join(rows, "", fn row ->
          "<tr>" <>
            Enum.map_join(row, "", fn cell -> "<td>#{render_inline(cell)}</td>" end) <> "</tr>"
        end) <>
        "</tbody>"

    ~s(<div class="help-table-wrap"><table>#{head}#{body}</table></div>)
  end

  defp render_inline(text) do
    # Split on markdown links first so URLs are never mangled by emphasis rules
    Regex.split(~r/(\[[^\]]+\]\([^)]+\))/, text, include_captures: true)
    |> Enum.map_join("", fn chunk ->
      case Regex.run(~r/\A\[([^\]]+)\]\(([^)]+)\)\z/, chunk) do
        [_, label, href] ->
          render_link(label, String.trim(href))

        nil ->
          render_inline_formatting(chunk)
      end
    end)
  end

  defp render_link(label, href) do
    safe_label = render_inline_formatting(label)

    if safe_href?(href) do
      extra_attrs = help_link_attrs(href)

      ~s(<a href="#{escape_attr(href)}"#{extra_attrs}>#{safe_label}</a>)
    else
      safe_label
    end
  end

  defp safe_href?(href) do
    String.starts_with?(href, "/") or
      String.starts_with?(href, "#") or
      String.starts_with?(href, "https://") or
      String.starts_with?(href, "http://")
  end

  defp help_link_attrs(href) do
    case Regex.run(~r/\A\/help\/([a-z0-9-]+)(?:#([a-z0-9-]+))?\z/, href) do
      [_, slug] ->
        ~s( data-help-link="#{escape_attr(slug)}")

      [_, slug, section] ->
        ~s( data-help-link="#{escape_attr(slug)}" data-help-section="#{escape_attr(section)}")

      _ ->
        ""
    end
  end

  defp render_inline_formatting(text) do
    text
    |> escape_html()
    |> String.replace(~r/`([^`]+)`/, ~s(<kbd class="help-kbd">\\1</kbd>))
    |> String.replace(~r/\*\*([^*]+)\*\*/, "<strong>\\1</strong>")
    |> String.replace(~r/(?<!\*)\*([^*]+)\*(?!\*)/, "<em>\\1</em>")
  end

  defp escape_html(text) do
    text
    |> String.replace("&", "&amp;")
    |> String.replace("<", "&lt;")
    |> String.replace(">", "&gt;")
    |> String.replace("\"", "&quot;")
  end

  defp escape_attr(text), do: escape_html(text)
end
