defmodule TennisReserveWeb.Admin.BookingLiveTest do
  use TennisReserveWeb.ConnCase, async: false

  import Phoenix.LiveViewTest

  alias TennisReserve.Bookings
  alias TennisReserve.Storage.InMemory

  setup %{conn: conn} do
    Agent.update(InMemory, fn _ -> %{bookings: %{}} end)

    attrs = %{
      date: Date.to_iso8601(Date.utc_today()),
      suite_id: "royal",
      court_id: "c1",
      start_time: "08:00:00",
      duration: "60",
      customer_name: "Admin Flow",
      customer_email: "admin-flow@example.com",
      notes: ""
    }

    {:ok, _booking} = Bookings.create_booking(attrs)

    conn = Plug.Test.init_test_session(conn, admin_user: "admin@resort.com")
    {:ok, conn: conn}
  end

  test "renders admin dashboard and bookkeeping controls", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/admin/bookings")

    assert has_element?(view, "#app-build-badge")
    assert has_element?(view, "#admin-ledger-card")
    assert has_element?(view, "#admin-checkin-queue")
    assert has_element?(view, "#admin-kpi-card")
    assert has_element?(view, "#admin-export-day-link")
    assert has_element?(view, "#admin-schedule-grid")
    assert has_element?(view, "#admin-quick-guide")
    assert has_element?(view, "#admin-source-truth")
    assert has_element?(view, "#admin-accounting-mix")
  end

  test "marks attendance and payment", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/admin/bookings")

    view
    |> element("button[id^='attend-arrived-']")
    |> render_click()

    assert has_element?(view, ".ledger-row.arrived")

    view
    |> element("button[id^='payment-toggle-'][phx-value-status='paid']")
    |> render_click()

    assert has_element?(view, ".pill.payment.paid")
  end

  test "cancels reservation from ledger", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/admin/bookings")

    assert has_element?(view, "button[id^='cancel-booking-']")

    view
    |> element("button[id^='cancel-booking-']")
    |> render_click()

    refute has_element?(view, ".ledger-row")
  end
end
