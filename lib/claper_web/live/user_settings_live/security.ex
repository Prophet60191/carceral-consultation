defmodule ClaperWeb.UserSettingsLive.Security do
  @moduledoc """
  My account › Sessions and activity (docs/SECURITY.md): where you're
  signed in (sign out any other session, or all of them), your linked
  remotes (link one with the code it shows, or unlink it), and your recent
  account activity, including changes an administrator made to it.
  """
  use ClaperWeb, :live_view

  alias Claper.Accounts.Sessions
  alias Claper.Remotes
  alias ClaperWeb.ActivityText

  on_mount(ClaperWeb.UserLiveAuth)
  on_mount(ClaperWeb.ReturnContextHook)

  @impl true
  def mount(_params, session, socket) do
    with %{"locale" => locale} <- session do
      Gettext.put_locale(ClaperWeb.Gettext, locale)
    end

    {:ok,
     socket
     |> assign(:page_title, gettext("Sessions and activity"))
     # Server-side only: tells this browser's session apart from the others
     |> assign(:session_token, session["user_token"])
     |> assign(remote_code: "", remote_error: nil)
     |> load()}
  end

  defp load(socket) do
    user = socket.assigns.current_user

    socket
    |> assign(:sessions, Sessions.list(user, socket.assigns.session_token))
    |> assign(:remotes, Remotes.list(user))
    |> assign(:activity, Claper.Audit.list_account_activity(user))
  end

  @impl true
  def handle_event("sign_out_session", %{"id" => id}, socket) do
    case Sessions.sign_out(socket.assigns.current_user, id, socket.assigns.session_token) do
      :ok ->
        ClaperWeb.AuditContext.record(socket, "user.session_signed_out",
          resource: {"session", String.to_integer(to_string(id))}
        )

        {:noreply, socket |> load() |> put_flash(:info, gettext("That session is signed out."))}

      :error ->
        {:noreply,
         socket |> load() |> put_flash(:error, gettext("That session was already gone."))}
    end
  end

  def handle_event("sign_out_others", _params, socket) do
    {:ok, count} =
      Sessions.sign_out_others(socket.assigns.current_user, socket.assigns.session_token)

    ClaperWeb.AuditContext.record(socket, "user.other_sessions_signed_out",
      metadata: %{sessions: count}
    )

    {:noreply,
     socket
     |> load()
     |> put_flash(
       :info,
       ngettext("1 other session signed out.", "%{count} other sessions signed out.", count)
     )}
  end

  # Typing a remote's code: 10 tries every 15 minutes per person, so codes
  # can't be guessed from an account (docs/SECURITY.md, "Remote controls").
  def handle_event("link_remote", %{"code" => code}, socket) do
    user = socket.assigns.current_user

    with {:allow, _} <- Claper.AuthRateLimit.attempt("remote_code:#{user.id}", 900_000, 10),
         {:ok, name} <- Remotes.approve(user, code) do
      ClaperWeb.AuditContext.record(socket, "user.remote_linked", metadata: %{name: name})

      {:noreply,
       socket
       |> load()
       |> assign(remote_code: "", remote_error: nil)
       |> put_flash(
         :info,
         gettext("%{name} is linked. It follows your open event now.", name: name)
       )}
    else
      {:deny, _} ->
        {:noreply,
         assign(socket,
           remote_code: code,
           remote_error: gettext("Too many tries. Wait a few minutes, then try again.")
         )}

      :error ->
        {:noreply,
         assign(socket,
           remote_code: code,
           remote_error:
             gettext(
               "That code didn't match a remote. Check the code on the remote and try again."
             )
         )}
    end
  end

  def handle_event("unlink_remote", %{"id" => id}, socket) do
    case Remotes.unlink(socket.assigns.current_user, id) do
      {:ok, name} ->
        ClaperWeb.AuditContext.record(socket, "user.remote_unlinked", metadata: %{name: name})

        {:noreply,
         socket |> load() |> put_flash(:info, gettext("%{name} is unlinked.", name: name))}

      :error ->
        {:noreply,
         socket |> load() |> put_flash(:error, gettext("That remote was already unlinked."))}
    end
  end

  def when_text(%NaiveDateTime{} = at), do: Calendar.strftime(at, "%-d %b %Y, %H:%M UTC")
  def when_text(%DateTime{} = at), do: Calendar.strftime(at, "%-d %b %Y, %H:%M UTC")

  defdelegate describe(log), to: ActivityText
  defdelegate origin(log), to: ActivityText
end
