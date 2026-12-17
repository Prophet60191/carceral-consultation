defmodule ClaperWeb.AdminLive.HelpSearchesLiveTest do
  use ClaperWeb.ConnCase

  import Phoenix.LiveViewTest
  import Claper.AccountsFixtures

  alias Claper.{Accounts, Help}

  defp ensure_roles do
    for name <- ["user", "admin"] do
      _ = Accounts.get_role_by_name(name) || elem(Accounts.create_role(%{name: name}), 1)
    end
  end

  defp admin_user_fixture do
    ensure_roles()
    user = confirmed_user_fixture()
    {:ok, admin} = Accounts.assign_role(user, "admin")
    admin
  end

  test "regular users cannot open Help searches", %{conn: conn} do
    user = confirmed_user_fixture()
    assert {:error, {:redirect, _}} = conn |> log_in_user(user) |> live(~p"/admin/help_searches")
  end

  test "administrators see empty state, active search misses, and can clear them", %{conn: conn} do
    admin = admin_user_fixture()
    {:ok, _view, empty_html} = conn |> log_in_user(admin) |> live(~p"/admin/help_searches")
    assert empty_html =~ "Nothing has come up empty lately."

    {:ok, miss} = Help.record_search_miss("attendance certificates", "stats")
    {:ok, _} = Help.record_search_miss("attendance certificates", "stats")

    {:ok, view, html} = conn |> log_in_user(admin) |> live(~p"/admin/help_searches")
    assert html =~ "attendance certificates"
    assert html =~ "Event stats"
    assert html =~ "2"

    after_clear =
      view
      |> element("#search-miss-#{miss.id} button")
      |> render_click()

    assert after_clear =~ "Nothing has come up empty lately."
    assert Help.list_search_misses() == []
  end

  test "a demoted administrator cannot clear a miss from an open page", %{conn: conn} do
    admin = admin_user_fixture()
    {:ok, miss} = Help.record_search_miss("slack webhook", "manage")

    {:ok, view, _html} = conn |> log_in_user(admin) |> live(~p"/admin/help_searches")
    {:ok, _} = Accounts.assign_role(admin, "user")

    assert {:error, {:redirect, %{to: "/"}}} =
             view
             |> element("#search-miss-#{miss.id} button")
             |> render_click()

    assert length(Help.list_search_misses()) == 1
  end
end
