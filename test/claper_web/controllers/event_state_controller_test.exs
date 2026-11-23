defmodule ClaperWeb.EventStateControllerTest do
  use ClaperWeb.ConnCase, async: true

  import Claper.PresentationsFixtures

  defp event_with_state(attrs) do
    presentation_file = presentation_file_fixture(%{}, [:event])
    state = presentation_state_fixture(Map.put(attrs, :presentation_file, presentation_file))
    {presentation_file.event, state}
  end

  test "an event that hasn't started", %{conn: conn} do
    {event, _state} = event_with_state(%{started: false})
    conn = get(conn, ~p"/api/e/#{event.code}/state")
    assert json_response(conn, 200) == %{"started" => false}
    assert get_resp_header(conn, "cache-control") == ["no-store"]
  end

  test "a started event, and the code in capitals", %{conn: conn} do
    {event, _state} = event_with_state(%{started: true})
    conn = get(conn, ~p"/api/e/#{String.upcase(event.code)}/state")
    assert json_response(conn, 200) == %{"started" => true}
  end

  test "follows Start event / Back to intro", %{conn: conn} do
    {event, state} = event_with_state(%{started: false})
    {:ok, _} = Claper.Presentations.update_presentation_state(state, %{started: true})
    assert json_response(get(conn, ~p"/api/e/#{event.code}/state"), 200) == %{"started" => true}
  end

  test "an unknown code is 404", %{conn: conn} do
    assert json_response(get(conn, ~p"/api/e/nosuchcode/state"), 404) == %{"error" => "not_found"}
  end

  test "an expired event is 404", %{conn: conn} do
    {event, _state} = event_with_state(%{started: true})

    {:ok, _} =
      event
      |> Ecto.Changeset.change(
        expired_at:
          NaiveDateTime.add(NaiveDateTime.utc_now(), -60) |> NaiveDateTime.truncate(:second)
      )
      |> Claper.Repo.update()

    assert json_response(get(conn, ~p"/api/e/#{event.code}/state"), 404) == %{
             "error" => "not_found"
           }
  end
end
