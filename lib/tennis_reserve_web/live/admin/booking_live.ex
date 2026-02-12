defmodule TennisReserveWeb.Admin.BookingLive do
  use TennisReserveWeb, :live_view

  alias TennisReserve.Bookings

  @impl true
  def mount(_params, _session, socket) do
    date = Date.utc_today()

    socket =
      socket
      |> assign(:page_title, "Sprava")
      |> assign(:suites, Bookings.suites())
      |> assign(:slots, Bookings.slot_times())
      |> assign(:selected_date, date)
      |> assign(:selected_suite, "royal")
      |> assign(:selected_court, "c1")
      |> assign(:selected_time, hd(Bookings.slot_times()))
      |> assign_day()

    {:ok, socket}
  end

  @impl true
  def handle_event("toggle_block", %{"suite" => suite_id, "court" => court_id, "time" => time}, socket) do
    date = socket.assigns.selected_date
    start_time = parse_time(time)
    end_time = Time.add(start_time, 30 * 60, :second)

    key = Bookings.slot_key(date, suite_id, court_id, start_time)

    case Map.get(socket.assigns.bookings, key) do
      %{type: :blocked} ->
        _ = Bookings.unblock_slot(%{date: date, suite_id: suite_id, court_id: court_id, start_time: start_time})
        {:noreply, assign_day(socket)}

      _ ->
        _ =
          Bookings.block_slot(%{
            date: date,
            suite_id: suite_id,
            court_id: court_id,
            start_time: start_time,
            end_time: end_time,
            customer_name: "Admin Block",
            customer_email: nil,
            notes: "Maintenance"
          })

        {:noreply, assign_day(socket)}
    end
  end

  def handle_event("toggle_arrived", %{"suite" => suite_id, "court" => court_id, "time" => time}, socket) do
    date = socket.assigns.selected_date
    start_time = parse_time(time)

    attrs = %{date: date, suite_id: suite_id, court_id: court_id, start_time: start_time}

    arrived =
      case Bookings.get_slot(date, suite_id, court_id, start_time) do
        {:ok, booking} -> not booking.arrived
        _ -> true
      end

    _ = Bookings.mark_arrived(attrs, arrived)
    {:noreply, assign_day(socket)}
  end

  defp assign_day(socket) do
    date = socket.assigns.selected_date
    bookings = Bookings.list_day(date)
    stats = Bookings.day_stats(date)

    assign(socket,
      bookings: bookings,
      bookings_list: Map.values(bookings),
      stats: stats
    )
  end

  defp parse_time(time) when is_binary(time) do
    case Time.from_iso8601(time) do
      {:ok, parsed} -> parsed
      _ -> Time.from_iso8601!(time <> ":00")
    end
  end

  defp slot_status(bookings, key) do
    case Map.get(bookings, key) do
      nil -> :available
      %{type: :blocked} -> :blocked
      %{type: :booking} -> :booked
      %{type: "blocked"} -> :blocked
      _ -> :booked
    end
  end

  defp slot_arrived?(bookings, key) do
    case Map.get(bookings, key) do
      %{arrived: true} -> true
      _ -> false
    end
  end

  @impl true
  def render(assigns) do
    ~H"""
    <div class="page-shell">
      <header class="hero admin-hero">
        <div>
          <h1>Vse pod kontrolou.</h1>
          <div class="admin-stats">
            <div>
              <span class="stat-hero" phx-hook="ScoreTick" id="admin-stat-booked" data-target={@stats.booked}><%= @stats.booked %></span>
              <span class="stat-label">rezervaci</span>
            </div>
            <div>
              <span class="stat-hero" phx-hook="ScoreTick" id="admin-stat-arrived" data-target={@stats.arrived}><%= @stats.arrived %></span>
              <span class="stat-label">dorazilo</span>
            </div>
            <div>
              <span class="stat-hero" phx-hook="ScoreTick" id="admin-stat-available" data-target={@stats.available}><%= @stats.available %></span>
              <span class="stat-label">volnych</span>
            </div>
          </div>
        </div>
        <div class="admin-actions">
          <.form for={%{}} as={:logout} method="delete" action={~p"/admin/logout"}>
            <button class="btn-ghost" type="submit">Odhlasit</button>
          </.form>
        </div>
      </header>

      <section class="bento-grid admin-grid">
        <article class="bento-card" phx-hook="SpringReveal" id="admin-arrivals">
          <h2>Prichody</h2>
          <div class="ledger">
            <%= if Enum.filter(@bookings_list, &(&1.type == :booking)) == [] do %>
              <p class="muted">Zatim zadne rezervace.</p>
            <% else %>
              <%= for booking <- Enum.filter(@bookings_list, &(&1.type == :booking)) do %>
                <div class={"ledger-row " <> if booking.arrived, do: "arrived", else: ""}>
                  <div>
                    <strong><%= booking.customer_name || "Host" %></strong>
                    <span><%= booking.suite_name %> · <%= booking.court_name %></span>
                  </div>
                  <div class="ledger-meta">
                    <span><%= Time.to_string(booking.start_time) |> String.slice(0, 5) %></span>
                    <button
                      class="pill"
                      phx-click="toggle_arrived"
                      phx-value-suite={booking.suite_id}
                      phx-value-court={booking.court_id}
                      phx-value-time={Time.to_string(booking.start_time)}
                    >
                      <%= if booking.arrived, do: "Dorazil", else: "Oznacit prichod" %>
                    </button>
                  </div>
                </div>
              <% end %>
            <% end %>
          </div>
        </article>

        <article class="bento-card" phx-hook="SpringReveal" id="admin-block-mgmt">
          <h2>Blokovani</h2>
          <p class="muted">Kliknete na slot pro zablokovani/odblokovani.</p>
          <div class="block-hint">
            <span class="badge">Volny</span>
            <span class="badge booked">Obsazeno</span>
            <span class="badge arrived">Dorazil</span>
          </div>
        </article>
      </section>

      <section class="schedule">
        <div class="section-header">
          <h2>Rozvrh</h2>
          <a class="link" href={~p"/client"}>Klientsky pohled →</a>
        </div>
        <%= for suite <- @suites do %>
          <div class="suite-block" phx-hook="SpringReveal" id={"admin-suite-#{suite.id}"}>
            <div class="suite-header">
              <div>
                <h3><%= suite.name %></h3>
              </div>
            </div>

            <div class="grid-18 schedule-grid admin">
              <div class="time-col">
                <%= for slot <- @slots do %>
                  <div class="time-label"><%= slot |> Time.to_string() |> String.slice(0, 5) %></div>
                <% end %>
              </div>

              <%= for court <- suite.courts do %>
                <div class="court-col">
                  <div class="court-name"><%= court.name %></div>
                  <div class="slot-stack">
                    <%= for slot <- @slots do %>
                      <% key = Bookings.slot_key(@selected_date, suite.id, court.id, slot) %>
                      <% status = slot_status(@bookings, key) %>
                      <button
                        class={"slot admin " <> Atom.to_string(status) <> if slot_arrived?(@bookings, key), do: " arrived", else: ""}
                        phx-click="toggle_block"
                        phx-value-suite={suite.id}
                        phx-value-court={court.id}
                        phx-value-time={Time.to_string(slot)}
                      >
                        <span>
                          <%= case status do %>
                            <% :available -> %>Volny
                            <% :booked -> %>Obsazeno
                            <% :blocked -> %>Blokovano
                          <% end %>
                        </span>
                      </button>
                    <% end %>
                  </div>
                </div>
              <% end %>
            </div>
          </div>
        <% end %>
      </section>
    </div>
    """
  end
end
