defmodule TennisReserveWeb.Client.BookingLive do
  use TennisReserveWeb, :live_view

  alias TennisReserve.Bookings
  alias TennisReserve.Notifications
  alias TennisReserve.Rules

  @impl true
  def mount(_params, _session, socket) do
    date = Date.utc_today()
    suites = Bookings.suites()
    slots = Bookings.slot_times()
    bookings = Bookings.list_day(date)

    {selected_suite, selected_court, selected_time} =
      first_available_slot_any_suite(bookings, date, suites, slots) ||
        fallback_slot(suites, slots)

    booking_params = booking_params(date, selected_suite, selected_court, selected_time)

    socket =
      socket
      |> assign(:current_scope, :client)
      |> assign(:page_title, "Rezervace")
      |> assign(:suites, suites)
      |> assign(:slots, slots)
      |> assign(:selected_date, date)
      |> assign(:selected_suite, selected_suite)
      |> assign(:selected_court, selected_court)
      |> assign(:selected_time, selected_time)
      |> assign(:show_all_suites, false)
      |> assign(:selected_price_czk, Rules.price_for_duration(60))
      |> assign(:booking_params, booking_params)
      |> assign(:booking_form, to_form(booking_params, as: :booking))
      |> assign(:rules, Rules.rules_for_ui())
      |> assign_day()

    {:ok, socket}
  end

  @impl true
  def handle_event("update_form", %{"booking" => params}, socket) do
    merged = Map.merge(socket.assigns.booking_params, params)
    old_date = socket.assigns.selected_date

    socket =
      socket
      |> sync_booking_form(merged)
      |> maybe_refresh_day(old_date)

    {:noreply, socket}
  end

  def handle_event("select_suite", %{"suite" => suite_id}, socket) do
    suite = Enum.find(socket.assigns.suites, &(&1.id == suite_id))
    first_court_id = suite.courts |> hd() |> Map.get(:id)

    params =
      socket.assigns.booking_params
      |> Map.put("suite_id", suite_id)
      |> Map.put("court_id", first_court_id)

    {:noreply, sync_booking_form(socket, params)}
  end

  def handle_event("select_court", %{"court" => court_id}, socket) do
    params = Map.put(socket.assigns.booking_params, "court_id", court_id)
    {:noreply, sync_booking_form(socket, params)}
  end

  def handle_event("toggle_suite_scope", %{"scope" => scope}, socket) do
    {:noreply, assign(socket, :show_all_suites, scope == "all")}
  end

  def handle_event("pick_next_available", _params, socket) do
    date = socket.assigns.selected_date
    bookings = Bookings.list_day(date)
    suite = Enum.find(socket.assigns.suites, &(&1.id == socket.assigns.selected_suite))

    future_slots =
      Enum.filter(socket.assigns.slots, fn slot ->
        Time.compare(slot, socket.assigns.selected_time) == :gt
      end)

    selection =
      case first_available_slot_in_suite(bookings, date, suite, future_slots) do
        {court_id, slot} -> {suite.id, court_id, slot}
        nil -> nil
      end ||
        case first_available_slot_in_suite(bookings, date, suite, socket.assigns.slots) do
          {court_id, slot} -> {suite.id, court_id, slot}
          nil -> nil
        end ||
        first_available_slot_any_suite(
          bookings,
          date,
          socket.assigns.suites,
          socket.assigns.slots
        )

    case selection do
      {suite_id, court_id, slot} ->
        params =
          socket.assigns.booking_params
          |> Map.put("suite_id", suite_id)
          |> Map.put("court_id", court_id)
          |> Map.put("start_time", Time.to_string(slot))

        {:noreply,
         socket
         |> sync_booking_form(params)
         |> put_flash(:info, "Vybrán nejbližší dostupný slot.")}

      nil ->
        {:noreply, put_flash(socket, :error, "Pro vybraný den není žádný volný slot.")}
    end
  end

  def handle_event(
        "select_time",
        %{"time" => time, "suite" => suite_id, "court" => court_id},
        socket
      ) do
    params =
      socket.assigns.booking_params
      |> Map.put("suite_id", suite_id)
      |> Map.put("court_id", court_id)
      |> Map.put("start_time", time)

    {:noreply, sync_booking_form(socket, params)}
  end

  def handle_event("book", %{"booking" => params}, socket) do
    merged = Map.merge(socket.assigns.booking_params, params)

    attrs = %{
      date: merged["date"],
      suite_id: merged["suite_id"],
      court_id: merged["court_id"],
      start_time: merged["start_time"],
      duration: merged["duration"],
      customer_name: merged["customer_name"],
      customer_email: merged["customer_email"],
      notes: merged["notes"],
      source: "client_live"
    }

    case Bookings.create_booking(attrs) do
      {:ok, booking} ->
        _ = Notifications.booking_created(booking)

        refreshed_params =
          merged
          |> Map.put("customer_name", "")
          |> Map.put("customer_email", "")
          |> Map.put("notes", "")

        socket =
          socket
          |> put_flash(:info, "Rezervace vytvořena. Potvrzení jsme poslali e-mailem.")
          |> push_event("celebrate_booking", %{color: "#ca9b52"})
          |> sync_booking_form(refreshed_params)
          |> assign_day()

        {:noreply, socket}

      {:error, reason} ->
        {:noreply,
         socket
         |> sync_booking_form(merged)
         |> put_flash(:error, Bookings.user_error_message(reason))}
    end
  end

  defp sync_booking_form(socket, params) do
    date = parse_date(params["date"]) || socket.assigns.selected_date
    bookings = Bookings.list_day(date)

    suite_id =
      valid_suite_id(params["suite_id"], socket.assigns.suites) || socket.assigns.selected_suite

    suite = Enum.find(socket.assigns.suites, &(&1.id == suite_id))

    court_id =
      case valid_court_id(params["court_id"], suite) do
        nil -> suite.courts |> hd() |> Map.get(:id)
        value -> value
      end

    requested_time = parse_time(params["start_time"]) || socket.assigns.selected_time

    requested_key = Bookings.slot_key(date, suite_id, court_id, requested_time)

    {resolved_suite, resolved_court, resolved_time} =
      if Map.has_key?(bookings, requested_key) do
        case first_available_slot_in_suite(
               bookings,
               date,
               suite,
               socket.assigns.slots,
               requested_time
             ) do
          {next_court_id, next_time} -> {suite_id, next_court_id, next_time}
          nil -> nil
        end ||
          {suite_id, court_id, requested_time}
      else
        {suite_id, court_id, requested_time}
      end

    normalized =
      params
      |> Map.put("date", Date.to_iso8601(date))
      |> Map.put("suite_id", resolved_suite)
      |> Map.put("court_id", resolved_court)
      |> Map.put("start_time", Time.to_string(resolved_time))

    socket
    |> assign(:selected_date, date)
    |> assign(:selected_suite, resolved_suite)
    |> assign(:selected_court, resolved_court)
    |> assign(:selected_time, resolved_time)
    |> assign(:booking_params, normalized)
    |> assign(:booking_form, to_form(normalized, as: :booking))
    |> assign(
      :selected_price_czk,
      Rules.price_for_duration(parse_duration(params["duration"]) || 60)
    )
  end

  defp maybe_refresh_day(socket, old_date) do
    if Date.compare(old_date, socket.assigns.selected_date) == :eq do
      socket
    else
      assign_day(socket)
    end
  end

  defp assign_day(socket) do
    date = socket.assigns.selected_date
    bookings = Bookings.list_day(date)
    stats = Bookings.day_stats(date)
    suites = socket.assigns.suites

    suite_avail =
      for suite <- suites, into: %{} do
        {suite.id, Bookings.suite_availability(date, suite.id)}
      end

    assign(socket,
      bookings: bookings,
      bookings_list: Bookings.list_unique_day(date),
      stats: stats,
      suite_avail: suite_avail,
      focus_tonight_available:
        available_slots_after_hour(bookings, date, suites, socket.assigns.slots, 17),
      hourly_demand: hourly_demand_series(bookings, suites)
    )
  end

  defp booking_params(date, suite_id, court_id, time) do
    %{
      "date" => Date.to_iso8601(date),
      "suite_id" => suite_id,
      "court_id" => court_id,
      "start_time" => Time.to_string(time),
      "duration" => "60",
      "customer_name" => "",
      "customer_email" => "",
      "notes" => ""
    }
  end

  defp parse_date(nil), do: nil

  defp parse_date(value) do
    case Date.from_iso8601(value) do
      {:ok, date} -> date
      _ -> nil
    end
  end

  defp parse_time(nil), do: nil

  defp parse_time(value) do
    case Time.from_iso8601(value) do
      {:ok, parsed} ->
        parsed

      _ ->
        case Time.from_iso8601(value <> ":00") do
          {:ok, parsed} -> parsed
          _ -> nil
        end
    end
  end

  defp parse_duration(nil), do: nil

  defp parse_duration(value) when is_integer(value), do: value

  defp parse_duration(value) when is_binary(value) do
    case Integer.parse(value) do
      {minutes, ""} -> minutes
      _ -> nil
    end
  end

  defp valid_suite_id(suite_id, suites) do
    if Enum.any?(suites, &(&1.id == suite_id)), do: suite_id, else: nil
  end

  defp valid_court_id(court_id, suite) do
    if Enum.any?(suite.courts, &(&1.id == court_id)), do: court_id, else: nil
  end

  defp slot_status(bookings, key) do
    case Map.get(bookings, key) do
      nil -> :available
      %{type: :blocked} -> :blocked
      %{type: :booking} -> :booked
      _ -> :booked
    end
  end

  defp slot_arrived?(bookings, key) do
    case Map.get(bookings, key) do
      %{attendance_status: :arrived} -> true
      _ -> false
    end
  end

  defp suite_name(suites, suite_id) do
    case Enum.find(suites, &(&1.id == suite_id)) do
      nil -> "Hala"
      suite -> suite.name
    end
  end

  defp court_name(suites, suite_id, court_id) do
    case Enum.find(suites, &(&1.id == suite_id)) do
      nil ->
        "Kurt"

      suite ->
        case Enum.find(suite.courts, &(&1.id == court_id)) do
          nil -> "Kurt"
          court -> court.name
        end
    end
  end

  defp selected_slot_label(suites, suite_id, court_id, time) do
    "#{suite_name(suites, suite_id)} · #{court_name(suites, suite_id, court_id)} · #{time |> Time.to_string() |> String.slice(0, 5)}"
  end

  defp available_slots_after_hour(bookings, date, suites, slots, hour) do
    for suite <- suites,
        court <- suite.courts,
        slot <- slots,
        slot.hour >= hour,
        key = Bookings.slot_key(date, suite.id, court.id, slot),
        not Map.has_key?(bookings, key),
        reduce: 0 do
      acc -> acc + 1
    end
  end

  defp fallback_slot(suites, slots) do
    suite = hd(suites)
    court = hd(suite.courts)
    {suite.id, court.id, hd(slots)}
  end

  defp first_available_slot_any_suite(bookings, date, suites, slots) do
    Enum.find_value(suites, fn suite ->
      case first_available_slot_in_suite(bookings, date, suite, slots) do
        nil -> nil
        {court_id, slot} -> {suite.id, court_id, slot}
      end
    end)
  end

  defp first_available_slot_in_suite(bookings, date, suite, slots, from_time \\ nil) do
    if is_nil(suite) do
      nil
    else
      available_slots =
        if is_nil(from_time) do
          slots
        else
          Enum.filter(slots, fn slot ->
            Time.compare(slot, from_time) in [:eq, :gt]
          end)
        end

      Enum.find_value(suite.courts, fn court ->
        Enum.find_value(available_slots, fn slot ->
          key = Bookings.slot_key(date, suite.id, court.id, slot)
          if Map.has_key?(bookings, key), do: nil, else: {court.id, slot}
        end)
      end)
    end
  end

  defp hourly_demand_series(bookings, suites) do
    max_slots_per_hour = total_courts(suites) * 2

    for hour <- 6..21 do
      used_slots =
        Enum.count(bookings, fn {_slot_key, booking} ->
          booking.type in [:booking, :blocked] and slot_hour(booking.slot_key) == hour
        end)

      %{
        hour: hour,
        used_slots: used_slots,
        pct: percentage(used_slots, max_slots_per_hour)
      }
    end
  end

  defp total_courts(suites), do: suites |> Enum.flat_map(& &1.courts) |> length()

  defp slot_hour(slot_key) do
    case String.split(slot_key, "|") do
      [_date, _suite, _court, time] ->
        case Time.from_iso8601(time) do
          {:ok, parsed} -> parsed.hour
          _ -> nil
        end

      _ ->
        nil
    end
  end

  defp percentage(_part, 0), do: 0
  defp percentage(part, total), do: round(part / total * 100)

  defp point_x(_index, total_points) when total_points <= 1, do: 0

  defp point_x(index, total_points) do
    Float.round(index / (total_points - 1) * 100, 2)
  end

  defp chart_line_points(series) do
    total_points = length(series)

    series
    |> Enum.with_index()
    |> Enum.map_join(" ", fn {point, index} ->
      x = point_x(index, total_points)
      y = 100 - point.pct
      "#{x},#{y}"
    end)
  end

  defp chart_area_path(series) do
    total_points = length(series)

    points =
      series
      |> Enum.with_index()
      |> Enum.map(fn {point, index} ->
        {point_x(index, total_points), 100 - point.pct}
      end)

    case points do
      [] ->
        "M0,100 L100,100 Z"

      [{x, y} | rest] ->
        rest_path = Enum.map_join(rest, " ", fn {px, py} -> "L#{px},#{py}" end)
        "M0,100 L#{x},#{y} #{rest_path} L100,100 Z"
    end
  end

  defp visible_suites(suites, selected_suite, show_all_suites) do
    if show_all_suites do
      suites
    else
      Enum.filter(suites, &(&1.id == selected_suite))
    end
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_scope={@current_scope}>
      <div class="page-shell" phx-hook="CelebrateBooking" id="client-shell">
        <header class="hero">
          <div>
            <p class="eyebrow">Tenis Čechie · Online rezervace</p>
            <h1>Rezervace kurtu za 30 sekund</h1>
            <p class="muted">
              Jednoduchý klientský pohled s jasnými pravidly a okamžitou dostupností.
            </p>
            <div class="hero-stats">
              <div
                class="stat-hero"
                phx-hook="ScoreTick"
                id="hero-bookings-count"
                data-target={@stats.bookings_count}
              >
                0
              </div>
              <span class="stat-label">rezervací pro vybraný den</span>
            </div>
            <div :if={@stats.available_slots > 0} class="urgency-tag">
              Zbývá {@stats.available_slots} volných slotů
            </div>
          </div>

          <div class="hero-art">
            <svg
              class="hero-svg"
              viewBox="0 0 200 140"
              aria-hidden="true"
              phx-hook="CourtDraw"
              id="client-hero-court-svg"
            >
              <rect
                x="10"
                y="10"
                width="180"
                height="120"
                rx="4"
                class="court-line"
                fill="none"
                stroke="currentColor"
                stroke-width="1.5"
              />
              <line
                x1="10"
                y1="70"
                x2="190"
                y2="70"
                class="court-line"
                stroke="currentColor"
                stroke-width="1"
              />
              <line
                x1="100"
                y1="10"
                x2="100"
                y2="130"
                class="court-line"
                stroke="currentColor"
                stroke-width="1"
              />
              <rect
                x="60"
                y="40"
                width="80"
                height="60"
                rx="2"
                class="court-line"
                fill="none"
                stroke="currentColor"
                stroke-width="0.8"
              />
              <line
                x1="60"
                y1="70"
                x2="140"
                y2="70"
                class="court-line"
                stroke="currentColor"
                stroke-width="0.8"
              />
            </svg>
            <div class="tennis-ball-dot" phx-hook="BallPhysics" id="client-hero-ball"></div>
          </div>
        </header>

        <nav class="context-nav" id="client-context-nav">
          <a href="#client-schedule">1. Výběr slotu</a>
          <a href="#client-booking-form">2. Kontakt</a>
          <a href="#client-booking-submit">3. Potvrď</a>
          <a href="#client-day-stats">Dnešní přehled</a>
          <a href="#client-schedule">Dostupnost</a>
          <a href="#client-rules">Pravidla</a>
        </nav>

        <section class="focus-strip" id="client-focus-strip">
          <article class="focus-card">
            <p class="focus-label">Vybraný slot</p>
            <p class="focus-value">
              {selected_slot_label(@suites, @selected_suite, @selected_court, @selected_time)}
            </p>
          </article>
          <article class="focus-card">
            <p class="focus-label">Odhad ceny</p>
            <p class="focus-value">{@selected_price_czk} CZK</p>
          </article>
          <article class="focus-card">
            <p class="focus-label">Volno dnes po 17:00</p>
            <p class="focus-value">{@focus_tonight_available} slotu</p>
          </article>
          <article class="focus-card">
            <p class="focus-label">Obsazenost dne</p>
            <p class="focus-value">{@stats.occupancy_pct}%</p>
          </article>
        </section>

        <section class="bento-grid" id="client-top-grid">
          <article
            class="bento-card"
            phx-hook="SpringReveal"
            id="client-suite-selection"
            data-stagger="0"
          >
            <h2>Výběr areálu</h2>
            <div class="suite-list">
              <%= for suite <- @suites do %>
                <% avail = @suite_avail[suite.id] %>
                <button
                  id={"suite-choice-#{suite.id}"}
                  class={"pill " <> if(@selected_suite == suite.id, do: "active", else: "")}
                  phx-click="select_suite"
                  phx-value-suite={suite.id}
                  type="button"
                >
                  <span>{suite.name}</span>
                  <span class="tiny">{avail.available}/{avail.total} volných</span>
                </button>
              <% end %>
            </div>
          </article>

          <article
            class="bento-card"
            phx-hook="SpringReveal"
            id="client-reservation-form"
            data-stagger="80"
          >
            <h2>Vaše rezervace</h2>
            <div class="step-flow" id="client-step-flow">
              <span class="step active">1 Výběr slotu</span>
              <span class="step active">2 Doplnění kontaktu</span>
              <span class="step">3 Finální potvrzení e-mailem</span>
            </div>
            <div class="quick-actions" id="client-quick-actions">
              <button
                id="client-next-available"
                class="btn-ghost"
                phx-click="pick_next_available"
                type="button"
              >
                Nejbližší volný slot
              </button>
            </div>
            <.form
              for={@booking_form}
              id="client-booking-form"
              phx-change="update_form"
              phx-submit="book"
              class="form-stack"
            >
              <.input field={@booking_form[:suite_id]} type="hidden" />
              <.input field={@booking_form[:court_id]} type="hidden" />
              <.input field={@booking_form[:start_time]} type="hidden" />

              <.input
                field={@booking_form[:date]}
                id="client-booking-date"
                label="Datum"
                type="date"
                required
              />

              <label>
                <span>Hala</span>
                <input
                  id="client-suite-display"
                  type="text"
                  value={suite_name(@suites, @selected_suite)}
                  readonly
                />
              </label>

              <label>
                <span>Kurt</span>
                <div class="courts" id="client-courts-inline">
                  <%= for court <- Enum.find(@suites, &(&1.id == @selected_suite)).courts do %>
                    <button
                      id={"client-court-choice-#{court.id}"}
                      type="button"
                      class={"pill " <> if(@selected_court == court.id, do: "active", else: "")}
                      phx-click="select_court"
                      phx-value-court={court.id}
                    >
                      {court.name}
                    </button>
                  <% end %>
                </div>
              </label>

              <label>
                <span>Start</span>
                <input
                  id="client-start-time-display"
                  type="text"
                  value={Time.to_string(@selected_time) |> String.slice(0, 5)}
                  readonly
                />
              </label>

              <.input
                field={@booking_form[:duration]}
                id="client-duration-select"
                type="select"
                label="Délka"
                options={Enum.map(Rules.allowed_durations(), &{"#{&1} min", to_string(&1)})}
                required
              />

              <.input
                field={@booking_form[:customer_name]}
                id="client-customer-name"
                type="text"
                label="Jméno"
                placeholder="Například Jan Novák"
                required
              />

              <.input
                field={@booking_form[:customer_email]}
                id="client-customer-email"
                type="email"
                label="Email"
                placeholder="jan@example.cz"
                required
              />

              <.input
                field={@booking_form[:notes]}
                id="client-customer-notes"
                type="textarea"
                label="Poznámka"
                rows="2"
                placeholder="Doplněk k rezervaci"
              />

              <button class="btn-primary" id="client-booking-submit" type="submit">
                Potvrdit rezervaci
              </button>
            </.form>
          </article>

          <article
            class="bento-card metrics"
            phx-hook="SpringReveal"
            id="client-day-stats"
            data-stagger="160"
          >
            <h2>Přehled dne</h2>
            <div class="metric-row">
              <div>
                <strong
                  phx-hook="ScoreTick"
                  id="client-bookings-counter"
                  data-target={@stats.bookings_count}
                >
                  {@stats.bookings_count}
                </strong>
                <span class="stat-label">rezervací</span>
              </div>
              <div>
                <strong
                  phx-hook="ScoreTick"
                  id="client-arrivals-counter"
                  data-target={@stats.arrived_count}
                >
                  {@stats.arrived_count}
                </strong>
                <span class="stat-label">dorazilo</span>
              </div>
              <div>
                <strong
                  phx-hook="ScoreTick"
                  id="client-available-counter"
                  data-target={@stats.available_slots}
                >
                  {@stats.available_slots}
                </strong>
                <span class="stat-label">volných slotů</span>
              </div>
            </div>
            <div class="progress-track">
              <div class="progress-fill" style={"width: #{@stats.occupancy_pct}%"}></div>
            </div>
            <span class="stat-label">{@stats.occupancy_pct}% obsazenost</span>

            <div class="chart-card client-demand-chart" id="client-demand-chart">
              <p class="focus-label">Vytíženost po hodinách</p>
              <svg class="area-chart" viewBox="0 0 100 100" preserveAspectRatio="none">
                <defs>
                  <linearGradient id="clientDemandFill" x1="0" y1="0" x2="0" y2="1">
                    <stop offset="0%" stop-color="#2d9e6a" stop-opacity="0.34" />
                    <stop offset="100%" stop-color="#2d9e6a" stop-opacity="0.06" />
                  </linearGradient>
                </defs>
                <line x1="0" y1="100" x2="100" y2="100" class="area-axis" />
                <path d={chart_area_path(@hourly_demand)} class="area-fill client-fill"></path>
                <polyline points={chart_line_points(@hourly_demand)} class="area-line client-line">
                </polyline>
                <%= for {point, index} <- Enum.with_index(@hourly_demand), rem(index, 3) == 0 do %>
                  <circle
                    cx={point_x(index, length(@hourly_demand))}
                    cy={100 - point.pct}
                    r="1.1"
                    class="area-dot client-dot"
                  />
                <% end %>
              </svg>
              <div class="chart-axis">
                <%= for {point, index} <- Enum.with_index(@hourly_demand), rem(index, 3) == 0 do %>
                  <span>{point.hour}:00</span>
                <% end %>
              </div>
            </div>
          </article>
        </section>

        <section class="bento-grid" id="client-rules-grid">
          <article
            class="bento-card span-full"
            phx-hook="SpringReveal"
            id="client-rules"
            data-stagger="220"
          >
            <h2>Pravidla rezervace</h2>
            <ul class="rules-list">
              <li :for={rule <- @rules}>{rule}</li>
            </ul>
            <p class="muted" id="client-contact-help">
              Potřebujete pomoc? Rezervace po telefonu: +420 602 352 578.
            </p>
          </article>
        </section>

        <section class="schedule" id="client-schedule">
          <div class="section-header">
            <h2>Dostupnost kurtu</h2>
            <div class="section-actions">
              <button
                type="button"
                class={"pill " <> if(not @show_all_suites, do: "active", else: "")}
                phx-click="toggle_suite_scope"
                phx-value-scope="selected"
              >
                Aktivní hala
              </button>
              <button
                type="button"
                class={"pill " <> if(@show_all_suites, do: "active", else: "")}
                phx-click="toggle_suite_scope"
                phx-value-scope="all"
              >
                Všechny haly
              </button>
              <.link class="link" navigate={~p"/admin/bookings"}>Admin + účetní pohled →</.link>
            </div>
          </div>

          <div class="block-hint" id="client-schedule-legend">
            <span class="badge available">Volný</span>
            <span class="badge booked">Obsazeno</span>
            <span class="badge blocked">Blokováno</span>
          </div>

          <%= for {suite, si} <- Enum.with_index(visible_suites(@suites, @selected_suite, @show_all_suites)) do %>
            <div
              class="suite-block"
              phx-hook="SpringReveal"
              id={"client-suite-#{suite.id}"}
              data-stagger={"#{320 + si * 80}"}
            >
              <div class="suite-header">
                <div>
                  <h3>{suite.name}</h3>
                </div>
              </div>

              <div class="grid-18 schedule-grid">
                <div class="time-col">
                  <div class="court-name">Čas</div>
                  <%= for slot <- @slots do %>
                    <div class="time-label">{slot |> Time.to_string() |> String.slice(0, 5)}</div>
                  <% end %>
                </div>

                <%= for court <- suite.courts do %>
                  <div class="court-col">
                    <div class="court-name">{court.name}</div>
                    <div class="slot-stack">
                      <%= for slot <- @slots do %>
                        <% key = Bookings.slot_key(@selected_date, suite.id, court.id, slot) %>
                        <% status = slot_status(@bookings, key) %>
                        <% is_selected =
                          suite.id == @selected_suite and court.id == @selected_court and
                            slot == @selected_time %>
                        <button
                          id={"client-slot-#{suite.id}-#{court.id}-#{slot |> Time.to_string() |> String.replace(":", "-")}"}
                          class={"slot " <> Atom.to_string(status) <> if(slot_arrived?(@bookings, key), do: " arrived", else: "") <> if(is_selected and status == :available, do: " selected", else: "")}
                          phx-click="select_time"
                          phx-value-time={Time.to_string(slot)}
                          phx-value-suite={suite.id}
                          phx-value-court={court.id}
                          disabled={status != :available}
                          type="button"
                          data-time={slot |> Time.to_string() |> String.slice(0, 5)}
                        >
                          <span>
                            <%= case status do %>
                              <% :available -> %>
                                Volný
                              <% :booked -> %>
                                Obsazeno
                              <% :blocked -> %>
                                Blokováno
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
    </Layouts.app>
    """
  end
end
