defmodule ClaperWeb.EventLive.Index do
  use ClaperWeb, :live_view

  alias Claper.{Events, Presentations}
  alias Claper.Events.Event

  on_mount(ClaperWeb.UserLiveAuth)

  @impl true
  def mount(_params, session, socket) do
    with %{"locale" => locale} <- session do
      Gettext.put_locale(ClaperWeb.Gettext, locale)
    end

    if connected?(socket) do
      Events.subscribe_user_events(socket.assigns.current_user.id)
    end

    expired_events_count = Events.count_expired_events(socket.assigns.current_user.id)
    invited_events_count = Events.count_managed_events_by(socket.assigns.current_user.email)

    socket =
      socket
      |> assign(:active_tab, "not_expired")
      |> assign(:has_expired_events, expired_events_count > 0)
      |> assign(:has_invited_events, invited_events_count > 0)
      |> assign(:page, 1)
      |> assign(:total_pages, 1)
      |> assign(:total_entries, 0)
      |> assign(:events, [])
      |> assign(:search_query, "")
      |> assign(:view_mode, valid_view_mode(session["event_view_mode"]))
      |> assign(:show_import_modal, false)
      |> allow_upload(:bundle, accept: ~w(.zip), max_entries: 1, max_file_size: 52_428_800)
      |> assign(:temporary_assigns, events: [])
      |> load_events()

    {:ok, socket}
  end

  @impl true
  def handle_params(params, _url, socket) do
    {:noreply, apply_action(socket, socket.assigns.live_action, params)}
  end

  @impl true
  def handle_info({type, %Events.Event{}}, socket)
      when type in [:created, :updated, :deleted] do
    {:noreply, refresh_events(socket)}
  end

  @impl true
  def handle_info({type, %Presentations.PresentationFile{}}, socket)
      when type in [:presentation_file_process_done] do
    {:noreply, refresh_events(socket)}
  end

  @impl true
  def handle_info(message, socket) do
    IO.puts("Received unknown message `#{inspect(message)}` in #{__MODULE__} #{inspect(self())}")

    {:noreply, socket}
  end

  @impl true
  def handle_event("open-import-modal", _params, socket) do
    {:noreply, assign(socket, :show_import_modal, true)}
  end

  @impl true
  def handle_event("close-import-modal", _params, socket) do
    {:noreply, assign(socket, :show_import_modal, false)}
  end

  @impl true
  def handle_event("validate-import", _params, socket) do
    {:noreply, socket}
  end

  @impl true
  def handle_event("import-bundle", _params, %{assigns: %{current_user: current_user}} = socket) do
    case Claper.RateLimit.hit("import:user:#{current_user.id}", :timer.hours(1), 10) do
      {:deny, _} ->
        {:noreply,
         socket
         |> assign(:show_import_modal, false)
         |> put_flash(
           :error,
           gettext("Too many imports in the last hour. Please wait before trying again.")
         )}

      {:allow, _} ->
        results =
          consume_uploaded_entries(socket, :bundle, fn %{path: path}, _entry ->
            {:ok, Claper.WorkshopBundle.import_zip(current_user, path)}
          end)

        case results do
          [{:ok, event, %{verified: verified?}}] ->
            audit(socket, "event.imported", event)

            msg =
              if verified?,
                do: gettext("Imported \"%{name}\" (verified bundle)", name: event.name),
                else: gettext("Imported \"%{name}\" (unverified bundle)", name: event.name)

            {:noreply,
             socket
             |> assign(:show_import_modal, false)
             |> put_flash(:info, msg)
             |> refresh_events()}

          [{:error, reason}] ->
            {:noreply,
             socket
             |> assign(:show_import_modal, false)
             |> put_flash(:error, import_error_message(reason))}

          _ ->
            {:noreply,
             put_flash(socket, :error, gettext("Please choose a .zip workshop bundle first."))}
        end
    end
  end

  @impl true
  def handle_event("delete", %{"id" => id}, %{assigns: %{current_user: current_user}} = socket) do
    event = Events.get_owned_event!(current_user, id)
    {:ok, _} = Events.delete_event(event)
    audit(socket, "event.deleted", event)

    {:noreply,
     socket
     |> put_flash(:info, gettext("Event deleted"))
     # Stay on the same tab and search (Jose, 2026-11-15): the list updates
     # in place; from the edit form, it closes back to the list (a patch, so
     # the tab is kept)
     |> refresh_events()
     |> push_patch(to: ~p"/events")}
  end

  @impl true
  def handle_event(
        "checked",
        %{"key" => "no_file", "value" => value},
        %{assigns: %{event: event}} = socket
      ) do
    {:noreply, socket |> assign(:event, %{event | no_file: value})}
  end

  @impl true
  def handle_event("terminate", %{"id" => id}, %{assigns: %{current_user: current_user}} = socket) do
    event = Events.get_owned_event!(current_user, id)
    {:ok, _} = Events.terminate_event(event)
    audit(socket, "event.ended", event)

    {:noreply,
     socket
     |> put_flash(:info, gettext("Event ended"))
     # Stay on the same tab and search (Jose, 2026-11-15): the list updates
     # in place; from the edit form, it closes back to the list (a patch, so
     # the tab is kept)
     |> refresh_events()
     |> push_patch(to: ~p"/events")}
  end

  @impl true
  def handle_event("duplicate", %{"id" => id}, %{assigns: %{current_user: current_user}} = socket) do
    event = Events.get_user_event!(current_user.id, id)
    {:ok, _} = Events.duplicate_event(current_user.id, event.uuid)

    {:noreply,
     socket
     |> put_flash(:info, gettext("Event duplicated"))
     # Stay on the same tab and search (Jose, 2026-11-15): the list updates
     # in place; from the edit form, it closes back to the list (a patch, so
     # the tab is kept)
     |> refresh_events()
     |> push_patch(to: ~p"/events")}
  end

  @impl true
  def handle_event("change-tab", %{"tab" => tab}, socket) do
    socket =
      socket
      |> assign(:active_tab, tab)
      |> assign(:page, 1)
      |> assign(:events, [])
      |> load_events()

    {:noreply, socket}
  end

  @impl true
  def handle_event("load-more", _, socket) do
    if socket.assigns.page < socket.assigns.total_pages do
      {:noreply, socket |> assign(:page, socket.assigns.page + 1) |> load_events()}
    else
      {:noreply, socket}
    end
  end

  @impl true
  def handle_event("search", %{"search" => search_query}, socket) do
    socket =
      socket
      |> assign(:search_query, search_query)
      |> assign(:page, 1)
      |> assign(:events, [])
      |> load_events()

    {:noreply, socket}
  end

  @impl true
  def handle_event("change-view", %{"view" => view_mode}, socket) do
    view_mode = valid_view_mode(view_mode)

    {:noreply,
     socket
     |> assign(:view_mode, view_mode)
     |> push_event("save-view-mode", %{view: view_mode})}
  end

  @view_mode_cookie "claper_event_view_mode"

  @doc """
  Extra LiveView session for the `:user` live_session: exposes the event list
  view mode cookie so the first (static) render already uses the saved layout.
  """
  def view_mode_session(conn) do
    %{"event_view_mode" => conn.cookies[@view_mode_cookie]}
  end

  defp valid_view_mode(mode) when mode in ["grid", "list"], do: mode
  defp valid_view_mode(_), do: "grid"

  defp apply_action(socket, :edit, %{"id" => id}) do
    event =
      Events.get_owned_event!(socket.assigns.current_user, id, [
        :presentation_file,
        :leaders,
        :lti_resource
      ])

    if event.expired_at && NaiveDateTime.compare(NaiveDateTime.utc_now(), event.expired_at) == :gt do
      redirect(socket, to: ~p"/events")
    else
      if event.presentation_file.status == "fail" && event.presentation_file.hash do
        Claper.Presentations.update_presentation_file(event.presentation_file, %{
          "status" => "done"
        })
      end

      {:ok, socket |> assign(:event, event)}

      socket
      |> assign(:page_title, gettext("Edit event"))
      |> assign(:event, event)
    end
  rescue
    Ecto.NoResultsError ->
      socket
      |> put_flash(:error, gettext("We couldn't find that event."))
      |> redirect(to: ~p"/events")
  end

  defp apply_action(socket, :new, _params) do
    code = for _ <- 1..5, into: "", do: <<Enum.random(~c"0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ")>>

    socket
    |> assign(:page_title, gettext("Create event"))
    |> assign(:event, %Event{
      started_at: NaiveDateTime.utc_now(),
      code: code,
      leaders: []
    })
  end

  defp apply_action(socket, :index, _params) do
    socket
    |> assign(:page_title, gettext("Dashboard"))
    |> assign(:event, nil)
  end

  defp load_events(socket) do
    params = %{
      "page" => socket.assigns.page,
      "page_size" => 6,
      "search" => socket.assigns.search_query
    }

    {events, total_entries, total_pages} =
      case socket.assigns.active_tab do
        "not_expired" ->
          Events.paginate_not_expired_events(socket.assigns.current_user.id, params, [
            :presentation_file,
            :lti_resource
          ])

        "expired" ->
          Events.paginate_expired_events(socket.assigns.current_user.id, params, [
            :presentation_file,
            :lti_resource
          ])

        "invited" ->
          Events.paginate_managed_events_by(socket.assigns.current_user.email, params, [
            :presentation_file,
            :lti_resource
          ])
      end

    socket
    |> assign(:total_entries, total_entries)
    |> assign(:total_pages, total_pages)
    |> assign(
      :events,
      if(socket.assigns.page == 1, do: events, else: socket.assigns.events ++ events)
    )
  end

  defp refresh_events(socket) do
    expired_events_count = Events.count_expired_events(socket.assigns.current_user.id)
    invited_events_count = Events.count_managed_events_by(socket.assigns.current_user.email)

    socket
    |> assign(:has_expired_events, expired_events_count > 0)
    |> assign(:has_invited_events, invited_events_count > 0)
    |> assign(:events, [])
    |> assign(:page, 1)
    |> load_events()
  end

  # Audit Log (docs/SECURITY.md): an owner deleting, ending or importing an event
  defp audit(socket, action, event) do
    ClaperWeb.AuditContext.record(socket, action,
      resource: {"event", event.id},
      metadata: %{event_name: event.name, code: event.code}
    )
  end

  defp import_error_message(:invalid_zip),
    do: gettext("Could not read that file as a .zip archive.")

  defp import_error_message(:invalid_zip_entry),
    do:
      gettext(
        "Import blocked: the archive contains unexpected or disallowed files. Only workshop.json, slides.pdf, and materials PDFs are allowed."
      )

  defp import_error_message(:too_many_entries),
    do: gettext("Import blocked: the archive contains too many files.")

  defp import_error_message(:bundle_too_large),
    do: gettext("Import blocked: uncompressed archive exceeds the 80 MB limit.")

  defp import_error_message(:manifest_too_large),
    do: gettext("Import blocked: workshop.json exceeds the 2 MB limit.")

  defp import_error_message(:pdf_too_large),
    do: gettext("Import blocked: a PDF inside the bundle exceeds the 25 MB limit.")

  defp import_error_message(:invalid_pdf),
    do: gettext("Import blocked: a PDF inside the bundle is invalid or corrupted.")

  defp import_error_message(:unsafe_pdf_content),
    do:
      gettext(
        "Import blocked: a PDF inside the bundle contains disallowed active scripts or actions."
      )

  defp import_error_message(:checksum_mismatch),
    do: gettext("Import blocked: a file inside the bundle failed SHA-256 integrity verification.")

  defp import_error_message(:invalid_signature),
    do:
      gettext(
        "Import blocked: the bundle signature is invalid (the file may have been modified)."
      )

  defp import_error_message(:unsigned_bundle),
    do: gettext("Import blocked: this server requires signed workshop bundles.")

  defp import_error_message(:too_many_items),
    do: gettext("Import blocked: the bundle exceeds the maximum allowed number of interactions.")

  defp import_error_message(:unsupported_bundle_format),
    do: gettext("Unsupported workshop bundle version.")

  defp import_error_message(_),
    do: gettext("Could not import that workshop bundle.")
end
