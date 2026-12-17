defmodule Claper.Help.Catalog do
  @moduledoc """
  Compile-time catalog of all Help chapters, guides, and searchable sections
  loaded from `priv/help/**/*.md`.

  Adding or editing any Markdown file under `priv/help/` triggers recompilation
  via `@external_resource`.
  """

  alias Claper.Help.{Chapter, Guide, Markdown, Section}

  @chapters [
    %Chapter{
      id: "events",
      title: "My events",
      description:
        "Creating events, uploading slides, sharing join links, and adding co-facilitators.",
      areas: ["events"],
      audience: :facilitator,
      order: 10
    },
    %Chapter{
      id: "manage",
      title: "Managing a live event",
      description: "Running the Manage screen, controlling slides, and moderating audience Q&A.",
      areas: ["manage"],
      audience: :facilitator,
      order: 20
    },
    %Chapter{
      id: "interactions",
      title: "Live interactions & materials",
      description:
        "Polls, quizzes, word clouds, forms, web content, live captions, and handouts.",
      areas: ["manage"],
      audience: :facilitator,
      order: 30
    },
    %Chapter{
      id: "presenter",
      title: "Presenting & remote control",
      description: "Projecting Presenter view on a big screen and using a Bluetooth remote.",
      areas: ["presenter", "manage"],
      audience: :facilitator,
      order: 40
    },
    %Chapter{
      id: "intros",
      title: "Intro pages",
      description:
        "Building what attendees see before you start the event, plus the Intro library.",
      areas: ["intros"],
      audience: :facilitator,
      order: 50
    },
    %Chapter{
      id: "breakouts",
      title: "Breakout groups",
      description: "Building small-group packets, running live breakouts, and reusing templates.",
      areas: ["breakouts"],
      audience: :facilitator,
      order: 60
    },
    %Chapter{
      id: "stats",
      title: "Reports & exports",
      description:
        "Viewing event statistics and exporting results, transcripts, and workshop bundles.",
      areas: ["stats"],
      audience: :facilitator,
      order: 70
    },
    %Chapter{
      id: "account",
      title: "My account & security",
      description:
        "Profile details, password rules, two-step sign-in, sessions, and linked remotes.",
      areas: ["account"],
      audience: :facilitator,
      order: 80
    },
    %Chapter{
      id: "admin",
      title: "Administration",
      description:
        "Managing users, all events, branding, global settings, integrations, and audit logs.",
      areas: ["admin-events", "admin-users", "admin-brand", "admin-settings", "admin-audit"],
      audience: :admin,
      order: 90
    }
  ]

  @chapters_by_id Map.new(@chapters, &{&1.id, &1})

  @help_paths Path.wildcard("priv/help/**/*.md") |> Enum.sort()

  for path <- @help_paths do
    @external_resource path
  end

  # Recompile when new Markdown files are added or removed under priv/help
  def __mix_recompile__? do
    Path.wildcard("priv/help/**/*.md") |> Enum.sort() != @help_paths
  end

  @guides (
            guides =
              Enum.map(@help_paths, fn path ->
                raw = File.read!(path)
                {meta, body} = Markdown.parse_frontmatter(raw)

                slug =
                  Map.get(meta, "slug") ||
                    path |> Path.basename(".md") |> Markdown.slugify()

                chapter_id = Map.fetch!(meta, "chapter")

                chapter =
                  Map.get(@chapters_by_id, chapter_id) ||
                    raise "Unknown Help chapter #{inspect(chapter_id)} in #{path}"

                audience =
                  case Map.get(meta, "audience", to_string(chapter.audience)) do
                    "admin" -> :admin
                    "facilitator" -> :facilitator
                    other -> raise "Invalid Help audience #{inspect(other)} in #{path}"
                  end

                areas =
                  case Map.get(meta, "areas") do
                    nil ->
                      chapter.areas

                    "" ->
                      chapter.areas

                    val ->
                      val
                      |> String.split(",")
                      |> Enum.map(&String.trim/1)
                      |> Enum.reject(&(&1 == ""))
                  end

                keywords =
                  case Map.get(meta, "keywords") do
                    nil ->
                      []

                    val ->
                      val
                      |> String.split(",")
                      |> Enum.map(&String.trim/1)
                      |> Enum.reject(&(&1 == ""))
                  end

                order =
                  case Integer.parse(Map.get(meta, "order", "100")) do
                    {n, ""} -> n
                    _ -> 100
                  end

                title = Map.fetch!(meta, "title")
                summary = Map.fetch!(meta, "summary")
                section_group = Map.get(meta, "section")

                compiled = Markdown.compile(body)

                sections =
                  Enum.map(compiled.sections, fn sec ->
                    %Section{
                      id: sec.id,
                      heading: sec.heading,
                      level: sec.level,
                      guide_slug: slug,
                      guide_title: title,
                      chapter_id: chapter.id,
                      chapter_title: chapter.title,
                      section_group: section_group,
                      areas: areas,
                      audience: audience,
                      keywords: keywords,
                      summary: summary,
                      plain_text: sec.plain_text,
                      html: sec.html
                    }
                  end)

                %Guide{
                  slug: slug,
                  title: title,
                  summary: summary,
                  chapter_id: chapter.id,
                  chapter_title: chapter.title,
                  section_group: section_group,
                  areas: areas,
                  audience: audience,
                  order: order,
                  keywords: keywords,
                  html: compiled.html,
                  plain_text: compiled.plain_text,
                  outline: compiled.outline,
                  sections: sections
                }
              end)

            slugs = Enum.map(guides, & &1.slug)

            if length(slugs) != length(Enum.uniq(slugs)) do
              dupes = slugs -- Enum.uniq(slugs)
              raise "Duplicate Help guide slugs found: #{inspect(dupes)}"
            end

            Enum.sort_by(guides, fn g ->
              {@chapters_by_id[g.chapter_id].order, g.order, g.title}
            end)
          )

  @guides_by_slug Map.new(@guides, &{&1.slug, &1})
  @sections Enum.flat_map(@guides, & &1.sections)

  @doc "All Help chapters in display order."
  def chapters, do: @chapters

  @doc "Looks up a chapter by ID."
  def get_chapter(id), do: Map.get(@chapters_by_id, id)

  @doc "All compiled Help guides in display order."
  def guides, do: @guides

  @doc "Looks up a guide by slug."
  def get_guide(slug), do: Map.get(@guides_by_slug, slug)

  @doc "All compiled searchable sections across all guides."
  def sections, do: @sections
end
