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

    assert has_element?(view, "#client-booking-form")
    assert has_element?(view, "#client-step-flow")
    assert has_element?(view, "#client-suite-selection")
    assert has_element?(view, "#client-rules")
    assert has_element?(view, "#client-schedule")
    assert has_element?(view, "#client-demand-chart")
  end

  test "picks next available slot via quick action", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/client")

    view
    |> element("#client-next-available")
    |> render_click()

    assert has_element?(view, "#client-booking-form")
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
