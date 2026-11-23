defmodule Claper.Remotes do
  @moduledoc """
  Remote controls linked to an account (docs/INTRO.md, "How the puck follows
  the open event"; docs/SECURITY.md, "Remote controls").

  Linking follows the OAuth device flow (RFC 8628), the way a smart TV links
  to an account:

  1. The remote asks for a link (`start_link/1`) and gets a secret device
     code, which it keeps, and a short user code, which it shows.
  2. The person, signed in, types the user code under My account
     (`approve/2`). The remote is linked from that moment (listed, and
     unlinkable).
  3. The remote trades its device code for its key (`collect/1`).

  The key is derived from the device code (an HMAC), so the server never
  stores it: only its hash, as an account token (`users_tokens`, context
  `"remote"`), written when the person types the code. It ends when the person unlinks the remote, when they change their
  password or email (which ends all their tokens), or after `@key_days`.
  It only lets the remote read which event the person has open
  (`ClaperWeb.RemoteFocus`).
  """
  import Ecto.Query

  alias Claper.Accounts.{User, UserToken}
  alias Claper.Remotes.LinkRequest
  alias Claper.Repo

  @context "remote"
  @link_seconds 600
  @poll_seconds 5
  @key_days 365
  # RFC 8628 §6.1: consonants only, so a code never spells a word, and no
  # letters that look alike. 20^8 codes, with few alive at once and typing
  # limited per person (ClaperWeb.UserSettingsLive.Security).
  @alphabet ~c"BCDFGHJKLMNPQRSTVWXZ"
  @code_length 8
  @name_max 40

  @doc "How long a link request lives, and how often the remote may ask."
  def link_seconds, do: @link_seconds
  def poll_seconds, do: @poll_seconds

  @doc """
  Starts a link for a remote called `name`. Returns the device code (for
  the remote only) and the user code formatted for display ("BCDF-GHJK").
  Expired requests are cleared at the same time.
  """
  def start_link(name) do
    now = DateTime.utc_now() |> DateTime.truncate(:second)
    Repo.delete_all(from(r in LinkRequest, where: r.expires_at <= ^now))

    device_code = :crypto.strong_rand_bytes(32) |> Base.url_encode64(padding: false)
    user_code = random_user_code()

    %LinkRequest{}
    |> LinkRequest.changeset(%{
      device_code_hash: hash(device_code),
      key_hash: device_code |> derive_key() |> hash(),
      user_code: user_code,
      name: clean_name(name),
      expires_at: DateTime.add(now, @link_seconds, :second)
    })
    |> Repo.insert()
    |> case do
      {:ok, _} ->
        {:ok, %{device_code: device_code, user_code: format_code(user_code)}}

      # A user code already in use (rare): draw again
      {:error, %Ecto.Changeset{errors: [user_code: _]}} ->
        start_link(name)

      {:error, changeset} ->
        {:error, changeset}
    end
  end

  @doc """
  The signed-in person typed `code`: the waiting remote is linked to them.
  Returns its name, or `:error` if no remote is waiting with that code.
  """
  def approve(%User{id: user_id}, code) do
    now = DateTime.utc_now()

    Repo.transaction(fn ->
      with code when byte_size(code) == @code_length <- normalize_code(code),
           %LinkRequest{user_id: nil} = request <-
             Repo.one(
               from(r in LinkRequest,
                 where: r.user_code == ^code and r.expires_at > ^now,
                 lock: "FOR UPDATE"
               )
             ) do
        request |> Ecto.Changeset.change(user_id: user_id) |> Repo.update!()

        Repo.insert!(%UserToken{
          token: request.key_hash,
          context: @context,
          user_agent: request.name,
          user_id: user_id
        })

        request.name
      else
        _ -> Repo.rollback(:no_match)
      end
    end)
    |> case do
      {:ok, name} -> {:ok, name}
      {:error, _} -> :error
    end
  end

  @doc """
  The remote asks for its key with its device code: `{:ok, key}` once the
  person has typed the code (the request is then used up), `:pending` until
  then, `:expired` for a request that ran out or never existed, or a remote
  unlinked before it collected its key.
  """
  def collect(device_code) when is_binary(device_code) do
    now = DateTime.utc_now()

    case Repo.get_by(LinkRequest, device_code_hash: hash(device_code)) do
      nil ->
        :expired

      %LinkRequest{user_id: nil} = request ->
        if DateTime.compare(request.expires_at, now) == :gt do
          :pending
        else
          Repo.delete(request)
          :expired
        end

      %LinkRequest{} = request ->
        Repo.delete(request)
        linked? = Repo.exists?(UserToken.token_and_context_query(request.key_hash, @context))
        if linked?, do: {:ok, encode(derive_key(device_code))}, else: :expired
    end
  end

  def collect(_), do: :expired

  @doc "The person a remote's key belongs to, or nil."
  def user_for_key(key) when is_binary(key) do
    with {:ok, raw} <- Base.url_decode64(key, padding: false),
         32 <- byte_size(raw) do
      Repo.one(
        from(t in UserToken,
          join: u in assoc(t, :user),
          where:
            t.token == ^:crypto.hash(:sha256, raw) and t.context == @context and
              t.inserted_at > ago(@key_days, "day"),
          select: u
        )
      )
    else
      _ -> nil
    end
  end

  def user_for_key(_), do: nil

  @doc "The person's linked remotes, newest first."
  def list(%User{id: user_id}) do
    from(t in UserToken,
      where: t.user_id == ^user_id and t.context == @context,
      order_by: [desc: t.inserted_at, desc: t.id]
    )
    |> Repo.all()
    |> Enum.map(&%{id: &1.id, name: &1.user_agent, linked_at: &1.inserted_at})
  end

  @doc "Unlinks one of the person's own remotes. Returns its name, or `:error`."
  def unlink(%User{id: user_id}, id) do
    with {int_id, ""} <- Integer.parse(to_string(id)),
         %UserToken{} = t <-
           Repo.get_by(UserToken, id: int_id, user_id: user_id, context: @context) do
      Repo.delete!(t)
      {:ok, t.user_agent}
    else
      _ -> :error
    end
  end

  @doc "Typed codes compared without case, spaces or dashes."
  def normalize_code(code) when is_binary(code),
    do: code |> String.upcase() |> String.replace(~r/[^A-Z]/, "")

  def normalize_code(_), do: ""

  defp format_code(<<a::binary-size(4), b::binary>>), do: a <> "-" <> b

  defp random_user_code do
    for _ <- 1..@code_length, into: "", do: <<Enum.random(@alphabet)>>
  end

  defp clean_name(name) when is_binary(name) do
    name
    |> String.replace(~r/[^\p{L}\p{N} ._'-]/u, "")
    |> String.trim()
    |> String.slice(0, @name_max)
    |> case do
      "" -> "Remote"
      n -> n
    end
  end

  defp clean_name(_), do: "Remote"

  defp hash(code), do: :crypto.hash(:sha256, code)

  # The key the device code leads to: only the remote can compute it
  defp derive_key(device_code), do: :crypto.mac(:hmac, :sha256, device_code, "claper remote key")
  defp encode(key), do: Base.url_encode64(key, padding: false)
end
