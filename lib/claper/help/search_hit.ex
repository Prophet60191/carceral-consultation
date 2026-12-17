defmodule Claper.Help.SearchHit do
  @moduledoc """
  A ranked search match pointing to a Help guide and (when applicable) the
  specific heading section where the answer lives.
  """

  @enforce_keys [
    :guide_slug,
    :guide_title,
    :chapter_id,
    :chapter_title,
    :summary,
    :here,
    :audience,
    :score
  ]
  defstruct [
    :guide_slug,
    :guide_title,
    :chapter_id,
    :chapter_title,
    :section_id,
    :section_heading,
    :summary,
    :snippet,
    :here,
    :audience,
    :score,
    heading_hit: false
  ]

  @type t :: %__MODULE__{
          guide_slug: String.t(),
          guide_title: String.t(),
          chapter_id: String.t(),
          chapter_title: String.t(),
          section_id: String.t() | nil,
          section_heading: String.t() | nil,
          summary: String.t(),
          snippet: String.t() | nil,
          here: boolean(),
          audience: :facilitator | :admin,
          score: number(),
          heading_hit: boolean()
        }
end
