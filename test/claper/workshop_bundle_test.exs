defmodule Claper.WorkshopBundleTest do
  use Claper.DataCase, async: false

  alias Claper.WorkshopBundle
  import Claper.AccountsFixtures
  import Claper.EventsFixtures

  @minimal_pdf "%PDF-1.4\n1 0 obj << /Type /Catalog >> endobj\n%%EOF\n"
  @js_pdf "%PDF-1.4\n1 0 obj << /OpenAction << /S /JavaScript /JS (app.alert(1)) >> >> endobj\n%%EOF\n"

  defp write_zip(entries) do
    path = Path.join(System.tmp_dir!(), "wb_test_#{System.unique_integer([:positive])}.zip")
    {:ok, _} = :zip.create(String.to_charlist(path), entries)
    on_exit(fn -> File.rm(path) end)
    path
  end

  defp base_manifest(overrides \\ %{}) do
    Map.merge(
      %{
        "format" => "carceral-consultation-workshop-v1",
        "event" => %{"name" => "Security Test Workshop"},
        "polls" => [],
        "forms" => [],
        "embeds" => [],
        "quizzes" => [],
        "word_clouds" => [],
        "breakouts" => [],
        "materials" => []
      },
      overrides
    )
  end

  test "export_zip produces a signed, verified bundle that round-trips cleanly" do
    user = user_fixture()
    event = event_fixture(%{user_id: user.id, name: "Signed Roundtrip"})

    assert {:ok, filename, zip_bin} = WorkshopBundle.export_zip(user, event.uuid)
    assert String.ends_with?(filename, "-workshop.zip")

    path = Path.join(System.tmp_dir!(), "wb_rt_#{System.unique_integer([:positive])}.zip")
    File.write!(path, zip_bin)
    on_exit(fn -> File.rm(path) end)

    assert {:ok, imported, %{verified: true}} = WorkshopBundle.import_zip(user, path)
    assert imported.name == "Signed Roundtrip"
    assert imported.id != event.id
  end

  test "rejects disallowed files inside the zip before extraction" do
    user = user_fixture()

    path =
      write_zip([
        {~c"workshop.json", Jason.encode!(base_manifest())},
        {~c"payload.sh", "#!/bin/sh\nwhoami\n"}
      ])

    assert {:error, :invalid_zip_entry} = WorkshopBundle.import_zip(user, path)
  end

  test "rejects fake or non-PDF binary disguised as slides.pdf" do
    user = user_fixture()

    path =
      write_zip([
        {~c"workshop.json", Jason.encode!(base_manifest())},
        {~c"slides.pdf", "not actually a pdf"}
      ])

    assert {:error, :invalid_pdf} = WorkshopBundle.import_zip(user, path)
  end

  test "rejects PDF containing /JavaScript or /OpenAction" do
    user = user_fixture()

    path =
      write_zip([
        {~c"workshop.json", Jason.encode!(base_manifest())},
        {~c"slides.pdf", @js_pdf}
      ])

    assert {:error, :unsafe_pdf_content} = WorkshopBundle.import_zip(user, path)
  end

  test "rejects bundle when SHA-256 checksum does not match PDF content" do
    user = user_fixture()

    manifest =
      base_manifest(%{
        "checksums" => %{"slides.pdf" => String.duplicate("0", 64)}
      })

    path =
      write_zip([
        {~c"workshop.json", Jason.encode!(manifest)},
        {~c"slides.pdf", @minimal_pdf}
      ])

    assert {:error, :checksum_mismatch} = WorkshopBundle.import_zip(user, path)
  end

  test "rejects bundle with forged or tampered HMAC signature" do
    user = user_fixture()

    manifest =
      base_manifest(%{
        "signature" => String.duplicate("a", 64)
      })

    path =
      write_zip([
        {~c"workshop.json", Jason.encode!(manifest)}
      ])

    assert {:error, :invalid_signature} = WorkshopBundle.import_zip(user, path)
  end

  test "rejects manifest exceeding interaction count limits" do
    user = user_fixture()

    many_polls =
      for i <- 1..101 do
        %{"title" => "Poll #{i}", "options" => ["Yes", "No"]}
      end

    path =
      write_zip([
        {~c"workshop.json", Jason.encode!(base_manifest(%{"polls" => many_polls}))}
      ])

    assert {:error, :too_many_items} = WorkshopBundle.import_zip(user, path)
  end

  test "enforces REQUIRE_SIGNED_BUNDLES when enabled" do
    user = user_fixture()
    path = write_zip([{~c"workshop.json", Jason.encode!(base_manifest())}])

    System.put_env("REQUIRE_SIGNED_BUNDLES", "true")
    on_exit(fn -> System.delete_env("REQUIRE_SIGNED_BUNDLES") end)

    assert {:error, :unsigned_bundle} = WorkshopBundle.import_zip(user, path)
  end
end
