defmodule Claper.DemoEvent do
  @moduledoc """
  Creates or refreshes the shared **Northstar Civic Lab — Demo Workshop**
  (`is_demo: true`), accessible to every signed-in facilitator and administrator
  so they can explore slides, intro pages, live activities, breakouts,
  handouts, and Presenter view hands-on.

  Uses a completely separate fictional brand (*Northstar Civic Lab*) and sets
  `show_brand: false` on the intro page so it never alters the site's global
  `Admin › Brand` settings.
  """

  import Ecto.Query

  alias Claper.{
    Accounts,
    Breakouts,
    Embeds,
    Events,
    Forms,
    Intro,
    Materials,
    Polls,
    Presentations,
    Quizzes,
    Repo,
    WordClouds
  }

  alias Claper.Events.Event
  alias Claper.Posts.{Post, PostReply}
  alias Claper.Tasks.Converter

  @demo_code "demo1"
  @demo_name "Northstar Civic Lab — Demo Workshop"

  @doc """
  Ensures an active shared demo event exists.

  Options:
    * `:owner` — `%Claper.Accounts.User{}` who owns the record (defaults to
      the first active administrator, or first active user)
    * `:reset` — when `true`, deletes any existing demo event and recreates it
      fresh (default `false`)
    * `:convert_slides` — whether to run Ghostscript/ImageMagick slide
      conversion synchronously (default `true`; set `false` in fast unit tests)
  """
  def ensure!(opts \\ []) do
    reset? = Keyword.get(opts, :reset, false)
    convert_slides? = Keyword.get(opts, :convert_slides, true)

    case existing_demo() do
      %Event{} = existing when not reset? ->
        {:ok, existing}

      %Event{} = existing ->
        Events.delete_event(existing)
        create_demo!(opts, convert_slides?)

      nil ->
        create_demo!(opts, convert_slides?)
    end
  end

  @doc "Returns the active demo event, if one exists."
  def existing_demo do
    from(e in Event,
      where: e.is_demo == true and is_nil(e.expired_at),
      order_by: [desc: e.id],
      limit: 1
    )
    |> Repo.one()
  end

  defp create_demo!(opts, convert_slides?) do
    owner = Keyword.get(opts, :owner) || default_owner!()

    # Keep the demo upcoming (7 days ahead) with started: false so facilitators
    # can experience the pre-start intro page and Start event / Back to intro.
    started_at =
      NaiveDateTime.utc_now()
      |> NaiveDateTime.truncate(:second)
      |> NaiveDateTime.add(7 * 86_400)

    code = pick_available_code()

    {:ok, event} =
      %Event{}
      |> Event.demo_changeset(%{
        name: @demo_name,
        code: code,
        user_id: owner.id,
        started_at: started_at,
        is_demo: true,
        take_home_slides: true,
        presentation_file: %{
          status: "done",
          length: 0
        }
      })
      |> Repo.insert()

    event = Repo.preload(event, [:presentation_file])
    pf = ensure_presentation_file!(event)
    ensure_presentation_state!(pf)

    # 1. Slides PDF
    pf = attach_slides!(owner, pf, convert_slides?)

    # 2. Branded Intro Page (Northstar Civic Lab, show_brand: false)
    build_intro_page!(event)

    # 3. Slide Interactions (slides 2–6 -> 0-indexed positions 1..5)
    build_slide_interactions!(owner, pf)

    # 4. Materials (Handout + Take-home PDFs)
    build_materials!(event)

    # 5. Sample Q&A messages, pinned item, and Facilitator reply
    build_sample_messages!(event, owner)

    Events.broadcast_user_events(owner.id, {:created, event})
    {:ok, Repo.preload(event, [:presentation_file, :materials], force: true)}
  end

  defp default_owner! do
    admin_query =
      from(u in Accounts.User,
        join: r in assoc(u, :role),
        where: r.name == "admin" and is_nil(u.deleted_at),
        order_by: [asc: u.id],
        limit: 1
      )

    Repo.one(admin_query) ||
      Repo.one(
        from(u in Accounts.User,
          where: is_nil(u.deleted_at),
          order_by: [asc: u.id],
          limit: 1
        )
      ) ||
      raise "No active user found to own the demo event"
  end

  defp pick_available_code do
    case Events.get_event_with_code(@demo_code) do
      nil ->
        @demo_code

      _ ->
        "demo" <>
          (:crypto.strong_rand_bytes(3)
           |> Base.encode32(case: :lower, padding: false)
           |> String.slice(0, 4))
    end
  end

  defp ensure_presentation_file!(%{presentation_file: %Presentations.PresentationFile{} = pf}),
    do: pf

  defp ensure_presentation_file!(event) do
    {:ok, pf} =
      Presentations.create_presentation_file(%{
        "event_id" => event.id,
        "status" => "done",
        "length" => 0
      })

    pf
  end

  defp ensure_presentation_state!(pf) do
    pf = Repo.preload(pf, :presentation_state)

    attrs = %{
      "presentation_file_id" => pf.id,
      "position" => 0,
      "started" => false,
      "chat_visible" => false,
      "poll_visible" => false,
      "join_screen_visible" => false,
      "chat_enabled" => true,
      "anonymous_chat_enabled" => true,
      "message_reaction_enabled" => true,
      "show_only_pinned" => false,
      "show_attendee_count" => true
    }

    case pf.presentation_state do
      nil ->
        {:ok, _} = Presentations.create_presentation_state(attrs)

      existing ->
        {:ok, _} =
          Presentations.update_presentation_state(
            existing,
            Map.delete(attrs, "presentation_file_id")
          )
    end
  end

  defp attach_slides!(owner, pf, convert_slides?) do
    pdf_path = asset_path("northstar-slides.pdf")

    if convert_slides? and File.regular?(pdf_path) do
      storage_dir = Application.get_env(:claper, :storage_dir)
      hash = "cc-demo-#{:erlang.phash2({pf.id, System.system_time(:millisecond)})}"
      dest_dir = Path.join([storage_dir, "uploads", hash])
      File.mkdir_p!(dest_dir)
      File.cp!(pdf_path, Path.join(dest_dir, "original.pdf"))
      Converter.convert(owner.id, "original.pdf", hash, "pdf", pf.id, false)
      Presentations.get_presentation_file!(pf.id)
    else
      {:ok, updated} =
        Presentations.update_presentation_file(pf, %{"status" => "done", "length" => 6})

      updated
    end
  end

  defp build_intro_page!(event) do
    from(p in Claper.Intro.Page, where: p.event_id == ^event.id) |> Repo.delete_all()

    banner_src =
      case asset_path("northstar-banner.png") do
        path ->
          if File.regular?(path) do
            {:ok, url} = Intro.store_image(path, ".png")
            url
          end
      end

    page =
      Repo.insert!(%Claper.Intro.Page{
        user_id: event.user_id,
        event_id: event.id,
        banner_src: banner_src,
        banner_alt: "Northstar Civic Lab — Community Dialogue and Consensus Demo banner",
        show_brand: false
      })

    add_intro_block!(page, "heading", %{
      "text" => "Welcome to the Northstar Civic Lab Demo"
    })

    add_intro_block!(page, "text", %{
      "body" =>
        "This sample workshop shows how an event looks from start to finish under a fictional organization brand.\n\nOpen Presenter view on a second screen, test Start event / Back to intro, explore every live activity on slides 2–6, or duplicate this event into your own account to customize freely."
    })

    add_intro_block!(page, "stat", %{
      "value" => "6",
      "label" => "Interactive slides ready to explore"
    })

    add_intro_block!(page, "stat", %{
      "value" => "7",
      "label" => "Activity types & PDF materials built in"
    })

    add_intro_block!(page, "agenda", %{
      "items" => [
        %{"time" => "00:00", "title" => "Intro page & warm-up interactions"},
        %{"time" => "00:10", "title" => "Live Poll, Word Cloud, and scored Quiz"},
        %{"time" => "00:25", "title" => "Two-packet Breakout Groups with volunteer note-takers"},
        %{"time" => "00:40", "title" => "Anonymous Form, Q&A moderation, and PDF Materials"}
      ]
    })

    add_intro_block!(page, "divider", %{})

    {:ok, _} =
      Intro.add_interaction(page, "poll", %{
        "title" => "Warm-up: How comfortable are you with live workshop tools?",
        "multiple" => false,
        "poll_opts" => [
          %{"content" => "First time trying them"},
          %{"content" => "Used polls once or twice"},
          %{"content" => "Comfortable running live sessions"},
          %{"content" => "Ready to run full breakouts & quizzes"}
        ]
      })

    {:ok, _} =
      Intro.add_interaction(page, "word_cloud", %{
        "title" => "In one word, what do you want to explore in this demo?",
        "max_entries" => 2
      })

    help_url =
      case ClaperWeb.Endpoint.url() do
        "http" <> _ = base -> base <> "/help"
        _ -> "https://join.carceralconsultation.com/help"
      end

    add_intro_block!(page, "link", %{
      "label" => "Open the Facilitator Help Guide",
      "url" => help_url
    })
  end

  defp add_intro_block!(page, kind, data) do
    position =
      Repo.one(
        from(b in Claper.Intro.Block, where: b.intro_page_id == ^page.id, select: count(b.id))
      )

    {:ok, block} =
      %Claper.Intro.Block{intro_page_id: page.id}
      |> Claper.Intro.Block.changeset(%{kind: kind, position: position, data: data})
      |> Repo.insert()

    block
  end

  defp build_slide_interactions!(owner, pf) do
    # Slide 2 (position 1): Poll
    {:ok, _} =
      Polls.create_poll(%{
        "presentation_file_id" => pf.id,
        "title" => "Which facilitation tool are you most excited to try today?",
        "position" => 1,
        "enabled" => false,
        "multiple" => true,
        "show_results" => true,
        "results_on_screen" => true,
        "poll_opts" => [
          %{"content" => "Live Polls & Word Clouds"},
          %{"content" => "Scored Quizzes"},
          %{"content" => "Small-Group Breakouts"},
          %{"content" => "In-Session Handouts & Take-Home PDFs"}
        ]
      })

    # Slide 3 (position 2): Word Cloud
    {:ok, _} =
      WordClouds.create_word_cloud(%{
        "presentation_file_id" => pf.id,
        "title" => "In one or two words, what makes a community workshop feel engaging?",
        "position" => 2,
        "enabled" => false,
        "max_entries" => 2,
        "show_results" => true,
        "results_on_screen" => true
      })

    # Slide 4 (position 3): 2-question Quiz
    {:ok, _} =
      Quizzes.create_quiz(%{
        "presentation_file_id" => pf.id,
        "title" => "Quick Facilitation Check",
        "position" => 3,
        "enabled" => false,
        "show_results" => false,
        "results_on_screen" => true,
        "allow_anonymous" => true,
        "quiz_questions" => [
          %{
            "content" => "Which shortcut toggles live results on Presenter view?",
            "type" => "qcm",
            "quiz_question_opts" => [
              %{"content" => "Z", "is_correct" => true},
              %{"content" => "Q", "is_correct" => false},
              %{"content" => "A", "is_correct" => false}
            ]
          },
          %{
            "content" => "When can participants download your presentation Slides PDF?",
            "type" => "qcm",
            "quiz_question_opts" => [
              %{"content" => "Before the event starts on the intro page", "is_correct" => false},
              %{
                "content" => "After the event ends on the Take-home page (when Slides is on)",
                "is_correct" => true
              },
              %{"content" => "Only by requesting it in chat", "is_correct" => false}
            ]
          }
        ]
      })

    # Slide 5 (position 4): Two-packet Breakout with different scenarios per group
    {:ok, breakout} =
      Breakouts.create_breakout(
        %{
          "title" => "Neighborhood Priorities Case Study",
          "material_mode" => "per_case",
          "group_sizing" => "max_size",
          "max_group_size" => 4,
          "duration_minutes" => 10
        },
        %{user_id: owner.id, presentation_file_id: pf.id, position: 4}
      )

    [packet_a] = breakout.packets
    {:ok, packet_b} = Breakouts.add_packet(breakout, %{})

    {:ok, _} =
      Breakouts.add_piece(packet_a, %{
        kind: "text",
        body:
          "Scenario A — Youth & Parks: Your neighborhood received a $75,000 community grant to revitalize an underused corner lot. Residents want evening lighting, shaded seating for elders, and a safe play area for youth. Discuss which two improvements deliver the highest impact first."
      })

    {:ok, _} =
      Breakouts.add_piece(
        packet_a,
        %{kind: "form", answer_scope: "group", visible_to_group: true},
        %{
          "title" => "Group Recommendation (Note-Taker)",
          "fields" => [
            %{"name" => "Top two priorities and why", "type" => "text", "required" => true},
            %{"name" => "One risk to plan around", "type" => "text", "required" => false}
          ]
        }
      )

    {:ok, _} =
      Breakouts.add_piece(
        packet_a,
        %{kind: "poll", answer_scope: "individual", visible_to_group: true},
        %{
          "title" => "Individual check: Which feature should break ground first?",
          "multiple" => false,
          "poll_opts" => [
            %{"content" => "Evening lighting & pathways"},
            %{"content" => "Shaded seating pavilion"},
            %{"content" => "Youth play & sports corner"}
          ]
        }
      )

    {:ok, _} =
      Breakouts.add_piece(packet_b, %{
        kind: "text",
        body:
          "Scenario B — Transit & Evening Safety: Evening bus riders report long waits at unlit stops along Main Avenue. The transit agency can fund one pilot this quarter: real-time arrival signs, sheltered benches with solar lighting, or extended shuttle frequency after 8 PM. Agree on your recommendation."
      })

    {:ok, _} =
      Breakouts.add_piece(
        packet_b,
        %{kind: "form", answer_scope: "group", visible_to_group: true},
        %{
          "title" => "Group Proposal (Note-Taker)",
          "fields" => [
            %{"name" => "Recommended pilot and rationale", "type" => "text", "required" => true},
            %{
              "name" => "How to measure success in 90 days",
              "type" => "text",
              "required" => false
            }
          ]
        }
      )

    {:ok, _} =
      Breakouts.add_piece(
        packet_b,
        %{kind: "poll", answer_scope: "individual", visible_to_group: true},
        %{
          "title" => "Individual check: Which transit pilot helps riders most right away?",
          "multiple" => false,
          "poll_opts" => [
            %{"content" => "Solar-lit sheltered benches"},
            %{"content" => "Real-time arrival displays"},
            %{"content" => "More frequent evening buses"}
          ]
        }
      )

    # Slide 6 (position 5): Feedback Form + Web Content embed
    {:ok, _} =
      Forms.create_form(%{
        "presentation_file_id" => pf.id,
        "title" => "Workshop Feedback & Takeaways",
        "position" => 5,
        "enabled" => false,
        "results_on_screen" => true,
        "fields" => [
          %{
            "name" => "One feature you plan to use in your next session",
            "type" => "text",
            "required" => true
          },
          %{
            "name" => "Questions or ideas for future workshops",
            "type" => "text",
            "required" => false
          }
        ]
      })

    {:ok, _} =
      Embeds.create_embed(%{
        "presentation_file_id" => pf.id,
        "title" => "Sample Map Embed (OpenStreetMap)",
        "provider" => "website",
        "position" => 5,
        "enabled" => false,
        "attendee_visibility" => true,
        "content" =>
          "https://www.openstreetmap.org/export/embed.html?bbox=-74.02,40.70,-73.97,40.75&layer=mapnik"
      })
  end

  defp build_materials!(event) do
    handout_path = asset_path("northstar-handout.pdf")
    takehome_path = asset_path("northstar-takehome.pdf")

    if File.regular?(handout_path) do
      {:ok, _} =
        Materials.create_material(
          event,
          %{
            kind: "handout",
            title: "Facilitator Demo Field Guide",
            original_name: "northstar-handout.pdf"
          },
          handout_path,
          also_take_home: true
        )
    end

    if File.regular?(takehome_path) do
      {:ok, _} =
        Materials.create_material(
          event,
          %{
            kind: "take_home",
            title: "Post-Workshop Action Checklist",
            original_name: "northstar-takehome.pdf"
          },
          takehome_path
        )
    end
  end

  defp build_sample_messages!(event, owner) do
    sample_posts = [
      %{
        body:
          "Welcome everyone! Feel free to test pinning, replying, or toggling Messages on the big screen (W).",
        name: "Alex (Sample)",
        attendee_identifier: "demo-attendee-1",
        position: 0,
        pinned: true,
        like_count: 4
      },
      %{
        body:
          "Can participants download handouts on their phones without leaving the live slides?",
        name: "Jordan (Sample)",
        attendee_identifier: "demo-attendee-2",
        position: 1,
        pinned: false,
        like_count: 3
      },
      %{
        body: "How does the volunteer note-taker work during a breakout group?",
        name: "Sam (Sample)",
        attendee_identifier: "demo-attendee-3",
        position: 4,
        pinned: false,
        like_count: 2
      }
    ]

    inserted =
      Enum.map(sample_posts, fn attrs ->
        %Post{event_id: event.id, uuid: Ecto.UUID.generate()}
        |> Post.changeset(attrs)
        |> Repo.insert!()
      end)

    # Add a sample Facilitator reply to the second post so replies are visible immediately
    case Enum.at(inserted, 1) do
      %Post{} = question ->
        %PostReply{post_id: question.id, user_id: owner.id, uuid: Ecto.UUID.generate()}
        |> PostReply.changeset(%{
          body:
            "Yes! Turning on any Handout in the Materials card shows a page icon at the bottom right of every phone.",
          author_role: :host,
          user_id: owner.id,
          post_id: question.id
        })
        |> Repo.insert!()

      _ ->
        :ok
    end
  end

  defp asset_path(filename) do
    Application.app_dir(:claper, Path.join(["priv", "demo", filename]))
  end
end
