defmodule Claper.Blocks.Block do
  @moduledoc """
  Someone blocked from an event (docs/BLOCKING.md): the code the room knows
  them by, the name they used, who blocked them and when.

  `identifier` is the attendee's browser code, or a signed-in person's user
  id as text.
  """
  use Ecto.Schema
  import Ecto.Changeset

  schema "event_blocks" do
    field :identifier, :string
    field :name, :string

    belongs_to :event, Claper.Events.Event
    belongs_to :blocked_by, Claper.Accounts.User

    timestamps()
  end

  @doc false
  def changeset(block, attrs) do
    block
    |> cast(attrs, [:identifier, :name, :event_id, :blocked_by_id])
    |> validate_required([:identifier, :event_id])
    |> validate_length(:name, max: 255)
    |> unique_constraint([:event_id, :identifier])
  end
end
