defmodule Claper.Blocks do
  @moduledoc """
  Blocking people from an event, and undoing it (docs/BLOCKING.md, agreed
  with Jose 2026-11-22).

  A block deletes everything the person wrote in the event and keeps them
  out: their phone leaves the room at once and can't join again. Unlike
  before, it can be undone from the event's Blocked list (Message Settings
  on the manage screen). Unblocking lets them back in; their deleted
  messages don't come back.

  A person is either an attendee, known by their browser code
  (`{:attendee, identifier}`), or someone signed in (`{:user, user_id}`).
  """
  import Ecto.Query

  alias Claper.Repo
  alias Claper.Events.Event
  alias Claper.Blocks.Block
  alias Claper.Posts.Post

  @doc "This event's blocks, newest first."
  def list_blocks(%Event{id: event_id}) do
    from(b in Block, where: b.event_id == ^event_id, order_by: [desc: b.inserted_at, desc: b.id])
    |> Repo.all()
  end

  @doc "Whether the person is blocked from the event."
  def blocked?(_event, nil), do: false

  def blocked?(%Event{id: event_id}, person) do
    identifier = identifier(person)
    Repo.exists?(from b in Block, where: b.event_id == ^event_id and b.identifier == ^identifier)
  end

  @doc """
  Blocks a person from the event, on behalf of `blocked_by` (a user, or
  nil). Keeps the name from their latest message, deletes all their
  messages, and tells their phone to leave. Blocking someone already
  blocked changes nothing.
  """
  def block(%Event{} = event, person, blocked_by) do
    identifier = identifier(person)

    result =
      %Block{}
      |> Block.changeset(%{
        event_id: event.id,
        identifier: identifier,
        name: latest_name(event, person),
        blocked_by_id: blocked_by && blocked_by.id
      })
      |> Repo.insert(on_conflict: :nothing, conflict_target: [:event_id, :identifier])

    with {:ok, block} <- result do
      delete_messages(event, person)
      Phoenix.PubSub.broadcast(Claper.PubSub, "event:#{event.uuid}", {:banned, raw(person)})
      broadcast_changed(event)
      {:ok, block}
    end
  end

  @doc "Lets a blocked person join again. `{:error, :not_found}` when there's no such block."
  def unblock(%Event{id: event_id} = event, block_id) do
    case Repo.get_by(Block, id: block_id, event_id: event_id) do
      nil ->
        {:error, :not_found}

      block ->
        with {:ok, block} <- Repo.delete(block) do
          broadcast_changed(event)
          {:ok, block}
        end
    end
  end

  @doc "Staff screens showing an event's Blocked list listen here."
  def subscribe(%Event{uuid: uuid}), do: Phoenix.PubSub.subscribe(Claper.PubSub, topic(uuid))

  defp broadcast_changed(%Event{uuid: uuid}),
    do: Phoenix.PubSub.broadcast(Claper.PubSub, topic(uuid), :blocks_changed)

  defp topic(uuid), do: "event_blocks:#{uuid}"

  defp identifier({:attendee, identifier}) when is_binary(identifier), do: identifier
  defp identifier({:user, user_id}) when is_integer(user_id), do: Integer.to_string(user_id)

  # What the room compares against (`{:banned, ...}` in ClaperWeb.EventLive.Show)
  defp raw({_kind, value}), do: value

  defp messages(%Event{id: event_id}, {:attendee, identifier}),
    do: from(p in Post, where: p.event_id == ^event_id and p.attendee_identifier == ^identifier)

  defp messages(%Event{id: event_id}, {:user, user_id}),
    do: from(p in Post, where: p.event_id == ^event_id and p.user_id == ^user_id)

  defp latest_name(event, person) do
    from(p in messages(event, person),
      where: not is_nil(p.name) and p.name != "",
      order_by: [desc: p.inserted_at, desc: p.id],
      limit: 1,
      select: p.name
    )
    |> Repo.one()
  end

  defp delete_messages(event, {:attendee, identifier}),
    do: Claper.Posts.delete_all_posts(:attendee_identifier, identifier, event)

  defp delete_messages(event, {:user, user_id}),
    do: Claper.Posts.delete_all_posts(:user_id, user_id, event)
end
