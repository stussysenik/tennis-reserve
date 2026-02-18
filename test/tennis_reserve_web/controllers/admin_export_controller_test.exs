defmodule TennisReserveWeb.AdminExportControllerTest do
  use TennisReserveWeb.ConnCase, async: false

  alias TennisReserve.Bookings
  alias TennisReserve.Storage.InMemory

  setup %{conn: conn} do
    Agent.update(InMemory, fn _ -> %{bookings: %{}} end)

    attrs = %{
      date: Date.to_iso8601(Date.utc_today()),
      suite_id: "coastal",
      court_id: "c2",
      start_time: "11:00:00",
      duration: "60",
      customer_name: "CSV User",
      customer_email: "csv@example.com",
      notes: ""
    }

    {:ok, _booking} = Bookings.create_booking(attrs)

    conn = Plug.Test.init_test_session(conn, admin_user: "admin@resort.com")
    {:ok, conn: conn}
  end

  test "exports day csv", %{conn: conn} do
    date = Date.to_iso8601(Date.utc_today())

    conn = get(conn, ~p"/admin/bookings/export?scope=day&date=#{date}")

    assert get_resp_header(conn, "content-type") |> List.first() =~ "text/csv"
    assert get_resp_header(conn, "content-disposition") |> List.first() =~ "rezervace-#{date}.CSV"
    assert conn.resp_body =~ "CSV User"
  end

  test "exports all csv", %{conn: conn} do
    conn = get(conn, ~p"/admin/bookings/export?scope=all")

    assert get_resp_header(conn, "content-disposition") |> List.first() =~ "rezervace-vse.CSV"
    assert conn.resp_body =~ "CSV User"
  end
end
