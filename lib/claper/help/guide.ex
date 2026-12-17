defmodule Claper.Help.Guide do
  @moduledoc """
  A compiled Help guide loaded from `priv/help/**/*.md`.
  """

  @enforce_keys [
    :slug,
    :title,
    :summary,
    :chapter_id,
    :chapter_title,
    :areas,
    :audience,
    :order,
    :keywords,
    :html,
    :plain_text,
    :outline,
    :sections
  ]
  defstruct [
    :slug,
    :title,
    :summary,
    :chapter_id,
    :chapter_title,
    :section_group,
    :areas,
    :audience,
    :order,
    :keywords,
    :html,
    :plain_text,
    :outline,
    :sections
  ]

  @type outline_item :: %{id: String.t(), heading: String.t(), level: non_neg_integer()}

  @type t :: %__MODULE__{
          slug: String.t(),
          title: String.t(),
          summary: String.t(),
          chapter_id: String.t(),
          chapter_title: String.t(),
          section_group: String.t() | nil,
          areas: [String.t()],
          audience: :facilitator | :admin,
          order: non_neg_integer(),
          keywords: [String.t()],
          html: String.t(),
          plain_text: String.t(),
          outline: [outline_item()],
          sections: [Claper.Help.Section.t()]
        }
end
