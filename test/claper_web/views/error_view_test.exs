defmodule ClaperWeb.ErrorViewTest do
  @moduledoc """
  The error pages say plainly what happened (Apple principles review,
  2026-11-22): no "under maintenance" when something broke.
  """
  use ClaperWeb.ConnCase, async: true

  import Phoenix.Template, only: [render_to_string: 4]

  test "500 says something went wrong, that it wasn't the visitor, and links home" do
    html = render_to_string(ClaperWeb.ErrorView, "500", "html", conn: build_conn())

    assert html =~ "Something went wrong on our side."
    assert html =~ "It wasn&#39;t anything you did."
    assert html =~ ~s(href="/")
    refute html =~ "maintenance"
  end

  test "404 says the page wasn't found" do
    html = render_to_string(ClaperWeb.ErrorView, "404", "html", conn: build_conn())

    assert html =~ "We couldn&#39;t find that page."
    assert html =~ "Go to the home page"
  end
end
