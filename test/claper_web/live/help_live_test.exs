defmodule ClaperWeb.HelpLiveTest do
  use ClaperWeb.ConnCase

  import Phoenix.LiveViewTest
  import Claper.AccountsFixtures
  import Claper.EventsFixtures
  import Claper.PresentationsFixtures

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

  describe "authentication and role boundaries" do
    test "redirects guests away from /help and /help/:slug", %{conn: conn} do
      assert {:error, {:redirect, %{to: "/users/log_in"}}} = live(conn, ~p"/help")
      assert {:error, {:redirect, %{to: "/users/log_in"}}} = live(conn, ~p"/help/events-overview")
    end

    test "attendee join page does not render the Help panel or trigger button", %{conn: conn} do
      {:ok, _view, html} = live(conn, ~p"/")
      refute html =~ "data-help-panel"
      refute html =~ "data-help-button"
    end

    test "projected Presenter view does not render the Help panel or trigger button", %{
      conn: conn
    } do
      user = confirmed_user_fixture()
      event = event_fixture(user: user)
      presentation_file = presentation_file_fixture(event: event)
      _state = presentation_state_fixture(presentation_file: presentation_file)

      {:ok, _view, html} = conn |> log_in_user(user) |> live(~p"/e/#{event.code}/presenter")
      refute html =~ "data-help-panel"
      refute html =~ "data-help-button"
    end

    test "facilitator cannot see Administration chapter or open admin-only guides", %{conn: conn} do
      user = confirmed_user_fixture()
      authed_conn = log_in_user(conn, user)
      {:ok, view, html} = live(authed_conn, ~p"/help")

      assert html =~ "My events"
      refute html =~ "data-help-index-chapter=\"admin\""

      # Direct visit to an admin-only guide redirects back to /help
      {:ok, _view, redirected_html} =
        authed_conn
        |> live(~p"/help/admin-users-and-invitations")
        |> follow_redirect(authed_conn, ~p"/help")

      assert redirected_html =~ "Guide not found"

      # Searching for admin-only content returns facilitator results only
      rendered =
        view
        |> form("#help-search-form", %{"query" => "audit logs", "chapter" => ""})
        |> render_change()

      refute rendered =~ "admin-audit-logs-and-searches"
    end

    test "administrator sees Administration chapter and can open admin guides", %{conn: conn} do
      admin = admin_user_fixture()
      {:ok, _view, html} = conn |> log_in_user(admin) |> live(~p"/help")

      assert html =~ "data-help-index-chapter=\"admin\""

      {:ok, _view, guide_html} =
        conn |> log_in_user(admin) |> live(~p"/help/admin-users-and-invitations")

      assert guide_html =~ "Managing users, roles, and invitations"
      assert guide_html =~ "Admin only"

      # Both branding guides are accessible to admins
      {:ok, _view, brand_html} =
        conn |> log_in_user(admin) |> live(~p"/help/admin-brand-identity-and-images")

      assert brand_html =~ "How do Logo and Mark images work in Dark and Light themes?"

      {:ok, _view, icons_html} =
        conn |> log_in_user(admin) |> live(~p"/help/admin-brand-icons-and-legal")

      assert icons_html =~ "How do I set the Browser icon and phone home-screen icon?"
    end

    test "account menu button shows the signed-in person's first name for both admins and facilitators",
         %{conn: conn} do
      admin = admin_user_fixture()
      {:ok, _view, admin_html} = conn |> log_in_user(admin) |> live(~p"/events")

      assert admin_html =~ "data-account-button-label"

      assert Floki.parse_document!(admin_html)
             |> Floki.find("[data-account-button-label]")
             |> Floki.text()
             |> String.trim() == admin.first_name

      # Admin dropdown still contains the Admin link
      assert admin_html =~ ~s(href="/admin?from=events")

      facilitator = confirmed_user_fixture(first_name: "Maya", last_name: "Rivera")
      {:ok, _view, fac_html} = conn |> log_in_user(facilitator) |> live(~p"/events")

      assert Floki.parse_document!(fac_html)
             |> Floki.find("[data-account-button-label]")
             |> Floki.text()
             |> String.trim() == "Maya"

      # Facilitator dropdown does NOT contain the Admin link
      refute fac_html =~ ~s(href="/admin?from=events")
    end
  end

  describe "full /help search and navigation" do
    test "searches sections and navigates to a guide", %{conn: conn} do
      user = confirmed_user_fixture()
      {:ok, view, _html} = conn |> log_in_user(user) |> live(~p"/help")

      rendered =
        view
        |> form("#help-search-form", %{"query" => "volunteer note-taker", "chapter" => ""})
        |> render_change()

      assert rendered =~ "Running a live breakout session"
      assert rendered =~ "how-do-volunteer-note-takers-work"

      {:ok, _guide_view, guide_html} =
        conn |> log_in_user(user) |> live(~p"/help/breakouts-running-live")

      assert guide_html =~ "On this page"
      assert guide_html =~ "How do volunteer note-takers work?"
    end
  end

  describe "contextual slide-out Help panel on signed-in pages" do
    test "opens on My events, highlights This page, searches, reads inline, and logs misses", %{
      conn: conn
    } do
      user = confirmed_user_fixture()
      {:ok, view, html} = conn |> log_in_user(user) |> live(~p"/events")

      assert html =~ "data-help-panel"
      assert html =~ "data-help-button"

      # Open the slide-out drawer
      opened = view |> element("[data-help-button=\"bar\"]") |> render_click()
      assert opened =~ "data-open=\"true\""
      assert opened =~ "data-help-chapter=\"events\""
      assert opened =~ "This page"
      refute opened =~ "data-help-chapter=\"admin\""

      # Search inside the panel
      searched =
        view
        |> element("#help-panel form")
        |> render_change(%{"query" => "workshop bundle"})

      assert searched =~ "Exporting and importing workshop bundles"
      assert searched =~ "data-help-hit-here"

      # Open the specific matched section inline inside the panel
      reading =
        view
        |> element(
          "[data-help-hit=\"events-workshop-bundles\"][phx-value-section=\"how-do-i-import-a-workshop-bundle\"]"
        )
        |> render_click()

      assert reading =~ "data-help-entry=\"events-workshop-bundles\""
      assert reading =~ "All guides"

      # Back to list and trigger a search miss
      view |> element("[data-help-back]") |> render_click()

      missed =
        view
        |> element("#help-panel form")
        |> render_change(%{"query" => "xyzzy nonexistent feature"})

      assert missed =~ "data-help-no-hits"

      # Simulate the client hook debounce firing record_miss
      render_hook(view |> element("#help-panel"), "record_miss", %{
        "query" => "xyzzy nonexistent feature"
      })

      assert [%{query: "xyzzy nonexistent feature", area: "events", count: 1}] =
               Help.list_search_misses()
    end
  end
end
