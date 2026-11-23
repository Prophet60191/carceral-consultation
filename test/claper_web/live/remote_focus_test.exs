defmodule ClaperWeb.RemoteFocusTest do
  @moduledoc "The remote follows the manage screen last in front (docs/INTRO.md, decision 17)."
  use ClaperWeb.ConnCase, async: false

  import Phoenix.LiveViewTest
  import Claper.{EventsFixtures, PresentationsFixtures}

  alias ClaperWeb.RemoteFocus

  setup :register_and_log_in_user

  defp event_for(user, started) do
    event = event_fixture(%{user: user})
    pf = presentation_file_fixture(%{event: event})
    presentation_state_fixture(%{presentation_file: pf, started: started})
    event
  end

  test "opening a manage screen, switching between two, Start event, closing", %{
    conn: conn,
    user: user
  } do
    a = event_for(user, false)
    b = event_for(user, false)
    assert RemoteFocus.current(user) == nil

    {:ok, view_a, _} = live(conn, ~p"/e/#{a.code}/manage")
    assert %{code: code_a, started: false} = RemoteFocus.current(user)
    assert code_a == a.code

    {:ok, view_b, _} = live(conn, ~p"/e/#{b.code}/manage")
    assert RemoteFocus.current(user).code == b.code

    # Back to A's window
    render_hook(view_a, "remote-focus", %{})
    assert RemoteFocus.current(user).code == a.code

    # Shift+G on A's manage screen (what the puck sends) starts A
    render_hook(view_a, "start-event", %{})
    assert %{code: ^code_a, started: true} = RemoteFocus.current(user)

    # A closes: B is the one left open
    ref = Process.monitor(view_a.pid)
    GenServer.stop(view_a.pid)
    assert_receive {:DOWN, ^ref, _, _, _}
    assert eventually(fn -> RemoteFocus.current(user).code == b.code end)
    _ = view_b
  end

  defp eventually(fun, tries \\ 50) do
    cond do
      fun.() -> true
      tries == 0 -> false
      true -> Process.sleep(10) && eventually(fun, tries - 1)
    end
  end
end
