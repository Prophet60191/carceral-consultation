defmodule ClaperWeb.HelpHook do
  @moduledoc """
  Assigns `:help_area` and `:help_panel_enabled` on mount for all signed-in
  LiveViews so the contextual Help shelf opens to the chapter for the current
  page without per-page boilerplate.

  Never mounted on participant routes, and explicitly disabled on the projected
  Presenter view (`EventLive.Presenter`) and on `/help` itself (`HelpLive.Index`).
  """

  import Phoenix.Component, only: [assign: 3]

  def on_mount(:default, _params, _session, socket) do
    area = area_for(socket.view)
    enabled? = panel_enabled?(socket.view) and not is_nil(socket.assigns[:current_user])

    {:cont,
     socket
     |> assign(:help_area, area)
     |> assign(:help_panel_enabled, enabled?)}
  end

  defp panel_enabled?(ClaperWeb.EventLive.Presenter), do: false
  defp panel_enabled?(ClaperWeb.HelpLive.Index), do: false
  defp panel_enabled?(ClaperWeb.IntroLive.Preview), do: false
  defp panel_enabled?(_), do: true

  defp area_for(ClaperWeb.EventLive.Index), do: "events"
  defp area_for(ClaperWeb.EventLive.Manage), do: "manage"
  defp area_for(ClaperWeb.BreakoutLive.Library), do: "breakouts"
  defp area_for(ClaperWeb.BreakoutLive.Builder), do: "breakouts"
  defp area_for(ClaperWeb.BreakoutLive.Control), do: "breakouts"
  defp area_for(ClaperWeb.IntroLive.Library), do: "intros"
  defp area_for(ClaperWeb.IntroLive.Builder), do: "intros"
  defp area_for(ClaperWeb.StatLive.Index), do: "stats"
  defp area_for(ClaperWeb.UserSettingsLive.Show), do: "account"
  defp area_for(ClaperWeb.UserSettingsLive.TwoFactor), do: "account"
  defp area_for(ClaperWeb.UserSettingsLive.Security), do: "account"
  defp area_for(ClaperWeb.AdminLive.DashboardLive), do: "admin-events"
  defp area_for(ClaperWeb.AdminLive.EventLive), do: "admin-events"
  defp area_for(ClaperWeb.AdminLive.UserLive), do: "admin-users"
  defp area_for(ClaperWeb.AdminLive.BrandLive), do: "admin-brand"
  defp area_for(ClaperWeb.AdminLive.SettingsLive), do: "admin-settings"
  defp area_for(ClaperWeb.AdminLive.LtiPlatformLive), do: "admin-settings"
  defp area_for(ClaperWeb.AdminLive.OidcProviderLive), do: "admin-settings"
  defp area_for(ClaperWeb.AdminLive.AuditLogLive), do: "admin-audit"
  defp area_for(ClaperWeb.AdminLive.HelpSearchesLive), do: "admin-audit"
  defp area_for(_), do: nil
end
