defmodule Claper.Help.Section do
  @moduledoc """
  A single searchable section inside a Help guide, delimited by a Markdown
  `##` or `###` heading (or the guide's opening summary before the first heading).
  """

  @enforce_keys [
    :id,
    :heading,
    :level,
    :guide_slug,
    :guide_title,
    :chapter_id,
    :chapter_title,
    :areas,
    :audience,
    :keywords,
    :plain_text,
    :html
  ]
  defstruct [
    :id,
    :heading,
    :level,
    :guide_slug,
    :guide_title,
    :chapter_id,
    :chapter_title,
    :section_group,
    :areas,
    :audience,
    :keywords,
    :summary,
    :plain_text,
    :html
  ]

  @type t :: %__MODULE__{
          id: String.t() | nil,
          heading: String.t() | nil,
          level: non_neg_integer(),
          guide_slug: String.t(),
          guide_title: String.t(),
          chapter_id: String.t(),
          chapter_title: String.t(),
          section_group: String.t() | nil,
          areas: [String.t()],
          audience: :facilitator | :admin,
          keywords: [String.t()],
          summary: String.t() | nil,
          plain_text: String.t(),
          html: String.t()
        }
end
