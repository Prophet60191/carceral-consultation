defmodule Claper.WorkshopBundle do
  @moduledoc """
  Portable `.zip` export and import for complete Carceral Consultation workshops.

  A bundle contains:
    - `workshop.json` — event settings, intro page + blocks, all interactions
      (polls, forms, embeds, quizzes, word clouds, breakouts) with exact slide
      positions and display order, and materials metadata.
    - `slides.pdf` — original slide deck PDF (when present).
    - `materials/<idx>.pdf` — attached handout and take-home PDFs.

  Attendee responses, chat messages, and user accounts are intentionally excluded
  so bundles can be shared safely across facilitators and servers.
  """

  import Ecto.Query, warn: false

  alias Claper.{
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
    Tasks.Converter,
    WordClouds
  }

  @format_version "carceral-consultation-workshop-v1"
  @signature_domain "carceral-consultation-workshop-bundle-v1"
  @max_uncompressed_bytes 80_000_000
  @max_manifest_bytes 2_000_000
  @max_pdf_bytes 25_000_000
  @max_zip_entries 40
  @max_interactions_per_type 100
  @max_breakouts 30
  @max_materials 30
  @allowed_entry_regex ~r/^(workshop\.json|slides\.pdf|materials\/[0-9]{1,3}\.pdf)$/
  @dangerous_pdf_regex ~r/\/(JavaScript|JS|Launch|OpenAction|AA)\b/i

  ## Export

  def export_zip(user, event_uuid) do
    event =
      Events.get_user_event!(user.id, event_uuid,
        presentation_file: [
          presentation_state: [],
          polls: [:poll_opts],
          forms: [],
          embeds: [],
          quizzes: [quiz_questions: [:quiz_question_opts]],
          word_clouds: []
        ]
      )

    pf = event.presentation_file
    state = pf && pf.presentation_state

    # Locate original slides PDF if present
    slides_entry = find_slides_pdf(pf)

    # Collect materials across all kinds
    raw_materials =
      for kind <- Claper.Materials.Material.kinds(),
          mat <- Materials.list_materials(event, kind) do
        mat
      end

    {material_specs, material_entries} =
      raw_materials
      |> Enum.with_index()
      |> Enum.reduce({[], []}, fn {mat, idx}, {specs, entries} ->
        path = Materials.file_path(mat, event)

        if File.regular?(path) do
          zip_name = "materials/#{idx}.pdf"

          spec = %{
            "kind" => mat.kind,
            "title" => mat.title,
            "original_name" => mat.original_name,
            "enabled" => mat.enabled,
            "position" => mat.position,
            "file" => zip_name
          }

          {specs ++ [spec], entries ++ [{String.to_charlist(zip_name), File.read!(path)}]}
        else
          {specs, entries}
        end
      end)

    intro_spec =
      case Intro.get_event_page(event) do
        nil ->
          nil

        page ->
          page = Repo.preload(page, :blocks)

          %{
            "banner_src" => page.banner_src,
            "banner_alt" => page.banner_alt,
            "show_brand" => page.show_brand,
            "blocks" =>
              page.blocks
              |> Enum.sort_by(& &1.position)
              |> Enum.map(fn b ->
                %{
                  "position" => b.position,
                  "kind" => b.kind,
                  "data" => b.data || %{}
                }
              end)
          }
      end

    breakout_specs =
      if pf do
        Breakouts.list_breakouts(pf.id)
        |> Enum.map(fn b ->
          b = Repo.preload(b, packets: :pieces)

          %{
            "title" => b.title,
            "position" => b.position,
            "slide_order" => b.slide_order,
            "material_mode" => b.material_mode,
            "group_sizing" => b.group_sizing,
            "max_group_size" => b.max_group_size,
            "group_count" => b.group_count,
            "timer_minutes" => b.timer_minutes,
            "packets" =>
              Enum.map(b.packets || [], fn pkt ->
                %{
                  "label" => pkt.label,
                  "position" => pkt.position,
                  "pieces" =>
                    Enum.map(pkt.pieces || [], fn piece ->
                      %{
                        "kind" => piece.kind,
                        "position" => piece.position,
                        "body" => piece.body,
                        "answer_scope" => piece.answer_scope,
                        "visible_to_group" => piece.visible_to_group,
                        "content" => piece.content
                      }
                    end)
                }
              end)
          }
        end)
      else
        []
      end

    manifest = %{
      "format" => @format_version,
      "exported_at" => DateTime.utc_now() |> DateTime.to_iso8601(),
      "event" => %{
        "name" => event.name,
        "take_home_slides" => event.take_home_slides || false,
        "slide_order" => pf && pf.slide_order,
        "has_slides" => slides_entry != nil
      },
      "state" =>
        if state do
          %{
            "chat_visible" => state.chat_visible,
            "poll_visible" => state.poll_visible,
            "join_screen_visible" => state.join_screen_visible,
            "chat_enabled" => state.chat_enabled,
            "anonymous_chat_enabled" => state.anonymous_chat_enabled,
            "message_reaction_enabled" => state.message_reaction_enabled,
            "show_only_pinned" => state.show_only_pinned,
            "show_attendee_count" => state.show_attendee_count
          }
        else
          %{}
        end,
      "intro_page" => intro_spec,
      "polls" => export_polls(pf),
      "forms" => export_forms(pf),
      "embeds" => export_embeds(pf),
      "quizzes" => export_quizzes(pf),
      "word_clouds" => export_word_clouds(pf),
      "breakouts" => breakout_specs,
      "materials" => material_specs
    }

    binary_entries =
      if(slides_entry, do: [slides_entry], else: []) ++ material_entries

    checksums =
      Map.new(binary_entries, fn {name_charlist, bin} ->
        {to_string(name_charlist), sha256_hex(bin)}
      end)

    manifest =
      manifest
      |> Map.put("checksums", checksums)
      |> then(fn m -> Map.put(m, "signature", sign_manifest(m)) end)

    entries =
      [{~c"workshop.json", Jason.encode!(manifest, pretty: true)}] ++ binary_entries

    case :zip.create(~c"workshop.zip", entries, [:memory]) do
      {:ok, {_name, zip_binary}} ->
        slug =
          (event.name || "workshop")
          |> String.downcase()
          |> String.replace(~r/[^a-z0-9]+/, "-")
          |> String.trim("-")
          |> String.slice(0, 40)

        filename = "#{if slug == "", do: "workshop", else: slug}-workshop.zip"
        {:ok, filename, zip_binary}

      {:error, reason} ->
        {:error, reason}
    end
  end

  defp find_slides_pdf(%{hash: hash}) when is_binary(hash) and hash != "" do
    storage_dir = Application.get_env(:claper, :storage_dir)
    uploads = Path.join([storage_dir, "uploads", hash])

    candidates = [
      Path.join(uploads, "original.pdf"),
      Path.join(uploads, "original.PDF")
    ]

    path =
      Enum.find(candidates, &File.regular?/1) ||
        case File.ls(uploads) do
          {:ok, files} ->
            files
            |> Enum.find(&String.ends_with?(String.downcase(&1), ".pdf"))
            |> then(fn
              nil -> nil
              f -> Path.join(uploads, f)
            end)

          _ ->
            nil
        end

    if path && File.regular?(path) do
      {~c"slides.pdf", File.read!(path)}
    else
      nil
    end
  end

  defp find_slides_pdf(_), do: nil

  defp export_polls(nil), do: []

  defp export_polls(pf) do
    Enum.map(pf.polls || [], fn p ->
      %{
        "title" => p.title,
        "position" => p.position,
        "slide_order" => p.slide_order,
        "multiple" => p.multiple,
        "show_results" => p.show_results,
        "results_on_screen" => p.results_on_screen,
        "options" => Enum.map(p.poll_opts || [], &%{"content" => &1.content})
      }
    end)
  end

  defp export_forms(nil), do: []

  defp export_forms(pf) do
    Enum.map(pf.forms || [], fn f ->
      %{
        "title" => f.title,
        "position" => f.position,
        "slide_order" => f.slide_order,
        "results_on_screen" => f.results_on_screen,
        "fields" =>
          Enum.map(f.fields || [], fn field ->
            %{
              "name" => Map.get(field, :name) || Map.get(field, "name"),
              "type" => Map.get(field, :type) || Map.get(field, "type") || "text",
              "required" => Map.get(field, :required) || Map.get(field, "required") || false
            }
          end)
      }
    end)
  end

  defp export_embeds(nil), do: []

  defp export_embeds(pf) do
    Enum.map(pf.embeds || [], fn e ->
      %{
        "title" => e.title,
        "position" => e.position,
        "slide_order" => e.slide_order,
        "attendee_visibility" => e.attendee_visibility,
        "link" => e.link
      }
    end)
  end

  defp export_quizzes(nil), do: []

  defp export_quizzes(pf) do
    Enum.map(pf.quizzes || [], fn q ->
      %{
        "title" => q.title,
        "position" => q.position,
        "slide_order" => q.slide_order,
        "show_results" => q.show_results,
        "results_on_screen" => q.results_on_screen,
        "allow_anonymous" => q.allow_anonymous,
        "questions" =>
          Enum.map(q.quiz_questions || [], fn qq ->
            %{
              "content" => qq.content,
              "type" => qq.type || "qcm",
              "options" =>
                Enum.map(qq.quiz_question_opts || [], fn o ->
                  %{"content" => o.content, "is_correct" => o.is_correct}
                end)
            }
          end)
      }
    end)
  end

  defp export_word_clouds(nil), do: []

  defp export_word_clouds(pf) do
    Enum.map(pf.word_clouds || [], fn w ->
      %{
        "title" => w.title,
        "position" => w.position,
        "slide_order" => w.slide_order,
        "max_entries" => w.max_entries,
        "show_results" => w.show_results,
        "results_on_screen" => w.results_on_screen
      }
    end)
  end

  ## Import

  def import_zip(user, zip_path) do
    zip_charlist = String.to_charlist(zip_path)

    with :ok <- inspect_zip_table(zip_charlist),
         {:ok, raw_entries} <- :zip.unzip(zip_charlist, [:memory]),
         {:ok, file_map} <- validate_zip_entries(raw_entries),
         {:ok, manifest_json} <- fetch_entry(file_map, "workshop.json"),
         {:ok, manifest} <- decode_manifest(manifest_json),
         :ok <- validate_format(manifest),
         :ok <- validate_manifest_limits(manifest),
         :ok <- validate_all_pdfs(file_map),
         {:ok, verified?} <- verify_integrity(manifest, file_map),
         {:ok, event} <- do_import(user, manifest, file_map) do
      {:ok, event, %{verified: verified?}}
    else
      {:error, reason} -> {:error, reason}
    end
  end

  defp inspect_zip_table(zip_charlist) do
    case :zip.table(zip_charlist) do
      {:ok, entries} ->
        file_entries = Enum.filter(entries, &(elem(&1, 0) == :zip_file))

        if length(file_entries) > @max_zip_entries do
          {:error, :too_many_entries}
        else
          Enum.reduce_while(file_entries, {:ok, 0}, fn {:zip_file, name_charlist, info, _, _, _},
                                                       {:ok, total} ->
            name = to_string(name_charlist)
            size = elem(info, 1)
            new_total = total + size

            cond do
              not Regex.match?(@allowed_entry_regex, name) ->
                {:halt, {:error, :invalid_zip_entry}}

              name == "workshop.json" and size > @max_manifest_bytes ->
                {:halt, {:error, :manifest_too_large}}

              String.ends_with?(name, ".pdf") and size > @max_pdf_bytes ->
                {:halt, {:error, :pdf_too_large}}

              new_total > @max_uncompressed_bytes ->
                {:halt, {:error, :bundle_too_large}}

              true ->
                {:cont, {:ok, new_total}}
            end
          end)
          |> case do
            {:ok, _} -> :ok
            err -> err
          end
        end

      {:error, _} ->
        {:error, :invalid_zip}
    end
  end

  defp validate_zip_entries(entries) do
    if length(entries) > @max_zip_entries do
      {:error, :too_many_entries}
    else
      Enum.reduce_while(entries, {:ok, {%{}, 0}}, fn {name_charlist, bin}, {:ok, {acc, total}} ->
        name = to_string(name_charlist)
        size = byte_size(bin)
        new_total = total + size

        cond do
          String.starts_with?(name, "/") or String.contains?(name, "..") or
              not Regex.match?(@allowed_entry_regex, name) ->
            {:halt, {:error, :invalid_zip_entry}}

          name == "workshop.json" and size > @max_manifest_bytes ->
            {:halt, {:error, :manifest_too_large}}

          String.ends_with?(name, ".pdf") and size > @max_pdf_bytes ->
            {:halt, {:error, :pdf_too_large}}

          new_total > @max_uncompressed_bytes ->
            {:halt, {:error, :bundle_too_large}}

          true ->
            {:cont, {:ok, {Map.put(acc, name, bin), new_total}}}
        end
      end)
      |> case do
        {:ok, {map, _total}} -> {:ok, map}
        err -> err
      end
    end
  end

  defp decode_manifest(json) do
    case Jason.decode(json) do
      {:ok, map} when is_map(map) -> {:ok, map}
      _ -> {:error, :invalid_manifest}
    end
  end

  defp validate_manifest_limits(manifest) do
    checks = [
      {manifest["polls"], @max_interactions_per_type},
      {manifest["forms"], @max_interactions_per_type},
      {manifest["embeds"], @max_interactions_per_type},
      {manifest["quizzes"], @max_interactions_per_type},
      {manifest["word_clouds"], @max_interactions_per_type},
      {manifest["breakouts"], @max_breakouts},
      {manifest["materials"], @max_materials}
    ]

    if Enum.all?(checks, fn {list, max} ->
         is_nil(list) or (is_list(list) and length(list) <= max)
       end) do
      :ok
    else
      {:error, :too_many_items}
    end
  end

  defp validate_all_pdfs(file_map) do
    file_map
    |> Enum.filter(fn {name, _} -> String.ends_with?(name, ".pdf") end)
    |> Enum.reduce_while(:ok, fn {_name, bin}, :ok ->
      case validate_pdf_binary(bin) do
        :ok -> {:cont, :ok}
        err -> {:halt, err}
      end
    end)
  end

  defp validate_pdf_binary(bin) when is_binary(bin) do
    cond do
      byte_size(bin) == 0 or byte_size(bin) > @max_pdf_bytes ->
        {:error, :invalid_pdf}

      not String.starts_with?(bin, "%PDF-") ->
        {:error, :invalid_pdf}

      not String.contains?(bin, "%%EOF") ->
        {:error, :invalid_pdf}

      Regex.match?(@dangerous_pdf_regex, bin) ->
        {:error, :unsafe_pdf_content}

      true ->
        :ok
    end
  end

  defp verify_integrity(manifest, file_map) do
    with :ok <- verify_checksums(manifest["checksums"], file_map) do
      verify_signature(manifest)
    end
  end

  defp verify_checksums(nil, _file_map), do: :ok

  defp verify_checksums(checksums, file_map) when is_map(checksums) do
    pdf_files =
      file_map
      |> Enum.filter(fn {name, _} -> String.ends_with?(name, ".pdf") end)

    all_match? =
      Enum.all?(pdf_files, fn {name, bin} ->
        case Map.get(checksums, name) do
          expected when is_binary(expected) ->
            Plug.Crypto.secure_compare(sha256_hex(bin), String.downcase(expected))

          _ ->
            false
        end
      end)

    if all_match?, do: :ok, else: {:error, :checksum_mismatch}
  end

  defp verify_checksums(_, _), do: {:error, :checksum_mismatch}

  defp verify_signature(%{"signature" => sig} = manifest) when is_binary(sig) and sig != "" do
    expected = sign_manifest(Map.delete(manifest, "signature"))

    if Plug.Crypto.secure_compare(expected, String.downcase(sig)) do
      {:ok, true}
    else
      {:error, :invalid_signature}
    end
  end

  defp verify_signature(_) do
    if require_signed_bundles?() do
      {:error, :unsigned_bundle}
    else
      {:ok, false}
    end
  end

  defp require_signed_bundles? do
    System.get_env("REQUIRE_SIGNED_BUNDLES") in ["true", "1", "yes"]
  end

  defp sha256_hex(bin) do
    :crypto.hash(:sha256, bin) |> Base.encode16(case: :lower)
  end

  defp sign_manifest(manifest) do
    payload = manifest |> Map.delete("signature") |> canonical_json()
    :crypto.mac(:hmac, :sha256, signing_key(), payload) |> Base.encode16(case: :lower)
  end

  defp signing_key do
    secret =
      Application.get_env(:claper, ClaperWeb.Endpoint)[:secret_key_base] ||
        System.get_env("SECRET_KEY_BASE") ||
        "fallback-dev-key"

    :crypto.hash(:sha256, @signature_domain <> ":" <> secret)
  end

  defp canonical_json(value) when is_map(value) do
    pairs =
      value
      |> Enum.map(fn {k, v} -> {to_string(k), v} end)
      |> Enum.sort_by(&elem(&1, 0))
      |> Enum.map(fn {k, v} -> Jason.encode!(k) <> ":" <> canonical_json(v) end)

    "{" <> Enum.join(pairs, ",") <> "}"
  end

  defp canonical_json(value) when is_list(value) do
    "[" <> Enum.map_join(value, ",", &canonical_json/1) <> "]"
  end

  defp canonical_json(value), do: Jason.encode!(value)

  defp fetch_entry(file_map, key) do
    case Map.fetch(file_map, key) do
      {:ok, bin} -> {:ok, bin}
      :error -> {:error, {:missing_entry, key}}
    end
  end

  defp validate_format(%{"format" => @format_version}), do: :ok
  defp validate_format(_), do: {:error, :unsupported_bundle_format}

  defp do_import(user, manifest, file_map) do
    ev = manifest["event"] || %{}

    name =
      (ev["name"] || "Imported Workshop") |> to_string() |> String.trim() |> String.slice(0, 50)

    now = NaiveDateTime.utc_now() |> NaiveDateTime.truncate(:second)
    code = unique_code()

    attrs = %{
      "name" => name,
      "code" => code,
      "user_id" => user.id,
      "started_at" => now,
      "presentation_file" => %{"status" => "done", "length" => 0}
    }

    with {:ok, event} <- Events.create_event(attrs) do
      event = Repo.preload(event, [:presentation_file])
      pf = ensure_pf(event)
      ensure_state(pf, manifest["state"] || %{})

      if is_boolean(ev["take_home_slides"]) do
        event
        |> Ecto.Changeset.change(take_home_slides: ev["take_home_slides"])
        |> Repo.update!()
      end

      # 1. Slides PDF
      pf =
        case Map.get(file_map, "slides.pdf") do
          bin when is_binary(bin) and byte_size(bin) > 0 ->
            storage_dir = Application.get_env(:claper, :storage_dir)
            hash = "cc-imp-#{:erlang.phash2({pf.id, System.system_time(:millisecond)})}"
            dest_dir = Path.join([storage_dir, "uploads", hash])
            File.mkdir_p!(dest_dir)
            File.write!(Path.join(dest_dir, "original.pdf"), bin)
            Converter.convert(user.id, "original.pdf", hash, "pdf", pf.id, false)
            pf = Presentations.get_presentation_file!(pf.id)

            if is_list(ev["slide_order"]) and length(ev["slide_order"]) == pf.length do
              pf
              |> Ecto.Changeset.change(slide_order: ev["slide_order"])
              |> Repo.update!()
            else
              pf
            end

          _ ->
            pf
        end

      # 2. Intro page
      import_intro_page(event, manifest["intro_page"])

      # 3. Interactions
      import_polls(pf, manifest["polls"] || [])
      import_forms(pf, manifest["forms"] || [])
      import_embeds(pf, manifest["embeds"] || [])
      import_quizzes(pf, manifest["quizzes"] || [])
      import_word_clouds(pf, manifest["word_clouds"] || [])
      import_breakouts(user, pf, manifest["breakouts"] || [])

      # 4. Materials
      import_materials(event, manifest["materials"] || [], file_map)

      Events.broadcast_user_events(user.id, {:created, event})
      {:ok, event}
    end
  end

  defp unique_code do
    code =
      :crypto.strong_rand_bytes(5)
      |> Base.encode32(case: :lower, padding: false)
      |> String.slice(0, 7)

    case Events.get_event_with_code(code) do
      nil -> code
      _ -> unique_code()
    end
  end

  defp ensure_pf(%{presentation_file: %Presentations.PresentationFile{} = pf}), do: pf

  defp ensure_pf(event) do
    {:ok, pf} =
      Presentations.create_presentation_file(%{
        "event_id" => event.id,
        "status" => "done",
        "length" => 0
      })

    pf
  end

  defp ensure_state(pf, state_spec) do
    pf = Repo.preload(pf, :presentation_state)

    attrs =
      %{
        "presentation_file_id" => pf.id,
        "position" => 0
      }
      |> maybe_put("chat_visible", state_spec["chat_visible"])
      |> maybe_put("poll_visible", state_spec["poll_visible"])
      |> maybe_put("join_screen_visible", state_spec["join_screen_visible"])
      |> maybe_put("chat_enabled", state_spec["chat_enabled"])
      |> maybe_put("anonymous_chat_enabled", state_spec["anonymous_chat_enabled"])
      |> maybe_put("message_reaction_enabled", state_spec["message_reaction_enabled"])
      |> maybe_put("show_only_pinned", state_spec["show_only_pinned"])
      |> maybe_put("show_attendee_count", state_spec["show_attendee_count"])

    case pf.presentation_state do
      nil ->
        Presentations.create_presentation_state(attrs)

      existing ->
        Presentations.update_presentation_state(
          existing,
          Map.delete(attrs, "presentation_file_id")
        )
    end
  end

  defp maybe_put(map, _k, nil), do: map
  defp maybe_put(map, k, v), do: Map.put(map, k, v)

  defp import_intro_page(_event, nil), do: :ok

  defp import_intro_page(event, spec) when is_map(spec) do
    from(p in Claper.Intro.Page, where: p.event_id == ^event.id) |> Repo.delete_all()

    page =
      Repo.insert!(%Claper.Intro.Page{
        user_id: event.user_id,
        event_id: event.id,
        banner_src: spec["banner_src"],
        banner_alt: spec["banner_alt"],
        show_brand: Map.get(spec, "show_brand", true)
      })

    for b <- spec["blocks"] || [] do
      Repo.insert!(%Claper.Intro.Block{
        intro_page_id: page.id,
        position: b["position"] || 0,
        kind: b["kind"],
        data: b["data"] || %{}
      })
    end

    :ok
  end

  defp import_polls(pf, polls) do
    for p <- polls do
      opts = Enum.map(p["options"] || [], &%{"content" => &1["content"]})

      attrs = %{
        "presentation_file_id" => pf.id,
        "title" => p["title"],
        "position" => p["position"] || 0,
        "enabled" => false,
        "multiple" => Map.get(p, "multiple", false),
        "show_results" => Map.get(p, "show_results", true),
        "results_on_screen" => Map.get(p, "results_on_screen", true),
        "poll_opts" => opts
      }

      case Polls.create_poll(attrs) do
        {:ok, created} -> set_slide_order(created, p["slide_order"])
        _ -> :ok
      end
    end
  end

  defp import_forms(pf, forms) do
    for f <- forms do
      fields =
        Enum.map(f["fields"] || [], fn field ->
          %{
            "name" => field["name"],
            "type" => field["type"] || "text",
            "required" => Map.get(field, "required", false)
          }
        end)

      attrs = %{
        "presentation_file_id" => pf.id,
        "title" => f["title"],
        "position" => f["position"] || 0,
        "enabled" => false,
        "results_on_screen" => Map.get(f, "results_on_screen", false),
        "fields" => fields
      }

      case Forms.create_form(attrs) do
        {:ok, created} -> set_slide_order(created, f["slide_order"])
        _ -> :ok
      end
    end
  end

  defp import_embeds(pf, embeds) do
    for e <- embeds, safe_embed_url?(e["link"]) do
      attrs = %{
        "presentation_file_id" => pf.id,
        "title" => e["title"],
        "position" => e["position"] || 0,
        "enabled" => false,
        "attendee_visibility" => Map.get(e, "attendee_visibility", true),
        "link" => e["link"]
      }

      case Embeds.create_embed(attrs) do
        {:ok, created} -> set_slide_order(created, e["slide_order"])
        _ -> :ok
      end
    end
  end

  defp safe_embed_url?(url) when is_binary(url) do
    case URI.parse(String.trim(url)) do
      %URI{scheme: scheme, host: host}
      when scheme in ["http", "https"] and is_binary(host) and host != "" ->
        not private_or_local_host?(host)

      _ ->
        false
    end
  end

  defp safe_embed_url?(_), do: false

  defp private_or_local_host?(host) do
    down = String.downcase(host)

    cond do
      down in ["localhost", "0.0.0.0"] or String.ends_with?(down, ".local") or
          String.ends_with?(down, ".internal") ->
        true

      true ->
        case :inet.parse_address(String.to_charlist(down)) do
          {:ok, {127, _, _, _}} -> true
          {:ok, {10, _, _, _}} -> true
          {:ok, {192, 168, _, _}} -> true
          {:ok, {169, 254, _, _}} -> true
          {:ok, {172, b, _, _}} when b >= 16 and b <= 31 -> true
          {:ok, {0, 0, 0, 0, 0, 0, 0, 1}} -> true
          {:ok, {a, _, _, _, _, _, _, _}} when a >= 0xFC00 and a <= 0xFDFF -> true
          {:ok, {a, _, _, _, _, _, _, _}} when a >= 0xFE80 and a <= 0xFEBF -> true
          _ -> false
        end
    end
  end

  defp import_quizzes(pf, quizzes) do
    for q <- quizzes do
      questions =
        Enum.map(q["questions"] || [], fn qq ->
          %{
            "content" => qq["content"],
            "type" => qq["type"] || "qcm",
            "quiz_question_opts" =>
              Enum.map(qq["options"] || [], fn o ->
                %{"content" => o["content"], "is_correct" => Map.get(o, "is_correct", false)}
              end)
          }
        end)

      attrs = %{
        "presentation_file_id" => pf.id,
        "title" => q["title"],
        "position" => q["position"] || 0,
        "enabled" => false,
        "show_results" => Map.get(q, "show_results", true),
        "results_on_screen" => Map.get(q, "results_on_screen", true),
        "allow_anonymous" => Map.get(q, "allow_anonymous", true),
        "quiz_questions" => questions
      }

      case Quizzes.create_quiz(attrs) do
        {:ok, created} -> set_slide_order(created, q["slide_order"])
        _ -> :ok
      end
    end
  end

  defp import_word_clouds(pf, word_clouds) do
    for w <- word_clouds do
      attrs = %{
        "presentation_file_id" => pf.id,
        "title" => w["title"],
        "position" => w["position"] || 0,
        "enabled" => false,
        "max_entries" => Map.get(w, "max_entries", 3),
        "show_results" => Map.get(w, "show_results", true),
        "results_on_screen" => Map.get(w, "results_on_screen", true)
      }

      case WordClouds.create_word_cloud(attrs) do
        {:ok, created} -> set_slide_order(created, w["slide_order"])
        _ -> :ok
      end
    end
  end

  defp import_breakouts(user, pf, breakouts) do
    for b <- breakouts do
      packets = b["packets"] || []

      material_mode =
        b["material_mode"] || if(length(packets) > 1, do: "per_case", else: "same")

      attrs = %{
        "title" => b["title"],
        "material_mode" => material_mode,
        "group_sizing" => b["group_sizing"] || "max_size",
        "max_group_size" => b["max_group_size"] || 5,
        "group_count" => b["group_count"],
        "timer_minutes" => b["timer_minutes"] || 15
      }

      placement = %{
        user_id: user.id,
        presentation_file_id: pf.id,
        position: b["position"] || 0
      }

      case Breakouts.create_breakout(attrs, placement) do
        {:ok, created} ->
          set_slide_order(created, b["slide_order"])
          [first_packet | _] = created.packets

          for {pkt, idx} <- Enum.with_index(packets) do
            pkt_result =
              if idx == 0 do
                if pkt["label"],
                  do: Breakouts.update_packet(first_packet, %{label: pkt["label"]}),
                  else: {:ok, first_packet}
              else
                Breakouts.add_packet(created, %{label: pkt["label"] || "Case #{idx + 1}"})
              end

            case pkt_result do
              {:ok, created_pkt} ->
                for piece <- pkt["pieces"] || [] do
                  Breakouts.add_piece(
                    created_pkt,
                    %{
                      kind: piece["kind"] || "text",
                      body: piece["body"],
                      answer_scope: piece["answer_scope"] || "group",
                      visible_to_group: Map.get(piece, "visible_to_group", true)
                    },
                    piece["content"] || %{}
                  )
                end

              _ ->
                :ok
            end
          end

        _ ->
          :ok
      end
    end
  end

  defp import_materials(event, materials, file_map) do
    tmp_dir = Path.join(System.tmp_dir!(), "cc_mat_#{System.unique_integer([:positive])}")
    File.mkdir_p!(tmp_dir)

    try do
      for {m, idx} <- Enum.with_index(materials) do
        case Map.get(file_map, m["file"]) do
          bin when is_binary(bin) and byte_size(bin) > 0 ->
            tmp_pdf = Path.join(tmp_dir, "mat_#{idx}.pdf")
            File.write!(tmp_pdf, bin)

            Materials.create_material(
              event,
              %{
                "title" => m["title"] || "Handout",
                "kind" => m["kind"] || "handout",
                "original_name" => m["original_name"] || "handout.pdf"
              },
              tmp_pdf
            )

          _ ->
            :ok
        end
      end
    after
      File.rm_rf(tmp_dir)
    end
  end

  defp set_slide_order(_record, nil), do: :ok

  defp set_slide_order(record, order) when is_integer(order) do
    record |> Ecto.Changeset.change(slide_order: order) |> Repo.update()
  end
end
