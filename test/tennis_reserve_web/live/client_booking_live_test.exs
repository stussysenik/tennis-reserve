defmodule TennisReserveWeb.Client.BookingLiveTest do
  use TennisReserveWeb.ConnCase, async: false

  import Phoenix.LiveViewTest

  alias TennisReserve.Storage.InMemory

  setup do
    Agent.update(InMemory, fn _ -> %{bookings: %{}} end)
    :ok
  end

  test "renders core customer sections", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/client")

    assert has_element?(view, "#app-build-badge")
    assert has_element?(view, "#client-booking-form")
    assert has_element?(view, "#client-step-flow")
    assert has_element?(view, "#client-suite-selection")
    assert has_element?(view, "#client-suite-help")
    assert has_element?(view, "#client-sales-panel")
    assert has_element?(view, "#client-sales-stats")
    assert has_element?(view, "#client-sales-alert")
    assert has_element?(view, "#client-schedule-date-form")
    assert has_element?(view, "#client-find-by-date")
    assert has_element?(view, "#client-clear-selection")
    assert has_element?(view, "#client-soonest-info")
    assert has_element?(view, "#client-rules")
    assert has_element?(view, "#client-schedule")
    assert has_element?(view, "#client-schedule-calendar-royal")
    assert has_element?(view, ".slot-soonest-tag")
    assert has_element?(view, "#client-demand-chart")
  end

  test "calendar timeline clearly tracks selected court", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/client")

    assert has_element?(view, "#client-suite-royal.is-active-suite")
    assert has_element?(view, "#client-calendar-court-royal-c1.active")

    view
    |> element("#client-calendar-court-royal-c2")
    |> render_click()

    assert has_element?(view, "#client-calendar-court-royal-c2.active")
    refute has_element?(view, "#client-calendar-court-royal-c1.active")
  end

  test "finds nearest available slot for selected date", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/client")

    view
    |> element("#client-find-by-date")
    |> render_click()

    assert has_element?(view, "#client-booking-form")
  end

  test "quick date change snaps to earliest available slot for selected day", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/client")

    view
    |> element("#client-slot-royal-c1-08-00-00")
    |> render_click()

    assert has_element?(view, "#client-start-time-display[value='08:00']")

    tomorrow = Date.utc_today() |> Date.add(1) |> Date.to_iso8601()

    view
    |> element("#client-schedule-date-form")
    |> render_change(%{"booking" => %{"date" => tomorrow}})

    assert has_element?(view, "#client-start-time-display[value='06:00']")
    assert has_element?(view, "#client-slot-royal-c1-06-00-00.selected")
  end

  test "slot range hook sets start time and custom duration", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/client")

    view
    |> element("#client-schedule")
    |> render_hook("select_range", %{
      "suite" => "royal",
      "court" => "c1",
      "start_time" => "06:30:00",
      "end_time" => "08:00:00"
    })

    assert has_element?(view, "#client-start-time-display[value='06:30']")
    assert has_element?(view, "#client-duration-minutes[value='120']")
  end

  test "manual duration input rounds up to next slot size", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/client")

    view
    |> element("#client-booking-form")
    |> render_change(%{"booking" => %{"duration" => "75"}})

    assert has_element?(view, "#client-duration-minutes[value='90']")
  end

  test "clear selection removes active slot and blocks submit until a new pick", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/client")

    view
    |> element("#client-schedule")
    |> render_hook("select_range", %{
      "suite" => "royal",
      "court" => "c1",
      "start_time" => "07:30:00",
      "end_time" => "09:00:00"
    })

    assert has_element?(view, "#client-duration-minutes[value='120']")

    view
    |> element("#client-clear-selection")
    |> render_click()

    assert has_element?(view, "#client-duration-minutes[value='60']")
    assert has_element?(view, "#client-start-time-display[value='—']")
    assert has_element?(view, "#client-booking-submit[disabled]")
    assert has_element?(view, "#client-clear-selection[disabled]")
    assert has_element?(view, "#client-clear-selection-inline[disabled]")
    refute has_element?(view, ".calendar-slot.selected-range")
  end

  test "submits booking from client form", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/client")

    form_params = %{
      "booking" => %{
        "customer_name" => "Client User",
        "customer_email" => "client@example.com",
        "duration" => "60",
        "notes" => "Test"
      }
    }

    view
    |> element("#client-booking-form")
    |> render_submit(form_params)

    assert has_element?(view, "#flash-info")
    assert render(view) =~ "Rezervace vytvořena"
  end
end
