defmodule TennisReserveWeb.PageControllerTest do
  use TennisReserveWeb.ConnCase

  test "GET /", %{conn: conn} do
    conn = get(conn, ~p"/")
    assert redirected_to(conn) == "/client"
  end
end
