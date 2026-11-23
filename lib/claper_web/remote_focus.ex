defmodule ClaperWeb.RemoteFocus do
  @moduledoc """
  Which event a person has open, for their remote (docs/INTRO.md, "How the
  puck follows the open event").

  Every open manage screen is tracked with Presence under the person, with
  when it last came to the front (opened, or its window or tab got focus),
  as an ever-increasing number so two pages never tie. The open event is the
  one most recently in front. A closed page drops out by itself (Presence
  follows the page's process), so with every manage screen closed there is
  no open event.
  """
  alias Claper.Accounts.User
  alias Claper.Events
  alias ClaperWeb.Presence

  defp topic(%User{id: id}), do: "remote_focus:#{id}"
  defp key(pid), do: pid |> :erlang.pid_to_list() |> to_string()

  @doc "A manage screen opened (call from its process, once connected)."
  def track(pid, %User{} = user, event_id) do
    Presence.track(pid, topic(user), key(pid), %{event_id: event_id, at: now()})
  end

  @doc "That manage screen came to the front again."
  def touch(pid, %User{} = user) do
    Presence.update(pid, topic(user), key(pid), &Map.put(&1, :at, now()))
  end

  @doc """
  The event the person has open, as the remote sees it, or nil: code, name,
  whether it has started, and the join link its QR code carries.
  """
  def current(%User{} = user) do
    user
    |> topic()
    |> Presence.list()
    |> Enum.flat_map(fn {_key, %{metas: metas}} -> metas end)
    |> Enum.sort_by(& &1.at, :desc)
    |> Enum.find_value(fn %{event_id: id} -> describe(user, id) end)
  end

  defp describe(user, event_id) do
    now = NaiveDateTime.utc_now()

    with %Events.Event{} = event <- Claper.Repo.get(Events.Event, event_id),
         true <- is_nil(event.expired_at) or NaiveDateTime.compare(event.expired_at, now) == :gt,
         true <- Events.can_manage?(user, event) do
      event = Claper.Repo.preload(event, presentation_file: :presentation_state)
      state = event.presentation_file && event.presentation_file.presentation_state

      %{
        code: event.code,
        name: event.name,
        started: !!(state && state.started),
        join_url: ClaperWeb.Endpoint.url() <> "/e/" <> event.code
      }
    else
      _ -> nil
    end
  end

  defp now, do: System.unique_integer([:monotonic, :positive])
end
