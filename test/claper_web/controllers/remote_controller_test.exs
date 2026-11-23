defmodule ClaperWeb.RemoteControllerTest do
  @moduledoc "The API the puck talks to (ClaperWeb.RemoteController)."
  use ClaperWeb.ConnCase, async: false

  import Claper.{AccountsFixtures, EventsFixtures, PresentationsFixtures}

  alias Claper.Remotes
  alias ClaperWeb.RemoteFocus

  defp key_for(user) do
    {:ok, %{device_code: dc, user_code: uc}} = Remotes.start_link("Puck")
    {:ok, _} = Remotes.approve(user, uc)
    {:ok, key} = Remotes.collect(dc)
    key
  end

  defp event_for(user, started) do
    event = event_fixture(%{user: user})
    pf = presentation_file_fixture(%{event: event})
    presentation_state_fixture(%{presentation_file: pf, started: started})
    event
  end

  # A stand-in for an open manage screen
  defp open_page(user, event) do
    pid = spawn(fn -> Process.sleep(:infinity) end)
    {:ok, _} = RemoteFocus.track(pid, user, event.id)
    on_exit(fn -> Process.exit(pid, :kill) end)
    pid
  end

  defp current(conn, key),
    do: conn |> put_req_header("authorization", "Bearer " <> key) |> get(~p"/api/remote/current")

  test "linking: start, pending, the person types the code, the key", %{conn: conn} do
    body = conn |> post(~p"/api/remote/links", %{name: "John"}) |> json_response(200)
    assert %{"device_code" => dc, "user_code" => uc, "expires_in" => 600, "interval" => 5} = body

    assert build_conn() |> post(~p"/api/remote/token", %{device_code: dc}) |> json_response(400) ==
             %{"error" => "authorization_pending"}

    user = user_fixture()
    {:ok, "John"} = Remotes.approve(user, uc)

    conn = build_conn() |> post(~p"/api/remote/token", %{device_code: dc})
    assert %{"access_token" => key, "token_type" => "Bearer"} = json_response(conn, 200)
    assert get_resp_header(conn, "cache-control") == ["no-store"]
    assert Remotes.user_for_key(key).id == user.id

    assert build_conn() |> post(~p"/api/remote/token", %{device_code: dc}) |> json_response(400) ==
             %{"error" => "expired_token"}
  end

  test "the open event: none, then the one last in front, then none again", %{conn: conn} do
    user = user_fixture()
    key = key_for(user)

    assert conn |> current(key) |> json_response(200) == %{"event" => nil}

    a = event_for(user, false)
    b = event_for(user, true)
    page_a = open_page(user, a)
    _page_b = open_page(user, b)

    assert %{
             "event" => %{
               "code" => code,
               "started" => true,
               "name" => "some name",
               "join_url" => url
             }
           } =
             build_conn() |> current(key) |> json_response(200)

    assert code == b.code
    assert url == ClaperWeb.Endpoint.url() <> "/e/" <> b.code

    # Page A comes to the front
    {:ok, _} = RemoteFocus.touch(page_a, user)
    a_code = a.code

    assert %{"event" => %{"code" => ^a_code, "started" => false}} =
             build_conn() |> current(key) |> json_response(200)
  end

  test "someone else's open event is not shown", %{conn: conn} do
    user = user_fixture()
    other = user_fixture()
    open_page(other, event_for(other, true))
    assert conn |> current(key_for(user)) |> json_response(200) == %{"event" => nil}
  end

  test "an expired event is not shown", %{conn: conn} do
    user = user_fixture()
    event = event_for(user, true)
    open_page(user, event)

    {:ok, _} =
      Claper.Events.update_event(event, %{
        expired_at: NaiveDateTime.add(NaiveDateTime.utc_now(), -60, :second)
      })

    assert conn |> current(key_for(user)) |> json_response(200) == %{"event" => nil}
  end

  test "a closed page drops out", %{conn: conn} do
    user = user_fixture()
    key = key_for(user)
    pid = open_page(user, event_for(user, true))
    assert %{"event" => %{}} = conn |> current(key) |> json_response(200)

    ref = Process.monitor(pid)
    Process.exit(pid, :kill)
    assert_receive {:DOWN, ^ref, _, _, _}
    # Presence notices the exit on its own process; give it a moment
    assert eventually(fn -> RemoteFocus.current(user) == nil end)

    assert build_conn() |> current(key) |> json_response(200) == %{"event" => nil}
  end

  test "no key, a wrong key, an unlinked key", %{conn: conn} do
    assert conn |> get(~p"/api/remote/current") |> json_response(401) == %{
             "error" => "invalid_token"
           }

    assert build_conn() |> current("wrong") |> json_response(401) == %{"error" => "invalid_token"}

    user = user_fixture()
    key = key_for(user)
    [%{id: id}] = Remotes.list(user)
    {:ok, _} = Remotes.unlink(user, id)
    assert build_conn() |> current(key) |> json_response(401) == %{"error" => "invalid_token"}
  end

  defp eventually(fun, tries \\ 50) do
    cond do
      fun.() -> true
      tries == 0 -> false
      true -> Process.sleep(10) && eventually(fun, tries - 1)
    end
  end
end
