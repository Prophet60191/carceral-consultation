defmodule Claper.HelpTest do
  use Claper.DataCase

  import Claper.AccountsFixtures

  alias Claper.Accounts
  alias Claper.Help
  alias Claper.Help.{Catalog, Markdown}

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

  describe "Markdown compiler" do
    test "parses frontmatter, renders escaped HTML, stamps unique heading slugs, and splits sections" do
      raw = """
      ---
      slug: sample
      title: Sample guide
      summary: A short answer.
      ---

      Opening paragraph with <script>alert(1)</script> and **bold** and `Shift+G`.

      ## First task

      Read [Other guide](/help/events-overview#how-do-i-create-a-new-event).

      1. Step one
      2. Step two

      ## First task

      > A callout note.
      """

      {meta, body} = Markdown.parse_frontmatter(raw)
      assert meta["slug"] == "sample"
      assert meta["title"] == "Sample guide"

      compiled = Markdown.compile(body)
      assert compiled.html =~ "&lt;script&gt;alert(1)&lt;/script&gt;"
      refute compiled.html =~ "<script>"
      assert compiled.html =~ "<strong>bold</strong>"
      assert compiled.html =~ ~s(<kbd class="help-kbd">Shift+G</kbd>)
      assert compiled.html =~ ~s(data-help-link="events-overview")
      assert compiled.html =~ ~s(data-help-section="how-do-i-create-a-new-event")

      assert [
               %{id: "first-task", heading: "First task", level: 2},
               %{id: "first-task-2", heading: "First task", level: 2}
             ] = compiled.outline

      # Opening + 2 heading sections
      assert length(compiled.sections) == 3
    end
  end

  describe "Catalog integrity" do
    test "loads all guides with sections and zero broken internal cross-links" do
      guides = Catalog.guides()
      assert length(guides) >= 30

      by_slug = Map.new(guides, &{&1.slug, &1})

      for guide <- guides do
        assert guide.outline != [], "Expected #{guide.slug} to have ## sections"
        assert guide.summary != "", "Expected #{guide.slug} to have a summary"

        # Check every internal /help/<slug> and /help/<slug>#<section> link
        for match <-
              Regex.scan(
                ~r/data-help-link="([^"]+)"(?:\s+data-help-section="([^"]+)")?/,
                guide.html
              ) do
          case match do
            [_, target_slug] ->
              assert Map.has_key?(by_slug, target_slug),
                     "Broken help link in #{guide.slug}: /help/#{target_slug}"

            [_, target_slug, target_section] ->
              target = Map.get(by_slug, target_slug)
              assert target, "Broken help link in #{guide.slug}: /help/#{target_slug}"

              heading_ids = Enum.map(target.outline, & &1.id)

              assert target_section in heading_ids,
                     "Broken section anchor in #{guide.slug}: /help/#{target_slug}##{target_section} (available: #{inspect(heading_ids)})"
          end
        end
      end
    end
  end

  describe "Role gating" do
    test "hides admin chapters, guides, and search results from facilitators" do
      facilitator = confirmed_user_fixture()
      admin = admin_user_fixture()

      fac_chapters = Help.book_for(facilitator) |> Enum.map(& &1.chapter.id)
      admin_chapters = Help.book_for(admin) |> Enum.map(& &1.chapter.id)

      refute "admin" in fac_chapters
      assert "admin" in admin_chapters

      assert Help.get_guide("events-overview", facilitator) != nil
      assert Help.get_guide("admin-users-and-invitations", facilitator) == nil
      assert Help.get_guide("admin-users-and-invitations", admin) != nil

      fac_hits = Help.search("invite administrator", facilitator)
      assert Enum.all?(fac_hits, &(&1.audience == :facilitator))

      admin_hits = Help.search("invite administrator", admin)
      assert Enum.any?(admin_hits, &(&1.guide_slug == "admin-users-and-invitations"))
    end
  end

  describe "Section-level search" do
    test "ranks current page chapter first with here: true" do
      user = confirmed_user_fixture()

      hits_on_breakouts = Help.search("library", user, area: "breakouts")
      assert [first | _] = hits_on_breakouts
      assert first.chapter_id == "breakouts"
      assert first.here == true

      hits_on_intros = Help.search("library", user, area: "intros")
      assert [first_intro | _] = hits_on_intros
      assert first_intro.chapter_id == "intros"
      assert first_intro.here == true
    end

    test "supports multi-word out-of-order queries, synonyms, and minor typos" do
      user = confirmed_user_fixture()

      # Multi-word out-of-order
      hits = Help.search("unblock participant", user)
      assert Enum.any?(hits, &(&1.guide_slug == "manage-blocking-attendees"))

      # Everyday synonym ("puck" -> CC Remote)
      puck_hits = Help.search("puck", user)
      assert [%{guide_slug: "presenter-remote"} | _] = puck_hits

      # Everyday synonym ("2fa" -> two-step sign-in)
      two_fa_hits = Help.search("2fa", user)
      assert Enum.any?(two_fa_hits, &(&1.guide_slug == "account-two-factor"))

      # Single-edit typo ("breakotu" -> breakout)
      typo_hits = Help.search("breakotu", user)
      assert Enum.any?(typo_hits, &(&1.chapter_id == "breakouts"))
    end

    test "returns matching section heading and anchor id" do
      user = confirmed_user_fixture()

      hits = Help.search("volunteer note-taker", user)
      hit = Enum.find(hits, &(&1.guide_slug == "breakouts-running-live"))
      assert hit != nil
      assert hit.section_id == "how-do-volunteer-note-takers-work"
      assert hit.section_heading =~ "note-taker"
    end
  end

  describe "Search miss tracking" do
    test "ignores short queries, records and increments misses, and dismisses cleanly" do
      assert {:ignored, :too_short} = Help.record_search_miss("ab", "manage")

      assert {:ok, miss1} = Help.record_search_miss("  Zoom Integration ", "manage")
      assert miss1.query == "zoom integration"
      assert miss1.count == 1
      assert miss1.area == "manage"

      assert {:ok, miss2} = Help.record_search_miss("zoom integration", "events")
      assert miss2.id == miss1.id
      assert miss2.count == 2
      assert miss2.area == "events"

      assert [%{id: id, count: 2}] = Help.list_search_misses()
      assert id == miss1.id

      assert {:ok, _} = Help.dismiss_search_miss(miss1.id)
      assert Help.list_search_misses() == []

      # Searching the same phrase again reopens it
      assert {:ok, miss3} = Help.record_search_miss("zoom integration", "help")
      assert miss3.count == 3
      assert is_nil(miss3.dismissed_at)
      assert length(Help.list_search_misses()) == 1
    end
  end
end
