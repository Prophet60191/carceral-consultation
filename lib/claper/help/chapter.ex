defmodule Claper.Help.Chapter do
  @moduledoc """
  A top-level chapter in the Help guide, corresponding to a part of the app.
  """

  @enforce_keys [:id, :title, :description, :areas, :audience, :order]
  defstruct [:id, :title, :description, :areas, :audience, :order]

  @type audience :: :facilitator | :admin

  @type t :: %__MODULE__{
          id: String.t(),
          title: String.t(),
          description: String.t(),
          areas: [String.t()],
          audience: audience(),
          order: non_neg_integer()
        }
end
