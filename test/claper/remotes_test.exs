defmodule Claper.RemotesTest do
  @moduledoc "Linking a remote to an account (docs/SECURITY.md, \"Remote controls\")."
  use Claper.DataCase, async: true

  import Claper.AccountsFixtures

  alias Claper.Remotes
  alias Claper.Remotes.LinkRequest

  defp linked(user, name \\ "Puck") do
    {:ok, %{device_code: dc, user_code: uc}} = Remotes.start_link(name)
    {:ok, _} = Remotes.approve(user, uc)
    {:ok, key} = Remotes.collect(dc)
    key
  end

  test "the device flow: pending until the person types the code, then a key, once" do
    user = user_fixture()
    {:ok, %{device_code: dc, user_code: uc}} = Remotes.start_link("Puck")
    assert uc =~ ~r/^[BCDFGHJKLMNPQRSTVWXZ]{4}-[BCDFGHJKLMNPQRSTVWXZ]{4}$/

    assert Remotes.collect(dc) == :pending
    # Typed in lower case, with spaces instead of the dash; linked at once
    assert {:ok, "Puck"} =
             Remotes.approve(user, uc |> String.downcase() |> String.replace("-", " "))

    assert [%{name: "Puck"}] = Remotes.list(user)
    assert {:ok, key} = Remotes.collect(dc)
    assert Remotes.user_for_key(key).id == user.id

    # Used up: the code can't be collected or typed again
    assert Remotes.collect(dc) == :expired
    assert Remotes.approve(user_fixture(), uc) == :error
    assert Repo.aggregate(LinkRequest, :count) == 0
  end

  test "the key is stored hashed, as an account token" do
    user = user_fixture()
    key = linked(user)
    [token] = Repo.all(from t in Claper.Accounts.UserToken, where: t.context == "remote")
    assert token.user_id == user.id
    raw = Base.url_decode64!(key, padding: false)
    refute token.token == raw
    assert token.token == :crypto.hash(:sha256, raw)
    refute Repo.exists?(from(r in LinkRequest))
  end

  test "wrong, expired and unknown codes" do
    user = user_fixture()
    assert Remotes.approve(user, "BCDF-GHJK") == :error
    assert Remotes.approve(user, "") == :error
    assert Remotes.approve(user, nil) == :error
    assert Remotes.collect("not-a-code") == :expired
    assert Remotes.collect(nil) == :expired

    {:ok, %{device_code: dc, user_code: uc}} = Remotes.start_link("Puck")

    Repo.update_all(LinkRequest,
      set: [
        expires_at: DateTime.add(DateTime.utc_now(), -1, :second) |> DateTime.truncate(:second)
      ]
    )

    assert Remotes.approve(user, uc) == :error
    assert Remotes.collect(dc) == :expired
    assert Repo.aggregate(LinkRequest, :count) == 0
  end

  test "a remote unlinked before it collects its key gets none" do
    user = user_fixture()
    {:ok, %{device_code: dc, user_code: uc}} = Remotes.start_link("Puck")
    {:ok, _} = Remotes.approve(user, uc)
    [%{id: id}] = Remotes.list(user)
    {:ok, _} = Remotes.unlink(user, id)
    assert Remotes.collect(dc) == :expired
  end

  test "a code typed by one person can't be taken by another" do
    {:ok, %{user_code: uc}} = Remotes.start_link("Puck")
    assert {:ok, _} = Remotes.approve(user_fixture(), uc)
    assert Remotes.approve(user_fixture(), uc) == :error
  end

  test "bad keys" do
    assert Remotes.user_for_key("nope") == nil

    assert Remotes.user_for_key(Base.url_encode64(:crypto.strong_rand_bytes(32), padding: false)) ==
             nil

    assert Remotes.user_for_key(nil) == nil
  end

  test "names are cleaned and kept short" do
    user = user_fixture()
    linked(user, "<b>John</b>\n")
    linked(user, String.duplicate("x", 80))
    linked(user, "")
    names = user |> Remotes.list() |> Enum.map(& &1.name) |> Enum.sort()
    assert names == Enum.sort(["bJohnb", String.duplicate("x", 40), "Remote"])
  end

  test "unlink: only your own remotes, and the key stops working" do
    user = user_fixture()
    key = linked(user)
    [%{id: id}] = Remotes.list(user)

    assert Remotes.unlink(user_fixture(), id) == :error
    assert Remotes.user_for_key(key)
    assert Remotes.unlink(user, id) == {:ok, "Puck"}
    assert Remotes.user_for_key(key) == nil
    assert Remotes.unlink(user, id) == :error
  end

  test "changing the password unlinks every remote" do
    user = user_fixture()
    key = linked(user)

    {:ok, _} =
      Claper.Accounts.update_user_password(user, valid_user_password(), %{
        password: "another long password 42!"
      })

    assert Remotes.user_for_key(key) == nil
  end

  test "keys older than a year stop working" do
    user = user_fixture()
    key = linked(user)

    Repo.update_all(from(t in Claper.Accounts.UserToken, where: t.context == "remote"),
      set: [inserted_at: NaiveDateTime.add(NaiveDateTime.utc_now(), -366 * 86_400, :second)]
    )

    assert Remotes.user_for_key(key) == nil
  end
end
