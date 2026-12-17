defmodule Claper.DemoEventTest do
  use ClaperWeb.ConnCase

  import Phoenix.LiveViewTest
  import Claper.AccountsFixtures

  alias Claper.{Accounts, Breakouts, DemoEvent, Events, Intro, Materials, Posts}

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

  setup do
    storage_dir =
      Path.join(System.tmp_dir!(), "claper-demo-test-#{System.unique_integer([:positive])}")

    File.mkdir_p!(storage_dir)
    prev_storage = Application.get_env(:claper, :storage_dir)
    prev_type = Application.get_env(:claper, :presentation_storage)
    Application.put_env(:claper, :storage_dir, storage_dir)
    Application.put_env(:claper, :presentation_storage, "local")

    on_exit(fn ->
      Application.put_env(:claper, :storage_dir, prev_storage)
      Application.put_env(:claper, :presentation_storage, prev_type)
      File.rm_rf!(storage_dir)
    end)

    :ok
  end

  test "creates a complete, distinct-brand demo event idempotently" do
    admin = admin_user_fixture()

    {:ok, event} = DemoEvent.ensure!(owner: admin, convert_slides: false)
    assert event.is_demo == true
    assert event.take_home_slides == true
    assert event.name =~ "Northstar Civic Lab"

    # Calling again is idempotent and returns the same event
    {:ok, same} = DemoEvent.ensure!(owner: admin, convert_slides: false)
    assert same.id == event.id

    # Intro page hides global brand, sets custom banner, blocks, and intro interactions
    intro = Intro.get_event_page(event)
    assert intro.show_brand == false
    assert intro.banner_src =~ "/uploads/intro/"
    assert length(intro.blocks) >= 8

    # Slide interactions + 2-packet breakout
    pf =
      Claper.Repo.preload(event.presentation_file, [
        :polls,
        :word_clouds,
        :quizzes,
        :forms,
        :embeds
      ])

    assert length(pf.polls) == 1
    assert length(pf.word_clouds) == 1
    assert length(pf.quizzes) == 1
    assert length(pf.forms) == 1
    assert length(pf.embeds) == 1

    [breakout] = Breakouts.list_breakouts(pf.id)
    breakout = Breakouts.get_breakout!(breakout.id)
    assert breakout.material_mode == "per_case"
    assert length(breakout.packets) == 2

    # Handouts & take-home PDFs
    assert length(Materials.list_materials(event, "handout")) == 1
    assert length(Materials.list_materials(event, "take_home")) == 2

    # Sample Q&A posts, pinned post, and facilitator reply
    posts = Posts.list_posts(event.uuid)
    assert length(posts) == 3
    assert Enum.any?(posts, & &1.pinned)
    assert Enum.any?(posts, &(length(&1.replies) == 1))
  end

  test "every signed-in facilitator sees the demo event, can manage and duplicate it, but cannot edit or delete it",
       %{conn: conn} do
    admin = admin_user_fixture()
    facilitator = confirmed_user_fixture()

    {:ok, demo} = DemoEvent.ensure!(owner: admin, convert_slides: false)

    # Access checks
    assert Events.can_manage?(facilitator, demo)
    assert_raise Ecto.NoResultsError, fn -> Events.get_owned_event!(facilitator, demo.uuid) end
    assert Events.get_owned_event!(admin, demo.uuid).id == demo.id

    # Inactivity terminator never terminates demo events
    future = NaiveDateTime.utc_now() |> NaiveDateTime.add(365 * 86_400)
    assert Events.terminate_inactive_events(future) == 0

    # Facilitator sees demo event with Demo badge on My events, can Open and Duplicate, not Edit/Delete
    {:ok, view, html} = conn |> log_in_user(facilitator) |> live(~p"/events")
    assert html =~ demo.name
    assert html =~ "Demo"
    assert html =~ ~p"/e/#{demo.code}/manage"
    assert html =~ "Duplicate"
    refute html =~ ~p"/events/#{demo.uuid}/edit"

    # Facilitator can open Manage screen, Presenter view, and Intro builder
    {:ok, _manage_view, manage_html} =
      conn |> log_in_user(facilitator) |> live(~p"/e/#{demo.code}/manage")

    assert manage_html =~ demo.name
    assert manage_html =~ ~p"/e/#{demo.code}/intro/preview"

    {:ok, _presenter_view, presenter_html} =
      conn |> log_in_user(facilitator) |> live(~p"/e/#{demo.code}/presenter")

    assert presenter_html =~ "id=\"join-banner\""
    refute presenter_html =~ "join-brand"

    {:ok, _intro_view, intro_html} =
      conn |> log_in_user(facilitator) |> live(~p"/e/#{demo.code}/intro")

    assert intro_html =~ "Welcome to the Northstar Civic Lab Demo"
    assert intro_html =~ "id=\"view-intro-top\""

    # Duplicating creates a non-demo copy owned by the facilitator
    {:ok, copy} = Events.duplicate_event(facilitator.id, demo.uuid)
    assert copy.user_id == facilitator.id
    assert copy.is_demo == false
    assert copy.id != demo.id

    _ = view
  end
end
