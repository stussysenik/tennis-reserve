defmodule TennisReserveWeb.Client.BookingLive do
  use TennisReserveWeb, :live_view

  alias TennisReserve.Bookings
  alias TennisReserve.Email

  @impl true
  def mount(_params, _session, socket) do
    date = Date.utc_today()

    socket =
      socket
      |> assign(:page_title, "Rezervace")
      |> assign(:suites, Bookings.suites())
      |> assign(:slots, Bookings.slot_times())
      |> assign(:selected_date, date)
      |> assign(:selected_suite, "royal")
      |> assign(:selected_court, "c1")
      |> assign(:selected_time, hd(Bookings.slot_times()))
      |> assign(:duration, 60)
      |> assign(:customer_name, "")
      |> assign(:customer_email, "")
      |> assign(:notes, "")
      |> assign_day()

    {:ok, socket}
  end

  @impl true
  def handle_event("select_suite", %{"suite" => suite_id}, socket) do
    suite = Enum.find(socket.assigns.suites, &(&1.id == suite_id))
    court_id = suite.courts |> List.first() |> Map.get(:id)

    {:noreply, assign(socket, selected_suite: suite_id, selected_court: court_id)}
  end

  def handle_event("select_court", %{"booking" => %{"court" => court_id}}, socket) do
    {:noreply, assign(socket, selected_court: court_id)}
  end

  def handle_event("select_time", %{"time" => time} = params, socket) do
    socket =
      socket
      |> assign(selected_time: parse_time(time))
      |> maybe_assign_suite(params)
      |> maybe_assign_court(params)

    {:noreply, socket}
  end

  def handle_event("book", %{"booking" => params}, socket) do
    date = socket.assigns.selected_date
    suite_id = socket.assigns.selected_suite
    court_id = socket.assigns.selected_court
    start_time = socket.assigns.selected_time
    duration = String.to_integer(params["duration"])
    end_time = Time.add(start_time, duration * 60, :second)

    attrs = %{
      date: date,
      suite_id: suite_id,
      court_id: court_id,
      start_time: start_time,
      end_time: end_time,
      customer_name: params["name"],
      customer_email: params["email"],
      notes: params["notes"]
    }

    case Bookings.create_booking(attrs) do
      {:ok, booking} ->
        _ = Email.send_booking_confirmation(booking)

        socket =
          socket
          |> assign(customer_name: "")
          |> assign(customer_email: "")
          |> assign(notes: "")
          |> put_flash(:info, "Zarezervovano! Potvrzeni na emailu.")
          |> push_event("celebrate_booking", %{color: "#c4a85a"})
          |> assign_day()

        {:noreply, socket}

      {:error, :unavailable} ->
        {:noreply, put_flash(socket, :error, "Tento cas uz neni volny.")}

      {:error, reason} ->
        {:noreply, put_flash(socket, :error, "Chyba: #{inspect(reason)}")}
    end
  end

  defp assign_day(socket) do
    date = socket.assigns.selected_date
    bookings = Bookings.list_day(date)
    stats = Bookings.day_stats(date)

    suite_avail =
      for suite <- Bookings.suites(), into: %{} do
        {suite.id, Bookings.suite_availability(date, suite.id)}
      end

    assign(socket,
      bookings: bookings,
      bookings_list: Map.values(bookings),
      stats: stats,
      suite_avail: suite_avail
    )
  end

  defp parse_time(time) when is_binary(time) do
    case Time.from_iso8601(time) do
      {:ok, parsed} -> parsed
      _ -> Time.from_iso8601!(time <> ":00")
    end
  end

  defp maybe_assign_suite(socket, %{"suite" => suite_id}) do
    assign(socket, selected_suite: suite_id)
  end

  defp maybe_assign_suite(socket, _params), do: socket

  defp maybe_assign_court(socket, %{"court" => court_id}) do
    assign(socket, selected_court: court_id)
  end

  defp maybe_assign_court(socket, _params), do: socket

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

  defp suite_name(suites, suite_id) do
    suites |> Enum.find(&(&1.id == suite_id)) |> Map.get(:name)
  end

  @impl true
  def render(assigns) do
    ~H"""
    <div class="page-shell" phx-hook="CelebrateBooking" id="client-shell">
      <%!-- HERO --%>
      <header class="hero">
        <div>
          <h1>Tak co, zahrajem?</h1>
          <p class="muted">Tvuj kurt ceka.</p>
          <div class="hero-stats">
            <div class="stat-hero" phx-hook="ScoreTick" id="hero-booked" data-target={@stats.booked}>
              0
            </div>
            <span class="stat-label">rezervaci dnes</span>
          </div>
          <div class="urgency-tag" :if={@stats.available > 0}>
            Zbyvaji {@stats.available} volnych casu
          </div>
        </div>
        <div class="hero-art">
          <svg class="hero-svg" viewBox="0 0 200 140" aria-hidden="true" phx-hook="CourtDraw" id="hero-court-draw">
            <rect x="10" y="10" width="180" height="120" rx="4" class="court-line" fill="none" stroke="currentColor" stroke-width="1.5" />
            <line x1="10" y1="70" x2="190" y2="70" class="court-line" stroke="currentColor" stroke-width="1" />
            <line x1="100" y1="10" x2="100" y2="130" class="court-line" stroke="currentColor" stroke-width="1" />
            <rect x="60" y="40" width="80" height="60" rx="2" class="court-line" fill="none" stroke="currentColor" stroke-width="0.8" />
            <line x1="60" y1="70" x2="140" y2="70" class="court-line" stroke="currentColor" stroke-width="0.8" />
          </svg>
          <div class="tennis-ball-dot" phx-hook="BallPhysics" id="hero-ball"></div>
        </div>
      </header>

      <%!-- BENTO GRID --%>
      <section class="bento-grid">
        <%!-- SUITE SELECTION --%>
        <article class="bento-card" phx-hook="SpringReveal" id="client-suite-selection" data-stagger="0">
          <h2>Kde hrajeme?</h2>
          <div class="suite-list">
            <%= for suite <- @suites do %>
              <% avail = @suite_avail[suite.id] %>
              <button
                class={"pill " <> if @selected_suite == suite.id, do: "active", else: ""}
                phx-click="select_suite"
                phx-value-suite={suite.id}
              >
                <span><%= suite.name %></span>
                <span class="tiny"><%= avail.available %>/<%= avail.total %> volnych</span>
              </button>
            <% end %>
          </div>
        </article>

        <%!-- RESERVATION FORM --%>
        <article class="bento-card" phx-hook="SpringReveal" id="client-reservation-form" data-stagger="100">
          <h2>Rezervace</h2>
          <.form for={%{}} as={:booking} phx-submit="book" class="form-stack">
            <label>
              <span>Hala</span>
              <input type="text" value={suite_name(@suites, @selected_suite)} readonly />
            </label>
            <label>
              <span>Kurt</span>
              <select name="booking[court]" phx-change="select_court">
                <%= for court <- Enum.find(@suites, &(&1.id == @selected_suite)).courts do %>
                  <option value={court.id} selected={@selected_court == court.id}><%= court.name %></option>
                <% end %>
              </select>
            </label>
            <label>
              <span>Cas</span>
              <input type="text" value={Time.to_string(@selected_time)} readonly />
            </label>
            <label>
              <span>Delka</span>
              <select name="booking[duration]" required>
                <option value="60" selected={@duration == 60}>60 min</option>
                <option value="90" selected={@duration == 90}>90 min</option>
                <option value="120" selected={@duration == 120}>120 min</option>
              </select>
            </label>
            <label>
              <span>Jmeno</span>
              <input name="booking[name]" type="text" value={@customer_name} placeholder="Jak se jmenujes?" required />
            </label>
            <label>
              <span>Email</span>
              <input name="booking[email]" type="email" value={@customer_email} placeholder="tvuj@email.cz" required />
            </label>
            <label>
              <span>Poznamka</span>
              <textarea name="booking[notes]" rows="2" placeholder="Neco pro nas?"></textarea>
            </label>
            <button class="btn-primary" type="submit">Zarezervovat</button>
          </.form>
        </article>

        <%!-- TODAY'S STATS --%>
        <article class="bento-card metrics" phx-hook="SpringReveal" id="client-metrics" data-stagger="200">
          <h2>Dnes</h2>
          <div class="metric-row">
            <div>
              <strong phx-hook="ScoreTick" id="stat-booked" data-target={@stats.booked}><%= @stats.booked %></strong>
              <span class="stat-label">rezervaci</span>
            </div>
            <div>
              <strong phx-hook="ScoreTick" id="stat-blocked" data-target={@stats.blocked}><%= @stats.blocked %></strong>
              <span class="stat-label">blokaci</span>
            </div>
            <div>
              <strong phx-hook="ScoreTick" id="stat-arrived" data-target={@stats.arrived}><%= @stats.arrived %></strong>
              <span class="stat-label">dorazilo</span>
            </div>
          </div>
          <div class="progress-track">
            <div class="progress-fill" style={"width: #{@stats.occupancy_pct}%"}></div>
          </div>
          <span class="stat-label"><%= @stats.occupancy_pct %>% obsazenost</span>
        </article>
      </section>

      <%!-- SCHEDULE --%>
      <section class="schedule">
        <div class="section-header">
          <h2>Volne casy</h2>
          <a class="link" href={~p"/admin/bookings"}>Admin console →</a>
        </div>
        <%= for {suite, si} <- Enum.with_index(@suites) do %>
          <div class="suite-block" phx-hook="SpringReveal" id={"client-suite-#{suite.id}"} data-stagger={"#{350 + si * 100}"}>
            <div class="suite-header">
              <div>
                <h3><%= suite.name %></h3>
              </div>
              <div class="courts">
                <%= for court <- suite.courts do %>
                  <button
                    class={"pill " <> if @selected_court == court.id and @selected_suite == suite.id, do: "active", else: ""}
                    phx-click="select_court"
                    phx-value-court={court.id}
                  >
                    <%= court.name %>
                  </button>
                <% end %>
              </div>
            </div>

            <div class="grid-18 schedule-grid">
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
                        class={"slot " <> Atom.to_string(status) <> if slot_arrived?(@bookings, key), do: " arrived", else: ""}
                        phx-click="select_time"
                        phx-value-time={Time.to_string(slot)}
                        phx-value-suite={suite.id}
                        phx-value-court={court.id}
                        disabled={status != :available}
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
