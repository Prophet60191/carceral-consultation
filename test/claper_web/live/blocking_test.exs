defmodule ClaperWeb.BlockingTest do
  @moduledoc """
  Blocking and unblocking from the manage screen, staff message deletes,
  and what they leave in the Audit Log (docs/BLOCKING.md; Apple principles
  review, 2026-11-22).
  """
  use ClaperWeb.ConnCase, async: false

  import Ecto.Query
  import Phoenix.LiveViewTest
  import Claper.{EventsFixtures, PresentationsFixtures, PostsFixtures}

  alias Claper.Audit.Log
  alias Claper.Blocks
  alias Claper.Repo

  setup :register_and_log_in_user

  setup %{user: user} do
    event = event_fixture(%{user: user, expired_at: nil})
    presentation_file = presentation_file_fixture(%{event: event})
    presentation_state_fixture(%{presentation_file: presentation_file, started: true})
    %{event: event}
  end

  defp logs(action), do: Repo.all(from l in Log, where: l.action == ^action, order_by: l.id)

  defp phone(event, identifier) do
    conn =
      Phoenix.ConnTest.build_conn()
      |> Plug.Test.init_test_session(%{attendee_identifier: identifier})

    live(conn, ~p"/e/#{event.code}")
  end

  defp attendee_post(event, identifier, name, body) do
    post_fixture(%{
      event: event,
      user_id: nil,
      attendee_identifier: identifier,
      name: name,
      body: body
    })
  end

  describe "Claper.Blocks" do
    test "a block keeps the latest name, deletes their messages, and can be undone", %{
      event: event,
      user: user
    } do
      attendee_post(event, "phone-a", "Dana", "first")
      attendee_post(event, "phone-a", "Dana R.", "second")
      kept = attendee_post(event, "phone-b", "Sam", "kept")

      assert {:ok, block} = Blocks.block(event, {:attendee, "phone-a"}, user)
      assert block.name == "Dana R."
      assert block.blocked_by_id == user.id
      assert Blocks.blocked?(event, {:attendee, "phone-a"})
      refute Blocks.blocked?(event, {:attendee, "phone-b"})

      assert [%{id: kept_id}] =
               Repo.all(from p in Claper.Posts.Post, where: p.event_id == ^event.id)

      assert kept_id == kept.id

      # Blocking twice changes nothing
      assert {:ok, _} = Blocks.block(event, {:attendee, "phone-a"}, user)
      assert [_one] = Blocks.list_blocks(event)

      assert {:ok, _} = Blocks.unblock(event, block.id)
      refute Blocks.blocked?(event, {:attendee, "phone-a"})
      assert Blocks.list_blocks(event) == []
      assert {:error, :not_found} = Blocks.unblock(event, block.id)
    end

    test "blocks belong to one event", %{event: event, user: user} do
      other = event_fixture(%{user: user})
      {:ok, block} = Blocks.block(event, {:attendee, "phone-a"}, user)

      refute Blocks.blocked?(other, {:attendee, "phone-a"})
      assert {:error, :not_found} = Blocks.unblock(other, block.id)
      assert Blocks.blocked?(event, {:attendee, "phone-a"})
    end

    test "a signed-in person is blocked by their account", %{event: event, user: user} do
      other = Claper.AccountsFixtures.user_fixture()
      post_fixture(%{event: event, user: other, user_id: other.id, name: "Kim", body: "hi"})

      assert {:ok, %{name: "Kim"}} = Blocks.block(event, {:user, other.id}, user)
      assert Blocks.blocked?(event, {:user, other.id})
    end
  end

  describe "the room" do
    test "a blocked phone is sent away, and can join again once unblocked", %{
      event: event,
      user: user
    } do
      {:ok, view, _html} = phone(event, "phone-a")
      {:ok, block} = Blocks.block(event, {:attendee, "phone-a"}, user)

      flash = assert_redirect(view, "/")
      assert flash["error"] == "You can no longer take part in this event."
      assert {:error, {:redirect, %{to: "/"}}} = phone(event, "phone-a")

      {:ok, _} = Blocks.unblock(event, block.id)
      assert {:ok, _view, _html} = phone(event, "phone-a")
    end
  end

  describe "the manage screen" do
    test "blocking from a message: listed in Message settings, then unblocked", %{
      conn: conn,
      event: event
    } do
      post = attendee_post(event, "phone-a", "Dana", "Hello")
      {:ok, view, _html} = live(conn, ~p"/e/#{event.code}/manage")

      button = "#post-list button[phx-click=block][phx-value-attendee_identifier='phone-a']"
      assert has_element?(view, button <> "[aria-label='Block this person'][data-confirm]")
      view |> element(button) |> render_click()

      refute has_element?(view, "#post-list [data-post-bubble]", "Hello")
      assert has_element?(view, "#settings-pane-messages-blocked", "Dana")
      assert has_element?(view, "#settings-modal-pane-messages-blocked", "Dana")
      assert [%{metadata: %{"name" => "Dana", "code" => code}}] = logs("event.attendee_blocked")
      assert code == event.code
      assert [%{resource_type: "event"}] = logs("event.attendee_blocked")
      refute Claper.Posts.get_post_for_event(post.uuid, event.id, [])

      [block] = Blocks.list_blocks(event)

      view
      |> element("#settings-pane-messages-block-#{block.id} button", "Unblock")
      |> render_click()

      refute has_element?(view, "#settings-pane-messages-blocked")
      assert Blocks.list_blocks(event) == []
      assert [%{metadata: %{"name" => "Dana"}}] = logs("event.attendee_unblocked")
    end

    test "deleting a message asks first, then says so and is logged without its text", %{
      conn: conn,
      event: event
    } do
      post = attendee_post(event, "phone-a", "Dana", "Delete me")
      {:ok, view, _html} = live(conn, ~p"/e/#{event.code}/manage")

      delete = "#post-list button[phx-click=delete][phx-value-id='#{post.uuid}']"

      assert has_element?(
               view,
               delete <>
                 "[aria-label='Delete message'][data-confirm-title='Delete this message?']"
             )

      view |> element(delete) |> render_click()
      refute Claper.Posts.get_post_for_event(post.uuid, event.id, [])
      assert render(view) =~ "Message deleted"

      assert [%{metadata: metadata}] = logs("event.message_deleted")
      assert metadata["author"] == "Dana"
      refute inspect(metadata) =~ "Delete me"
    end

    test "staff replies are labelled Facilitator", %{conn: conn, event: event, user: user} do
      post = attendee_post(event, "phone-a", "Dana", "A question?")

      {:ok, _} =
        Claper.Posts.create_post_reply(event, post.uuid, {:user, user, nil}, "An answer")

      {:ok, view, _html} = live(conn, ~p"/e/#{event.code}/manage")
      assert render(view) =~ "Facilitator"
      refute render(view) =~ ">Host<"
    end

    test "on touch screens a reply opens its own delete with a long press", %{
      conn: conn,
      event: event,
      user: user
    } do
      post = attendee_post(event, "phone-a", "Dana", "A question?")

      {:ok, reply} =
        Claper.Posts.create_post_reply(event, post.uuid, {:user, user, nil}, "An answer")

      {:ok, view, _html} = live(conn, ~p"/e/#{event.code}/manage")
      row = "#post-list #reply-#{reply.uuid}"

      # The PostLongPress hook opens the menu named by the reply's own
      # data-open-menu, which shows only that reply's delete
      assert has_element?(view, row <> "[data-reply-press][data-open-menu*='reply-menu-open']")
      refute has_element?(view, row <> "[data-open-menu*='post-menu-open']")

      assert has_element?(
               view,
               row <>
                 " button.reply-actions[phx-click=delete-reply][aria-label='Delete reply']" <>
                 "[data-confirm-title='Delete this reply?']"
             )
    end
  end
end
