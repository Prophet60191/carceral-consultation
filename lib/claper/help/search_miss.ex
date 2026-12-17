defmodule Claper.Help.SearchMiss do
  @moduledoc """
  Records a Help search query that returned zero guides, so administrators can
  spot missing documentation or missing everyday keywords.
  """

  use Ecto.Schema
  import Ecto.Changeset

  schema "help_search_misses" do
    field :query, :string
    field :area, :string
    field :count, :integer, default: 1
    field :first_seen_at, :utc_datetime
    field :last_seen_at, :utc_datetime
    field :dismissed_at, :utc_datetime

    timestamps(type: :utc_datetime)
  end

  def changeset(miss, attrs) do
    miss
    |> cast(attrs, [:query, :area, :count, :first_seen_at, :last_seen_at, :dismissed_at])
    |> validate_required([:query, :count, :first_seen_at, :last_seen_at])
    |> validate_length(:query, min: 3, max: 160)
    |> unique_constraint(:query)
  end
end
