defmodule ClaperWeb.RemoteController do
  @moduledoc """
  The API a remote control (the puck) talks to (docs/INTRO.md, "How the puck
  follows the open event"; docs/SECURITY.md, "Remote controls").

  - `POST /api/remote/links` `{"name": "Puck"}`: start linking. Returns the
    secret `device_code`, the `user_code` to show, `expires_in` and
    `interval` (seconds between `token` calls).
  - `POST /api/remote/token` `{"device_code": ...}`: the key, once the person
    has typed the code. Until then `400 {"error": "authorization_pending"}`;
    a code that ran out (or never existed) gets `expired_token`, and the
    remote starts again. The errors are those of RFC 8628.
  - `GET /api/remote/current`, `Authorization: Bearer <key>`: the event the
    person has open, or `{"event": null}`. A key that no longer works gets
    `401 {"error": "invalid_token"}`, and the remote links again.

  No answer is cached.
  """
  use ClaperWeb, :controller

  alias Claper.Remotes

  def create_link(conn, params) do
    {:ok, %{device_code: device_code, user_code: user_code}} =
      Remotes.start_link(params["name"])

    conn
    |> no_store()
    |> json(%{
      device_code: device_code,
      user_code: user_code,
      expires_in: Remotes.link_seconds(),
      interval: Remotes.poll_seconds()
    })
  end

  def token(conn, params) do
    case Remotes.collect(params["device_code"]) do
      {:ok, key} ->
        conn |> no_store() |> json(%{access_token: key, token_type: "Bearer"})

      :pending ->
        conn |> no_store() |> put_status(400) |> json(%{error: "authorization_pending"})

      :expired ->
        conn |> no_store() |> put_status(400) |> json(%{error: "expired_token"})
    end
  end

  def current(conn, _params) do
    with ["Bearer " <> key] <- get_req_header(conn, "authorization"),
         %Claper.Accounts.User{} = user <- Remotes.user_for_key(String.trim(key)) do
      conn |> no_store() |> json(%{event: ClaperWeb.RemoteFocus.current(user)})
    else
      _ ->
        conn
        |> no_store()
        |> put_resp_header("www-authenticate", "Bearer")
        |> put_status(401)
        |> json(%{error: "invalid_token"})
    end
  end

  defp no_store(conn), do: put_resp_header(conn, "cache-control", "no-store")
end
