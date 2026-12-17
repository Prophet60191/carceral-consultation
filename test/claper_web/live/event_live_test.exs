defmodule ClaperWeb.EventLiveTest do
  use ClaperWeb.ConnCase

  import Phoenix.LiveViewTest
  import Ecto.Query, only: [from: 2]

  import Claper.{
    EventsFixtures,
    FormsFixtures,
    PollsFixtures,
    PresentationsFixtures,
    WordCloudsFixtures
  }

  @update_attrs %{name: "some updated name"}

  defp create_event(params) do
    presentation_file = presentation_file_fixture(%{user: params.user}, [:event])
    presentation_state_fixture(%{presentation_file: presentation_file})
    params |> Map.put(:presentation_file, presentation_file)
  end

  defp add_facilitator(index_live) do
    index_live
    |> element(~s(button[phx-click="add-leader"]))
    |> render_click()
  end

  defp mark_facilitator_for_removal(index_live, leader) do
    index_live
    |> element(~s|button[phx-click="remove-stored-leader"][phx-value-remove="#{leader.id}"]|)
    |> render_click()
  end

  describe "Index" do
    setup [:register_and_log_in_user, :create_event]

    test "lists all events", %{conn: conn, presentation_file: presentation_file} do
      {:ok, _index_live, html} = live(conn, ~p"/events")

      assert html =~ "events"
      assert html =~ presentation_file.event.name
    end

    test "each event's Open button goes straight to managing it (no menu)", %{
      conn: conn,
      presentation_file: presentation_file
    } do
      {:ok, index_live, html} = live(conn, ~p"/events")
      code = presentation_file.event.code

      assert has_element?(index_live, ~s(a.btn-primary[href="/e/#{code}/manage"]), "Open")
      refute html =~ "Open audience view"
      refute html =~ "join-menu"
    end

    test "updates event in listing", %{conn: conn, presentation_file: presentation_file} do
      {:ok, index_live, _html} = live(conn, ~p"/events/#{presentation_file.event.uuid}/edit")

      {:ok, conn} =
        index_live
        |> form("#event-form", event: @update_attrs)
        |> render_submit()
        |> follow_redirect(conn, ~p"/events")

      assert html_response(conn, 200) =~ "Updated successfully"
      assert html_response(conn, 200) =~ "some updated name"
    end

    test "editing an event cannot transfer ownership through forged form parameters", %{
      conn: conn,
      user: owner,
      presentation_file: presentation_file
    } do
      other_user = Claper.AccountsFixtures.confirmed_user_fixture()
      event = presentation_file.event
      {:ok, edit_live, _html} = live(conn, ~p"/events/#{event.uuid}/edit")

      {:ok, conn} =
        edit_live
        |> form("#event-form", event: @update_attrs)
        |> render_submit(%{"event" => %{"user_id" => to_string(other_user.id)}})
        |> follow_redirect(conn, ~p"/events")

      assert html_response(conn, 200) =~ "some updated name"
      updated = Claper.Events.get_user_event!(owner.id, event.uuid)
      assert updated.user_id == owner.id
      assert updated.name == "some updated name"

      assert {:ok, _view, _html} = live(conn, ~p"/events/#{event.uuid}/edit")
    end

    test "renders the redesigned create and edit states", %{
      conn: conn,
      presentation_file: presentation_file
    } do
      {:ok, edit_live, _html} = live(conn, ~p"/events/#{presentation_file.event.uuid}/edit")

      assert has_element?(edit_live, "#event-editor-title", "Edit event")
      assert has_element?(edit_live, "#presentation-heading", "Presentation")
      assert has_element?(edit_live, "#event-details-heading", "Event details")
      assert has_element?(edit_live, ~s(#date-picker input[type="datetime-local"]))

      assert has_element?(
               edit_live,
               ~s(#date-picker input[name="event[started_at]"][type="hidden"])
             )

      assert has_element?(edit_live, "#facilitators-section")
      assert has_element?(edit_live, "#event-danger-zone", "Delete event")
      assert has_element?(edit_live, ~s(button[form="event-form"]), "Save changes")

      {:ok, new_live, _html} = live(conn, ~p"/events/new")

      assert has_element?(new_live, "#event-editor-title", "Create event")
      assert has_element?(new_live, "#presentation-heading", "Presentation")
      assert has_element?(new_live, ~s(label[for]), "Choose file")
      refute has_element?(new_live, "#facilitators-section")
      refute has_element?(new_live, "#event-danger-zone")
      assert has_element?(new_live, ~s(button[form="event-form"]), "Create event")
    end

    test "uses the user's locale for the native date picker", %{user: user} do
      {:ok, %{locale: "fr"} = user} =
        Claper.Accounts.update_user_preferences(user, %{locale: "fr"})

      conn = build_conn() |> log_in_user(user)
      {:ok, new_live, _html} = live(conn, ~p"/events/new")

      assert has_element?(new_live, ~s(#date-picker input[type="datetime-local"][lang="fr"]))
    end

    test "tells after how many days without activity the event ends, when enabled", %{
      conn: conn,
      presentation_file: presentation_file
    } do
      events_config = Application.get_env(:claper, :events)
      on_exit(fn -> Application.put_env(:claper, :events, events_config) end)

      Application.put_env(:claper, :events, inactivity_days: 0)
      {:ok, new_live, _html} = live(conn, ~p"/events/new")
      refute has_element?(new_live, "#event-inactivity-notice")

      Application.put_env(:claper, :events, inactivity_days: 21)
      {:ok, new_live, _html} = live(conn, ~p"/events/new")
      assert has_element?(new_live, "#event-inactivity-notice", "21 days")

      {:ok, _} =
        Lti13.Resources.create_resource(%{
          title: "Course",
          resource_id: 1,
          registration_id: Lti13.RegistrationsFixtures.registration_fixture().id,
          event_id: presentation_file.event.id
        })

      {:ok, edit_live, _html} = live(conn, ~p"/events/#{presentation_file.event.uuid}/edit")
      refute has_element?(edit_live, "#event-inactivity-notice")
    end

    test "adds and removes an unsaved facilitator", %{
      conn: conn,
      presentation_file: presentation_file
    } do
      {:ok, index_live, _html} = live(conn, ~p"/events/#{presentation_file.event.uuid}/edit")

      assert has_element?(index_live, "#facilitators-empty-state")

      index_live
      |> element(~s(button[phx-click="add-leader"]))
      |> render_click()

      refute has_element?(index_live, "#facilitators-empty-state")

      assert has_element?(
               index_live,
               ~S|#facilitators-section input[type="email"]:not([readonly])|
             )

      index_live
      |> element(~s(button[phx-click="remove-leader"]))
      |> render_click()

      assert has_element?(index_live, "#facilitators-empty-state")
    end

    test "deletes a stored facilitator when saving a replacement", %{
      conn: conn,
      presentation_file: presentation_file
    } do
      leader = Claper.EventsFixtures.activity_leader_fixture(%{event: presentation_file.event})
      replacement_email = "replacement@example.com"

      {:ok, index_live, _html} = live(conn, ~p"/events/#{presentation_file.event.uuid}/edit")

      mark_facilitator_for_removal(index_live, leader)
      add_facilitator(index_live)

      index_live
      |> form("#event-form",
        event: %{"leaders" => %{"1" => %{"email" => replacement_email}}}
      )
      |> render_change()

      refute has_element?(
               index_live,
               ~s|#facilitators-section div[id^="facilitator-"]:not(.hidden) input[type="email"][value="#{leader.email}"]|
             )

      index_live
      |> form("#event-form")
      |> render_submit()

      updated_event =
        Claper.Events.get_event!(presentation_file.event.uuid, [:leaders])

      assert Enum.map(updated_event.leaders, & &1.email) == [replacement_email]
    end

    test "disables save when event details are invalid", %{
      conn: conn,
      presentation_file: presentation_file
    } do
      {:ok, index_live, _html} = live(conn, ~p"/events/#{presentation_file.event.uuid}/edit")

      index_live
      |> form("#event-form", event: %{name: ""})
      |> render_change()

      assert has_element?(index_live, ~s(button[form="event-form"][disabled]))
    end

    test "keeps the upload active and disables save while a presentation is starting", %{
      conn: conn
    } do
      {:ok, new_live, _html} = live(conn, ~p"/events/new")

      new_live
      |> form("#event-form", event: %{name: "New event"})
      |> render_change()

      upload =
        file_input(new_live, "#file-form", :presentation_file, [
          %{
            name: "slides.pdf",
            content: "%PDF-" <> String.duplicate("0", 95),
            type: "application/pdf"
          }
        ])

      assert render_upload(upload, "slides.pdf", 1) =~ "Uploading... 1%"
      assert has_element?(new_live, ~s(#file-form input[type="file"]))
      assert has_element?(new_live, ~s(button[form="event-form"][disabled]))

      assert render_upload(upload, "slides.pdf", 99) =~ "New presentation ready"
      assert has_element?(new_live, ~s|button[form="event-form"]:not([disabled])|)
    end

    test "does not create an event while a presentation upload is pending", %{conn: conn} do
      {:ok, new_live, _html} = live(conn, ~p"/events/new")
      event_count = Claper.Repo.aggregate(Claper.Events.Event, :count)

      new_live
      |> form("#event-form", event: %{name: "New event"})
      |> render_change()

      upload =
        file_input(new_live, "#file-form", :presentation_file, [
          %{name: "slides.pdf", content: "%PDF-1.4", type: "application/pdf"}
        ])

      assert {:ok, _metadata} = preflight_upload(upload)

      html =
        new_live
        |> form("#event-form", event: %{name: "New event"})
        |> render_submit()

      assert html =~ "Uploading... 0%"
      assert Claper.Repo.aggregate(Claper.Events.Event, :count) == event_count
    end

    test "deletes event in listing", %{conn: conn, presentation_file: presentation_file} do
      {:ok, index_live, _html} = live(conn, ~p"/events/#{presentation_file.event.uuid}/edit")

      index_live
      |> element(~s{a[phx-click="delete"][phx-value-id=#{presentation_file.event.uuid}]})
      |> render_click()

      # The form closes back to the list, without reloading the page, and
      # the deletion is confirmed with a toast.
      assert_patch(index_live, ~p"/events")
      assert render(index_live) =~ "Event deleted"
      refute has_element?(index_live, "#event-#{presentation_file.event.id}")
    end

    test "deleting and ending an event are written to the Audit Log", %{conn: conn, user: user} do
      ended = event_fixture(%{user: user, expired_at: nil, name: "Ended one"})
      deleted = event_fixture(%{user: user, expired_at: nil, name: "Deleted one"})
      for e <- [ended, deleted], do: presentation_file_fixture(%{event: e})

      {:ok, index_live, _html} = live(conn, ~p"/events")
      render_click(index_live, "terminate", %{"id" => ended.uuid})
      render_click(index_live, "delete", %{"id" => deleted.uuid})

      for {action, event} <- [{"event.ended", ended}, {"event.deleted", deleted}] do
        assert [log] =
                 Claper.Repo.all(
                   from l in Claper.Audit.Log,
                     where: l.action == ^action and l.user_id == ^user.id
                 )

        assert log.resource_type == "event" and log.resource_id == event.id
        assert log.metadata["event_name"] == event.name
        assert log.metadata["code"] == event.code
      end
    end

    test "deleting from the Done tab stays on the Done tab", %{conn: conn, user: user} do
      past = NaiveDateTime.add(NaiveDateTime.utc_now(), -3600) |> NaiveDateTime.truncate(:second)
      done = event_fixture(%{user: user, expired_at: past, name: "Old workshop"})
      kept = event_fixture(%{user: user, expired_at: past, name: "Older workshop"})
      # Every event has its slide-deck record, as the app's own form makes
      for e <- [done, kept], do: presentation_file_fixture(%{event: e})

      {:ok, index_live, _html} = live(conn, ~p"/events")
      index_live |> render_click("change-tab", %{"tab" => "expired"})

      render_click(index_live, "delete", %{"id" => done.uuid})

      assert render(index_live) =~ "Event deleted"
      # Still on Done: its other event is listed, the deleted one is gone
      assert render(index_live) =~ kept.name
      refute render(index_live) =~ ~s(id="event-#{done.id}")
      assert has_element?(index_live, ~s([phx-value-tab="expired"][aria-selected]))
    end

    test "renders the saved list view mode on first render", %{conn: conn} do
      conn = conn |> put_req_cookie("claper_event_view_mode", "list") |> get(~p"/events")

      assert html_response(conn, 200) =~ ~s(role="event-list" id="events")

      {:ok, index_live, _html} = live(conn)

      assert has_element?(index_live, ~s(#events[role="event-list"]))
    end

    test "falls back to grid view for an unknown saved view mode", %{conn: conn} do
      {:ok, index_live, _html} =
        conn |> put_req_cookie("claper_event_view_mode", "bogus") |> live(~p"/events")

      refute has_element?(index_live, ~s(#events[role="event-list"]))
    end
  end

  describe "Show" do
    setup [:register_and_log_in_user, :create_event]

    test "displays event", %{conn: conn, presentation_file: presentation_file} do
      {:ok, _show_live, html} =
        live(conn, ~p"/e/#{presentation_file.event.code}")

      assert html =~ "Be the first to ask a question or share a thought."
      assert html =~ presentation_file.event.name
    end

    test "shows a moderator reply received after the attendee connects", %{
      conn: conn,
      presentation_file: presentation_file,
      user: user
    } do
      post = Claper.PostsFixtures.post_fixture(%{event: presentation_file.event})
      {:ok, show_live, _html} = live(conn, ~p"/e/#{presentation_file.event.code}")

      {:ok, reply} =
        Claper.Posts.create_post_reply(
          presentation_file.event,
          post.uuid,
          {:user, user, nil},
          "Answered live"
        )

      assert has_element?(show_live, "#reply-#{reply.uuid}", "Answered live")
    end

    test "lets the original author reply and delete their reply", %{
      presentation_file: presentation_file
    } do
      participant = Claper.AccountsFixtures.confirmed_user_fixture()

      post =
        Claper.PostsFixtures.post_fixture(%{event: presentation_file.event, user: participant})

      conn = build_conn() |> log_in_user(participant)

      {:ok, show_live, _html} = live(conn, ~p"/e/#{presentation_file.event.code}")

      assert has_element?(
               show_live,
               ~s(button[data-reply-trigger][aria-controls="reply-form-#{post.uuid}"][phx-click*="show"])
             )

      assert has_element?(show_live, ~s(#reply-form-#{post.uuid}.hidden[phx-submit*="hide"]))
      assert has_element?(show_live, "#reply-input-#{post.uuid}")

      assert has_element?(
               show_live,
               ~s(#reply-form-#{post.uuid} button.btn-primary[type="submit"] svg)
             )

      assert has_element?(show_live, "#reply-form-#{post.uuid} button.btn-primary", "Reply")

      render_submit(show_live, "reply", %{
        "id" => post.uuid,
        "reply_body" => "A follow-up from the author"
      })

      [reply] = Claper.Posts.get_post!(post.uuid).replies
      assert reply.author_role == :attendee
      assert reply.user_id == participant.id
      assert has_element?(show_live, "#reply-#{reply.uuid}", "A follow-up from the author")

      show_live
      |> element(~s(#reply-#{reply.uuid} button[phx-click="delete-reply"]))
      |> render_click()

      assert Claper.Posts.get_post!(post.uuid).replies == []
      refute has_element?(show_live, "#reply-#{reply.uuid}")
    end

    test "rejects a forged reply from someone outside the conversation", %{
      presentation_file: presentation_file
    } do
      author = Claper.AccountsFixtures.confirmed_user_fixture()
      unrelated_participant = Claper.AccountsFixtures.confirmed_user_fixture()
      post = Claper.PostsFixtures.post_fixture(%{event: presentation_file.event, user: author})
      conn = build_conn() |> log_in_user(unrelated_participant)

      {:ok, show_live, _html} = live(conn, ~p"/e/#{presentation_file.event.code}")

      refute has_element?(show_live, "#reply-form-#{post.uuid}")

      html =
        render_submit(show_live, "reply", %{
          "id" => post.uuid,
          "reply_body" => "I should not be allowed to join"
        })

      assert html =~ "You cannot reply to this message"
      assert Claper.Posts.get_post!(post.uuid).replies == []
    end

    test "ignores a forged reply while messages are disabled", %{
      presentation_file: presentation_file
    } do
      participant = Claper.AccountsFixtures.confirmed_user_fixture()

      post =
        Claper.PostsFixtures.post_fixture(%{event: presentation_file.event, user: participant})

      state =
        Claper.Repo.get_by!(Claper.Presentations.PresentationState,
          presentation_file_id: presentation_file.id
        )

      {:ok, _state} =
        Claper.Presentations.update_presentation_state(state, %{chat_enabled: false})

      conn = build_conn() |> log_in_user(participant)

      {:ok, show_live, _html} = live(conn, ~p"/e/#{presentation_file.event.code}")

      render_submit(show_live, "reply", %{
        "id" => post.uuid,
        "reply_body" => "I should not bypass disabled messages"
      })

      assert Claper.Posts.get_post!(post.uuid).replies == []
    end
  end

  describe "Manage" do
    setup [:register_and_log_in_user, :create_event]

    test "Reorder lists this slide's interactions and saves a new order", %{
      conn: conn,
      presentation_file: presentation_file
    } do
      on = %{presentation_file_id: presentation_file.id, position: 0, enabled: false}
      first = Claper.PollsFixtures.poll_fixture(Map.put(on, :title, "First poll"))
      second = Claper.PollsFixtures.poll_fixture(Map.put(on, :title, "Second poll"))

      {:ok, manage_live, _html} = live(conn, ~p"/e/#{presentation_file.event.code}/manage")
      refute has_element?(manage_live, "#reorder-modal")

      manage_live |> element("#open-reorder") |> render_click()
      assert has_element?(manage_live, "#reorder-modal li:nth-child(1)", "First poll")

      # Cancel leaves the order alone.
      manage_live
      |> element("#reorder-poll-#{second.id} button[phx-value-dir=up]")
      |> render_click()

      assert has_element?(manage_live, "#reorder-modal li:nth-child(1)", "Second poll")
      manage_live |> element("#reorder-modal .modal-box button", "Cancel") |> render_click()
      refute has_element?(manage_live, "#reorder-modal")
      assert Claper.Polls.get_poll!(first.id).slide_order == nil

      # Save keeps it, and the list follows.
      manage_live |> element("#open-reorder") |> render_click()

      manage_live
      |> element("#reorder-poll-#{second.id} button[phx-value-dir=up]")
      |> render_click()

      manage_live |> element("#reorder-save") |> render_click()
      refute has_element?(manage_live, "#reorder-modal")
      assert Claper.Polls.get_poll!(second.id).slide_order == 0
      assert Claper.Polls.get_poll!(first.id).slide_order == 1

      html = manage_live |> element("#interaction-drag-list") |> render()
      [before, _] = String.split(html, "First poll", parts: 2)
      assert before =~ "Second poll"
    end

    test "Reorder is unavailable with fewer than two interactions", %{
      conn: conn,
      presentation_file: presentation_file
    } do
      {:ok, manage_live, _html} = live(conn, ~p"/e/#{presentation_file.event.code}/manage")
      assert manage_live |> element("#open-reorder") |> render() =~ "disabled"
      render_click(manage_live, "open-reorder", %{})
      refute has_element?(manage_live, "#reorder-modal")
    end

    test "Reorder keeps to its own slide when the live slide changes meanwhile", %{
      conn: conn,
      presentation_file: presentation_file
    } do
      on = %{presentation_file_id: presentation_file.id, enabled: false}
      first = poll_fixture(Map.merge(on, %{title: "First poll", position: 0}))
      second = poll_fixture(Map.merge(on, %{title: "Second poll", position: 0}))
      other = poll_fixture(Map.merge(on, %{title: "Other slide", position: 1}))

      {:ok, manage_live, _html} = live(conn, ~p"/e/#{presentation_file.event.code}/manage")
      manage_live |> element("#open-reorder") |> render_click()
      assert has_element?(manage_live, "#reorder-title", "Reorder slide 1")
      refute has_element?(manage_live, "#reorder-poll-#{other.id}")

      manage_live
      |> element("#reorder-poll-#{second.id} button[phx-value-dir=up]")
      |> render_click()

      render_click(manage_live, "jump-to-slide", %{"page" => "1"})
      assert has_element?(manage_live, "#reorder-title", "Reorder slide 1")
      manage_live |> element("#reorder-save") |> render_click()

      refute has_element?(manage_live, "#reorder-modal")
      assert Claper.Polls.get_poll!(second.id).slide_order == 0
      assert Claper.Polls.get_poll!(first.id).slide_order == 1
      assert Claper.Polls.get_poll!(other.id).slide_order == nil
    end

    test "dragging an interaction saves the slide's new order", %{
      conn: conn,
      presentation_file: presentation_file
    } do
      on = %{presentation_file_id: presentation_file.id, position: 0, enabled: false}
      first = Claper.PollsFixtures.poll_fixture(Map.put(on, :title, "First poll"))
      second = Claper.PollsFixtures.poll_fixture(Map.put(on, :title, "Second poll"))

      {:ok, manage_live, _html} = live(conn, ~p"/e/#{presentation_file.event.code}/manage")
      assert listed_before?(manage_live, "First poll", "Second poll")

      # What the InteractionList hook sends on drop
      render_hook(manage_live, "reorder-interactions", %{
        "position" => 0,
        "keys" => [
          %{"type" => "poll", "id" => second.id},
          %{"type" => "poll", "id" => first.id}
        ]
      })

      assert Claper.Polls.get_poll!(second.id).slide_order == 0
      assert Claper.Polls.get_poll!(first.id).slide_order == 1
      assert listed_before?(manage_live, "Second poll", "First poll")
    end

    test "a drop from an out-of-date list changes nothing", %{
      conn: conn,
      presentation_file: presentation_file
    } do
      on = %{presentation_file_id: presentation_file.id, position: 0, enabled: false}
      first = Claper.PollsFixtures.poll_fixture(Map.put(on, :title, "First poll"))
      second = Claper.PollsFixtures.poll_fixture(Map.put(on, :title, "Second poll"))

      {:ok, manage_live, _html} = live(conn, ~p"/e/#{presentation_file.event.code}/manage")

      render_hook(manage_live, "reorder-interactions", %{
        "position" => 0,
        "keys" => [%{"type" => "poll", "id" => second.id}]
      })

      assert Claper.Polls.get_poll!(first.id).slide_order == nil
      assert Claper.Polls.get_poll!(second.id).slide_order == nil
      assert listed_before?(manage_live, "First poll", "Second poll")
    end

    defp listed_before?(view, one, other) do
      html = view |> element("#interaction-drag-list") |> render()
      [before, _] = String.split(html, other, parts: 2)
      before =~ one
    end

    test "the header copies the attendees' link and the code, with one button style", %{
      conn: conn,
      presentation_file: presentation_file
    } do
      code = presentation_file.event.code
      {:ok, manage_live, _html} = live(conn, ~p"/e/#{code}/manage")

      url = manage_live |> element("header button#copy-event-url[phx-hook=CopyLink]") |> render()
      assert url =~ ~s(data-url="#{ClaperWeb.Endpoint.url()}/e/#{code}")
      assert url =~ "URL"

      code_button =
        manage_live |> element("header button#copy-event-code[phx-hook=CopyLink]") |> render()

      assert code_button =~ ~s(data-url="#{String.upcase(code)}")
      assert code_button =~ "##{String.upcase(code)}"
    end

    test "keeps interaction pagination reachable on short screens", %{
      conn: conn,
      presentation_file: presentation_file
    } do
      for index <- 1..7 do
        poll_fixture(%{
          presentation_file_id: presentation_file.id,
          title: "Poll #{index}"
        })
      end

      {:ok, manage_live, html} = live(conn, ~p"/e/#{presentation_file.event.code}/manage")
      document = Floki.parse_document!(html)

      interaction_pane_classes =
        document
        |> Floki.attribute("#interactions-pane", "class")
        |> List.first()
        |> String.split()

      interaction_list_classes =
        document
        |> Floki.attribute("#interaction-drag-list", "class")
        |> List.first()
        |> String.split()

      assert "lg:flex" in interaction_pane_classes
      assert "lg:min-h-0" in interaction_pane_classes
      assert "lg:overflow-hidden" in interaction_pane_classes
      assert "lg:flex-1" in interaction_list_classes
      assert "lg:overflow-y-auto" in interaction_list_classes
      assert has_element?(manage_live, ~s(#interaction-drag-list button[phx-click="next-page"]))

      manage_live
      |> element(~s(#interaction-drag-list button[phx-click="next-page"]))
      |> render_click()

      assert render(manage_live) =~ "2 / 2"
    end

    test "shows more interactions when the panel is taller", %{
      conn: conn,
      presentation_file: presentation_file
    } do
      for index <- 1..13 do
        poll_fixture(%{
          presentation_file_id: presentation_file.id,
          title: "Poll #{index}"
        })
      end

      {:ok, manage_live, _html} = live(conn, ~p"/e/#{presentation_file.event.code}/manage")

      assert manage_live
             |> render()
             |> Floki.parse_document!()
             |> Floki.find("[data-interaction-id]")
             |> length() == 6

      manage_live
      |> element("#interaction-drag-list")
      |> render_hook("interaction-list-resized", %{"height" => 900})

      html = render(manage_live)

      assert html
             |> Floki.parse_document!()
             |> Floki.find("[data-interaction-id]")
             |> length() == 10

      assert html =~ "1 / 2"
    end

    test "prompts to regenerate missing thumbnails and starts regeneration", %{
      conn: conn,
      presentation_file: presentation_file
    } do
      Oban.Testing.with_testing_mode(:manual, fn ->
        {:ok, manage_live, html} = live(conn, ~p"/e/#{presentation_file.event.code}/manage")

        assert html =~ "No thumbnails are available"
        assert html =~ "Regenerate thumbnails"

        manage_live
        |> element(~s{button[phx-click="regenerate-thumbnails"]})
        |> render_click()

        assert render(manage_live) =~ "Thumbnail regeneration started"
      end)
    end

    test "appends replies to the moderator's own post and lets the moderator delete one", %{
      conn: conn,
      presentation_file: presentation_file,
      user: user
    } do
      post = Claper.PostsFixtures.post_fixture(%{event: presentation_file.event, user: user})

      {:ok, manage_live, _html} = live(conn, ~p"/e/#{presentation_file.event.code}/manage")

      assert manage_live
             |> element(~s(input[name="reply_body"]))
             |> render() =~ "@keydown.stop"

      assert has_element?(
               manage_live,
               ~s(button[aria-label="Reply"][aria-controls="reply-form-#{post.uuid}"])
             )

      assert has_element?(
               manage_live,
               ~s(label[for="reply-input-#{post.uuid}"])
             )

      assert has_element?(
               manage_live,
               ~s(button.btn-primary[type="submit"] svg)
             )

      assert has_element?(manage_live, "button.btn-primary[type=submit]", "Reply")

      render_submit(manage_live, "reply", %{
        "id" => post.uuid,
        "reply_body" => "Thanks for the question!"
      })

      render_submit(manage_live, "reply", %{
        "id" => post.uuid,
        "reply_body" => "Here is one more detail"
      })

      [first_reply, second_reply] = Claper.Posts.get_post!(post.uuid).replies
      assert first_reply.body == "Thanks for the question!"
      assert first_reply.author_role == :host
      assert second_reply.body == "Here is one more detail"
      assert has_element?(manage_live, "#reply-#{first_reply.uuid}", "Thanks for the question!")
      assert has_element?(manage_live, "#reply-#{second_reply.uuid}", "Here is one more detail")

      manage_live
      |> element(~s(#reply-#{first_reply.uuid} button[phx-click="delete-reply"]))
      |> render_click()

      assert Enum.map(Claper.Posts.get_post!(post.uuid).replies, & &1.uuid) == [second_reply.uuid]
      refute has_element?(manage_live, "#reply-#{first_reply.uuid}")
    end

    test "flashes an error instead of silently dropping a blank reply", %{
      conn: conn,
      presentation_file: presentation_file
    } do
      post = Claper.PostsFixtures.post_fixture(%{event: presentation_file.event})

      {:ok, manage_live, _html} = live(conn, ~p"/e/#{presentation_file.event.code}/manage")

      render_submit(manage_live, "reply", %{"id" => post.uuid, "reply_body" => "   "})

      assert render(manage_live) =~ "A reply cannot be empty"
      assert Claper.Posts.get_post!(post.uuid).replies == []
    end

    test "does not add a replied unpinned post to the pinned list", %{
      conn: conn,
      presentation_file: presentation_file
    } do
      Claper.PostsFixtures.post_fixture(%{
        event: presentation_file.event,
        body: "Pinned message",
        pinned: true
      })

      post =
        Claper.PostsFixtures.post_fixture(%{
          event: presentation_file.event,
          body: "Unpinned message"
        })

      {:ok, manage_live, _html} = live(conn, ~p"/e/#{presentation_file.event.code}/manage")

      manage_live
      |> element(~s(button[phx-value-tab="pinned_posts"]))
      |> render_click()

      render_submit(manage_live, "reply", %{
        "id" => post.uuid,
        "reply_body" => "Reply to unpinned message"
      })

      refute has_element?(manage_live, "#pinned-post-list", "Reply to unpinned message")
    end

    test "rejects a reply to a post from another event", %{
      conn: conn,
      presentation_file: presentation_file,
      user: user
    } do
      other_presentation_file = presentation_file_fixture(%{user: user}, [:event])
      other_post = Claper.PostsFixtures.post_fixture(%{event: other_presentation_file.event})

      {:ok, manage_live, _html} = live(conn, ~p"/e/#{presentation_file.event.code}/manage")

      render_submit(manage_live, "reply", %{
        "id" => other_post.uuid,
        "reply_body" => "Reply to another event"
      })

      assert render(manage_live) =~ "Resource not found"
      assert Claper.Posts.get_post!(other_post.uuid).replies == []
    end
  end

  describe "Manage word clouds" do
    setup [:register_and_log_in_user, :create_event]

    test "creates a word cloud on the current slide, closed", %{
      conn: conn,
      presentation_file: presentation_file
    } do
      {:ok, manage_live, _html} =
        live(conn, ~p"/e/#{presentation_file.event.code}/manage/add/word_cloud")

      assert has_element?(manage_live, "#word-cloud-form")

      manage_live
      |> form("#word-cloud-form",
        word_cloud: %{
          title: "First thoughts",
          max_entries: "3",
          show_results: "false"
        }
      )
      |> render_submit()

      assert_redirect(manage_live, ~p"/e/#{presentation_file.event.code}/manage")

      assert [word_cloud] = Claper.WordClouds.list_word_clouds(presentation_file.id)
      assert word_cloud.title == "First thoughts"
      assert word_cloud.max_entries == 3
      refute word_cloud.show_results
      refute word_cloud.enabled
      assert word_cloud.position == 0
    end

    test "edits a word cloud", %{conn: conn, presentation_file: presentation_file} do
      word_cloud = word_cloud_fixture(%{presentation_file: presentation_file})

      {:ok, manage_live, _html} =
        live(
          conn,
          ~p"/e/#{presentation_file.event.code}/manage/edit/word_cloud/#{word_cloud.id}"
        )

      manage_live
      |> form("#word-cloud-form",
        word_cloud: %{title: "Renamed", show_results: "true"}
      )
      |> render_submit()

      edited = Claper.WordClouds.get_word_cloud!(word_cloud.id)
      assert edited.title == "Renamed"
      assert edited.show_results
    end

    test "sends to the list when the word cloud belongs to another event", %{
      conn: conn,
      presentation_file: presentation_file
    } do
      foreign = word_cloud_fixture()

      assert {:error, {:live_redirect, %{to: to}}} =
               live(
                 conn,
                 ~p"/e/#{presentation_file.event.code}/manage/edit/word_cloud/#{foreign.id}"
               )

      assert to == ~p"/e/#{presentation_file.event.code}/manage"
    end

    test "lists a word cloud and switches it on and off", %{
      conn: conn,
      presentation_file: presentation_file
    } do
      word_cloud =
        word_cloud_fixture(%{presentation_file: presentation_file, enabled: false, title: "Mood"})

      {:ok, manage_live, _html} = live(conn, ~p"/e/#{presentation_file.event.code}/manage")

      assert has_element?(
               manage_live,
               ~s([data-interaction-type="word_cloud"][data-interaction-id="#{word_cloud.id}"]),
               "Mood"
             )

      manage_live
      |> element(~s(input[phx-click="word-cloud-set-active"][phx-value-id="#{word_cloud.id}"]))
      |> render_click()

      assert Claper.WordClouds.get_word_cloud!(word_cloud.id).enabled

      manage_live
      |> element(~s(input[phx-click="word-cloud-set-inactive"][phx-value-id="#{word_cloud.id}"]))
      |> render_click()

      refute Claper.WordClouds.get_word_cloud!(word_cloud.id).enabled
    end

    test "moves a word cloud to another slide", %{
      conn: conn,
      presentation_file: presentation_file
    } do
      word_cloud = word_cloud_fixture(%{presentation_file: presentation_file})

      {:ok, manage_live, _html} = live(conn, ~p"/e/#{presentation_file.event.code}/manage")

      render_hook(manage_live, "move-interaction", %{
        "id" => word_cloud.id,
        "type" => "word_cloud",
        "to" => 4
      })

      moved = Claper.WordClouds.get_word_cloud!(word_cloud.id)
      assert moved.position == 4
      refute moved.enabled
    end

    test "previews the words and hides and unhides one", %{
      conn: conn,
      presentation_file: presentation_file
    } do
      event = presentation_file.event
      word_cloud = word_cloud_fixture(%{presentation_file: presentation_file})
      {:ok, _} = Claper.WordClouds.submit_entry(event.uuid, word_cloud, "a", "Elixir")
      {:ok, _} = Claper.WordClouds.submit_entry(event.uuid, word_cloud, "b", "Grumpfwort")

      {:ok, manage_live, _html} = live(conn, ~p"/e/#{event.code}/manage")

      hide_button =
        ~s(#settings-modal-content button[phx-click="hide-word"][phx-value-key="grumpfwort"])

      unhide_button =
        ~s(#settings-modal-content button[phx-click="unhide-word"][phx-value-key="grumpfwort"])

      assert has_element?(manage_live, hide_button, "Grumpfwort")

      manage_live |> element(hide_button) |> render_click()

      assert Claper.WordClouds.get_word_cloud!(word_cloud.id).hidden_words == ["grumpfwort"]
      refute has_element?(manage_live, hide_button)
      assert has_element?(manage_live, unhide_button)

      send(manage_live.pid, {:word_cloud_entry_added, word_cloud})
      refute has_element?(manage_live, hide_button)
      assert has_element?(manage_live, unhide_button)

      {:ok, _} = Claper.WordClouds.submit_entry(event.uuid, word_cloud, "c", "Erlang")
      assert has_element?(manage_live, ~s(#settings-modal-content button[phx-value-key="erlang"]))

      manage_live |> element(unhide_button) |> render_click()

      assert Claper.WordClouds.get_word_cloud!(word_cloud.id).hidden_words == []
      assert has_element?(manage_live, hide_button)
    end

    test "lets attendees see the cloud or not", %{
      conn: conn,
      presentation_file: presentation_file
    } do
      word_cloud = word_cloud_fixture(%{presentation_file: presentation_file})

      {:ok, manage_live, _html} = live(conn, ~p"/e/#{presentation_file.event.code}/manage")

      switch =
        "#settings-modal-content button[role=switch][phx-value-key=word_cloud_show_results]"

      render_hook(manage_live, "checked", %{"key" => "word_cloud_show_results", "value" => true})
      assert Claper.WordClouds.get_word_cloud!(word_cloud.id).show_results
      assert manage_live |> element(switch) |> render() =~ ~s(aria-checked="true")

      render_hook(manage_live, "checked", %{"key" => "word_cloud_show_results", "value" => false})
      refute Claper.WordClouds.get_word_cloud!(word_cloud.id).show_results
      assert manage_live |> element(switch) |> render() =~ ~s(aria-checked="false")

      # The label names what "on" means and never changes with the switch.
      assert manage_live |> element(switch) |> render() =~
               ~s(aria-label="Show word cloud on phones")
    end

    test "ignores a show-results toggle once no word cloud is current", %{
      conn: conn,
      presentation_file: presentation_file
    } do
      {:ok, manage_live, _html} = live(conn, ~p"/e/#{presentation_file.event.code}/manage")
      render_hook(manage_live, "checked", %{"key" => "word_cloud_show_results", "value" => false})

      assert Process.alive?(manage_live.pid)
    end

    test "keeps the slide, file and state of a word cloud when it is edited", %{
      conn: conn,
      presentation_file: presentation_file
    } do
      word_cloud =
        word_cloud_fixture(%{presentation_file: presentation_file, enabled: false, position: 0})

      other_presentation_file = presentation_file_fixture()

      {:ok, manage_live, _html} =
        live(
          conn,
          ~p"/e/#{presentation_file.event.code}/manage/edit/word_cloud/#{word_cloud.id}"
        )

      manage_live
      |> element("#word-cloud-form")
      |> render_submit(%{
        "word_cloud" => %{
          "title" => "Renamed",
          "position" => "7",
          "enabled" => "true",
          "presentation_file_id" => other_presentation_file.id
        }
      })

      edited = Claper.WordClouds.get_word_cloud!(word_cloud.id)
      assert edited.title == "Renamed"
      assert edited.position == 0
      refute edited.enabled
      assert edited.presentation_file_id == presentation_file.id
    end

    test "hides and unhides no word in a word cloud of another event", %{
      conn: conn,
      presentation_file: presentation_file
    } do
      foreign_presentation_file = presentation_file_fixture(%{}, [:event])
      foreign = word_cloud_fixture(%{presentation_file: foreign_presentation_file})
      word_cloud_entry_fixture(%{word_cloud: foreign, content: "kept"})
      word_cloud_entry_fixture(%{word_cloud: foreign, content: "added", attendee_identifier: "b"})

      {:ok, _} =
        Claper.WordClouds.hide_word(foreign_presentation_file.event.uuid, foreign, "kept")

      {:ok, manage_live, _html} = live(conn, ~p"/e/#{presentation_file.event.code}/manage")

      render_hook(manage_live, "hide-word", %{"id" => foreign.id, "key" => "added"})
      render_hook(manage_live, "unhide-word", %{"id" => foreign.id, "key" => "kept"})

      assert Claper.WordClouds.get_word_cloud!(foreign.id).hidden_words == ["kept"]
    end
  end

  describe "Presenter" do
    setup [:register_and_log_in_user]

    test "projects the enabled word cloud and follows new and hidden words", %{
      conn: conn,
      user: user
    } do
      presentation_file = presentation_file_fixture(%{user: user}, [:event])
      presentation_state_fixture(%{presentation_file: presentation_file})
      event = presentation_file.event

      word_cloud =
        word_cloud_fixture(%{
          presentation_file: presentation_file,
          title: "Mood",
          show_results: false
        })

      {:ok, _} = Claper.WordClouds.submit_entry(event.uuid, word_cloud, "a", "Elixir")

      {:ok, presenter_live, _html} = live(conn, ~p"/e/#{event.code}/presenter")
      cloud = element(presenter_live, "#word-cloud-#{word_cloud.id}-words")

      assert has_element?(presenter_live, "#word-cloud", "Mood")

      assert [%{"id" => "elixir", "name" => "Elixir", "count" => 1}] =
               cloud |> render() |> word_cloud_words()

      {:ok, _} = Claper.WordClouds.submit_entry(event.uuid, word_cloud, "b", "Grumpfwort")
      {:ok, _} = Claper.WordClouds.submit_entry(event.uuid, word_cloud, "c", "ELIXIR")

      assert [
               %{"id" => "elixir", "name" => "Elixir", "count" => 2},
               %{"id" => "grumpfwort", "name" => "Grumpfwort", "count" => 1}
             ] = cloud |> render() |> word_cloud_words()

      {:ok, _} = Claper.WordClouds.hide_word(event.uuid, word_cloud, "grumpfwort")
      refute render(presenter_live) =~ "Grumpfwort"

      send(presenter_live.pid, {:word_cloud_entry_added, word_cloud})
      assert cloud |> render() |> word_cloud_names() == ["Elixir"]

      send(presenter_live.pid, {:current_interaction, nil})
      refute has_element?(presenter_live, "#word-cloud")
    end

    test "keeps the projected word cloud when another cloud on the slide changes or goes", %{
      conn: conn,
      user: user
    } do
      presentation_file = presentation_file_fixture(%{user: user}, [:event])
      presentation_state_fixture(%{presentation_file: presentation_file})
      event = presentation_file.event

      word_cloud_fixture(%{presentation_file: presentation_file, title: "Mood"})

      other =
        word_cloud_fixture(%{
          presentation_file: presentation_file,
          title: "Other",
          enabled: false
        })

      {:ok, presenter_live, _html} = live(conn, ~p"/e/#{event.code}/presenter")

      {:ok, other} = Claper.WordClouds.update_word_cloud(event.uuid, other, %{title: "Renamed"})
      assert has_element?(presenter_live, "#word-cloud", "Mood")

      {:ok, _} = Claper.WordClouds.delete_word_cloud(event.uuid, other)
      assert has_element?(presenter_live, "#word-cloud", "Mood")
    end

    test "keeps a word hidden that was hidden while the cloud was being edited", %{
      conn: conn,
      user: user
    } do
      presentation_file = presentation_file_fixture(%{user: user}, [:event])
      presentation_state_fixture(%{presentation_file: presentation_file})
      event = presentation_file.event

      word_cloud = word_cloud_fixture(%{presentation_file: presentation_file, title: "Mood"})
      {:ok, _} = Claper.WordClouds.submit_entry(event.uuid, word_cloud, "a", "Elixir")
      {:ok, _} = Claper.WordClouds.submit_entry(event.uuid, word_cloud, "b", "Grumpfwort")

      {:ok, presenter_live, _html} = live(conn, ~p"/e/#{event.code}/presenter")

      {:ok, _} = Claper.WordClouds.hide_word(event.uuid, word_cloud, "grumpfwort")
      {:ok, _} = Claper.WordClouds.update_word_cloud(event.uuid, word_cloud, %{title: "Renamed"})

      assert has_element?(presenter_live, "#word-cloud", "Renamed")

      assert presenter_live
             |> element("#word-cloud-#{word_cloud.id}-words")
             |> render()
             |> word_cloud_names() == ["Elixir"]

      refute render(presenter_live) =~ "Grumpfwort"
    end

    test "shows the latest three replies under a message on the projected display", %{
      conn: conn,
      user: user
    } do
      presentation_file = presentation_file_fixture(%{user: user}, [:event])
      presentation_state_fixture(%{presentation_file: presentation_file, chat_visible: true})

      post =
        Claper.PostsFixtures.post_fixture(%{
          event: presentation_file.event,
          attendee_identifier: "phone-b"
        })

      {:ok, presenter_live, _html} =
        live(conn, ~p"/e/#{presentation_file.event.code}/presenter")

      reply = fn actor, body ->
        {:ok, _} = Claper.Posts.create_post_reply(presentation_file.event, post.uuid, actor, body)
      end

      # A staff reply is signed "Facilitator"; an attendee's carries their name.
      reply.({:user, user, nil}, "First answer")
      assert has_element?(presenter_live, "##{post.id}-post", "First answer")
      assert has_element?(presenter_live, "##{post.id}-post", "Facilitator")

      reply.({:attendee, post.attendee_identifier, "Dana"}, "Second answer")
      reply.({:user, user, nil}, "Third answer")
      reply.({:user, user, nil}, "Answered during the break")

      # One long thread cannot fill the screen: the latest three, and a count.
      html = presenter_live |> element("##{post.id}-post") |> render()
      refute html =~ "First answer"
      assert html =~ "Dana"
      assert html =~ "Answered during the break"
      assert html =~ "1 earlier reply"
    end
  end

  describe "Stats" do
    setup [:register_and_log_in_user, :create_event]

    test "hides interaction tabs that have no content", %{
      conn: conn,
      presentation_file: presentation_file
    } do
      {:ok, _stats_live, html} = live(conn, ~p"/events/#{presentation_file.event.uuid}/stats")

      refute html =~ ~s(phx-value-tab="messages")
      refute html =~ ~s(phx-value-tab="polls")
      refute html =~ ~s(phx-value-tab="forms")
      refute html =~ ~s(phx-value-tab="web_content")
      refute html =~ ~s(phx-value-tab="quizzes")
      refute html =~ ~s(phx-value-tab="transcriptions")
      refute html =~ ~s(phx-value-tab="word_clouds")
    end

    test "disabled historical custom embeds are safe in Web Content without being resaved", %{
      conn: conn,
      presentation_file: presentation_file
    } do
      unsafe_embeds =
        [
          ~s|<iframe src="java&#x09;script:parent.document.body.dataset.securityProbe=1"></iframe>|,
          "<iframe src='java\tscript:alert(1)'></iframe>",
          ~s|<iframe src="javascript:alert(1)" src="https://example.com"></iframe>|,
          ~s|<iframe srcdoc="<script>alert(1)</script>" onload="alert(1)"></iframe>|
        ]
        |> Enum.with_index()
        |> Enum.map(fn {content, index} ->
          # Bypass changesets to model malicious content stored before the fix.
          Claper.Repo.insert!(%Claper.Embeds.Embed{
            title: "Historical unsafe content #{index}",
            content: content,
            provider: "custom",
            presentation_file_id: presentation_file.id,
            enabled: false
          })
        end)

      safe_embed =
        Claper.EmbedsFixtures.embed_fixture(%{
          title: "Disabled legitimate content",
          presentation_file_id: presentation_file.id,
          content: ~s|<iframe src='https://example.com/embed?a=1&amp;b=2' height='450'></iframe>|,
          enabled: false
        })

      {:ok, stats_live, _html} = live(conn, ~p"/events/#{presentation_file.event.uuid}/stats")

      html =
        stats_live
        |> element(~s{button[phx-value-tab="web_content"]})
        |> render_click()

      for embed <- unsafe_embeds do
        assert has_element?(stats_live, "#embed-component-#{embed.id}")
        assert html =~ embed.title
        refute has_element?(stats_live, "#embed-component-#{embed.id} iframe")
        refute has_element?(stats_live, "#embed-component-#{embed.id} script")
        assert Claper.Embeds.get_embed!(embed.id).content == embed.content
      end

      assert html =~ safe_embed.title
      assert has_element?(stats_live, "#embed-component-#{safe_embed.id} iframe")

      assert html |> Floki.parse_fragment!() |> Floki.attribute("iframe", "src") ==
               ["https://example.com/embed?a=1&b=2"]
    end

    test "reports each word cloud with its counts and an export", %{
      conn: conn,
      presentation_file: presentation_file
    } do
      event = presentation_file.event
      word_cloud = word_cloud_fixture(%{presentation_file: presentation_file, title: "Mood"})
      {:ok, _} = Claper.WordClouds.submit_entry(event.uuid, word_cloud, "a", "Elixir")
      {:ok, _} = Claper.WordClouds.submit_entry(event.uuid, word_cloud, "b", "elixir")
      {:ok, _} = Claper.WordClouds.submit_entry(event.uuid, word_cloud, "c", "Grumpfwort")
      {:ok, _} = Claper.WordClouds.hide_word(event.uuid, word_cloud, "grumpfwort")

      {:ok, stats_live, _html} = live(conn, ~p"/events/#{event.uuid}/stats")

      html =
        stats_live
        |> element(~s{button[phx-value-tab="word_clouds"]})
        |> render_click()

      report = "#word-cloud-report-#{word_cloud.id}"

      assert has_element?(stats_live, report, "Mood")
      assert has_element?(stats_live, report, "3 attendees")

      assert [%{"id" => "elixir", "name" => "Elixir", "count" => 2}] =
               stats_live |> element(report) |> render() |> word_cloud_words()

      assert html =~ ~p"/export/word_clouds/#{word_cloud.id}"
      refute html =~ "Grumpfwort"
    end

    test "displays transcriptions in report", %{conn: conn, presentation_file: presentation_file} do
      {:ok, _transcription} =
        Claper.Transcriptions.create_transcription(%{
          presentation_file_id: presentation_file.id,
          language: "en",
          text: "Welcome to the event"
        })

      {:ok, stats_live, _html} = live(conn, ~p"/events/#{presentation_file.event.uuid}/stats")

      html =
        stats_live
        |> element(~s{button[phx-value-tab="transcriptions"]})
        |> render_click()

      assert html =~ "Transcriptions"
      assert html =~ "Welcome to the event"
      assert html =~ "UTC"
    end

    test "loads more transcriptions in report", %{
      conn: conn,
      presentation_file: presentation_file
    } do
      for index <- 1..26 do
        {:ok, _transcription} =
          Claper.Transcriptions.create_transcription(%{
            presentation_file_id: presentation_file.id,
            language: "en",
            text: "Transcript segment #{index}"
          })
      end

      {:ok, stats_live, _html} = live(conn, ~p"/events/#{presentation_file.event.uuid}/stats")

      html =
        stats_live
        |> element(~s{button[phx-value-tab="transcriptions"]})
        |> render_click()

      assert html =~ "Transcriptions"
      assert html =~ "Transcript segment 1"
      refute html =~ "Transcript segment 26"
      assert html =~ "Load more"

      html =
        stats_live
        |> element(~s{button[phx-click="load_more_transcriptions"]})
        |> render_click()

      assert html =~ "Transcript segment 1"
      assert html =~ "Transcript segment 26"
      refute html =~ "Load more"
    end

    test "displays emoji avatars for form submissions in report", %{
      conn: conn,
      presentation_file: presentation_file
    } do
      form = form_fixture(%{presentation_file_id: presentation_file.id})

      {:ok, _form_submit} =
        Claper.Forms.create_form_submit(%{
          form_id: form.id,
          attendee_identifier: "attendee-1",
          response: %{"Name" => "Ada"}
        })

      {:ok, stats_live, _html} = live(conn, ~p"/events/#{presentation_file.event.uuid}/stats")

      html =
        stats_live
        |> element(~s{button[phx-value-tab="forms"]})
        |> render_click()

      assert html =~ "Ada"
      assert html =~ "avatar avatar-placeholder"
    end
  end

  describe "Join" do
    test "renders the join page", %{conn: conn} do
      {:ok, join_live, html} = live(conn, ~p"/")

      assert html =~ "Join the event"
      assert html =~ "Enter the code shared by the presenter"
      # Removed from the join page at Jose's request (2026-11-13)
      refute html =~ "Are you a presenter?"
      refute html =~ "Start creating for free"
      refute html =~ "Turn your slides into conversations"

      assert has_element?(join_live, "#join-form")
      assert has_element?(join_live, "#join-code[placeholder='ABCD1234']")
    end

    test "is the landing page: the photo, with Join event and Log in (closed at /)", %{conn: conn} do
      {:ok, view, html} = live(conn, ~p"/")
      assert html =~ ~s(data-landing-initial="none")
      assert has_element?(view, ~s(button[data-landing-open="join"]), "Join event")
      assert has_element?(view, ~s(button[data-landing-open="login"]), "Log in")
      # Both forms are on the page, ready to open without reloading
      assert has_element?(view, ~s(form#login-form[action="/users/log_in"]))
    end

    test "/join opens with the Join panel; a submitted code goes to the event", %{conn: conn} do
      {:ok, _view, html} = live(conn, ~p"/join")
      assert html =~ ~s(data-landing-initial="join")

      {:ok, view, _} = live(conn, ~p"/")

      assert {:error, {:live_redirect, %{to: "/e/abcd12"}}} =
               view |> form("#join-form", event: %{code: " #ABCD12"}) |> render_submit()

      # Without LiveView (the login page's copy of the form)
      assert {:error, {:redirect, %{to: "/e/abcd12"}}} = live(conn, "/join?event[code]=ABCD12")
    end

    test "signed in: My events instead of Log in", %{conn: conn} do
      user = Claper.AccountsFixtures.user_fixture()
      {:ok, view, _} = live(log_in_user(conn, user), ~p"/")
      assert has_element?(view, ~s(a[href="/events"]), "My events")
      refute has_element?(view, ~s(button[data-landing-open="login"]))
    end

    test "ignores an integer event id in disconnected_from", %{conn: conn} do
      event = Claper.EventsFixtures.event_fixture()

      {:ok, _join_live, html} = live(conn, ~p"/?disconnected_from=#{event.id}")

      refute html =~ "Return to your last event"
      refute html =~ event.code
    end

    test "offers the event back from its UUID", %{conn: conn} do
      event = Claper.EventsFixtures.event_fixture()

      {:ok, join_live, _html} = live(conn, ~p"/?disconnected_from=#{event.uuid}")

      assert has_element?(join_live, ~s(a[href="/e/#{event.code}"]), event.name)
    end
  end
end
