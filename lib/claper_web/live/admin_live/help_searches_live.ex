defmodule ClaperWeb.AdminLive.HelpSearchesLive do
  @moduledoc """
  Admin › Help searches: unanswered Help queries typed by facilitators and
  administrators, so gaps in the guides (or missing keywords) can be filled.
  """
  use ClaperWeb, :admin_live_view

  alias Claper.{Accounts, Help}

  on_mount(ClaperWeb.UserLiveAuth)

  @impl true
  def mount(_params, session, socket) do
    with %{"locale" => locale} <- session do
      Gettext.put_locale(ClaperWeb.Gettext, locale)
    end

    if admin?(socket) do
      {:ok,
       socket
       |> assign(:page_title, gettext("Help searches"))
       |> load_misses()}
    else
      {:ok, redirect(socket, to: ~p"/")}
    end
  end

  @impl true
  def handle_params(_params, _url, socket) do
    {:noreply, socket}
  end

  @impl true
  def handle_event("dismiss", %{"id" => id}, socket) do
    if admin?(socket) do
      case Help.dismiss_search_miss(id) do
        {:ok, _} ->
          {:noreply,
           socket
           |> put_flash(:info, gettext("Search cleared"))
           |> load_misses()}

        {:error, _} ->
          {:noreply, put_flash(socket, :error, gettext("Could not clear that search."))}
      end
    else
      {:noreply, redirect(socket, to: ~p"/")}
    end
  end

  defp load_misses(socket) do
    assign(socket, :misses, Help.list_search_misses())
  end

  # Re-check the database role on mount and every action, so a demoted
  # administrator cannot act from an open tab.
  defp admin?(socket) do
    case socket.assigns[:current_user] do
      %{id: id} ->
        case Accounts.get_user(id) do
          nil -> false
          user -> Accounts.user_has_role?(user, "admin")
        end

      _ ->
        false
    end
  end

  defp area_label(nil), do: nil
  defp area_label(""), do: nil
  defp area_label("events"), do: gettext("My events")
  defp area_label("manage"), do: gettext("Manage event")
  defp area_label("breakouts"), do: gettext("Breakouts")
  defp area_label("intros"), do: gettext("Intro pages")
  defp area_label("stats"), do: gettext("Event stats")
  defp area_label("account"), do: gettext("My account")
  defp area_label("help"), do: gettext("Help page")
  defp area_label("admin-events"), do: gettext("Admin · Events")
  defp area_label("admin-users"), do: gettext("Admin · Users")
  defp area_label("admin-brand"), do: gettext("Admin · Brand")
  defp area_label("admin-settings"), do: gettext("Admin · Settings")
  defp area_label("admin-audit"), do: gettext("Admin · Audit logs")
  defp area_label(other), do: other
end
