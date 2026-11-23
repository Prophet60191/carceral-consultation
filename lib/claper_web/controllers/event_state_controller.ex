defmodule ClaperWeb.EventStateController do
  @moduledoc """
  Read-only status of a live event, for CC Remote — Jose's presentation remote
  (the Bench Puck), which shows Start Event or Back to Intro to match
  (docs/INTRO.md, decision 17).

  Public on purpose: it says only whether the event has started, which anyone
  holding the code already sees by joining (intro page vs. slides). Nothing
  else about the event is returned. Unknown and expired codes are 404.
  """
  use ClaperWeb, :controller

  def show(conn, %{"code" => code}) do
    conn = put_resp_header(conn, "cache-control", "no-store")

    case Claper.Events.get_event_with_code(String.downcase(code),
           presentation_file: :presentation_state
         ) do
      %{presentation_file: %{presentation_state: %{started: started}}} ->
        json(conn, %{started: started})

      _ ->
        conn |> put_status(:not_found) |> json(%{error: "not_found"})
    end
  end
end
