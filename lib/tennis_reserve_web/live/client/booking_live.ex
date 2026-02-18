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
      |> assign(:selection_active, true)
      |> assign(:selected_price_czk, Rules.price_for_duration(60))
      |> assign(:booking_params, booking_params)
      |> assign(:booking_form, to_form(booking_params, as: :booking))
      |> assign(:rules, Rules.rules_for_ui())
      |> assign_day()
      |> subscribe_day_topic(date)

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

  def handle_event("select_court", %{"court" => court_id} = payload, socket) do
    params =
      socket.assigns.booking_params
      |> maybe_put_suite(payload)
      |> Map.put("court_id", court_id)

    {:noreply, sync_booking_form(socket, params)}
  end

  def handle_event("pick_next_available", _params, socket) do
    date = socket.assigns.selected_date
    bookings = Bookings.list_day(date)
    duration = selected_duration_minutes(socket.assigns.booking_params)

    selection =
      earliest_available_for_date(
        bookings,
        date,
        socket.assigns.suites,
        socket.assigns.selected_suite,
        socket.assigns.slots,
        duration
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
         |> assign(:selection_active, true)
         |> put_flash(:info, "Vybrán nejbližší dostupný slot pro zvolené datum.")}

      nil ->
        {:noreply, put_flash(socket, :error, "Pro vybraný den není žádný volný slot.")}
    end
  end

  def handle_event("clear_selection", _params, socket) do
    params =
      socket.assigns.booking_params
      |> Map.put("duration", "60")

    {:noreply,
     socket
     |> sync_booking_form(params)
     |> assign(:selection_active, false)
     |> put_flash(:info, "Výběr času byl zrušen. Vyberte nový slot v kalendáři.")}
  end

  def handle_event(
        "select_range",
        %{
          "suite" => suite_id,
          "court" => court_id,
          "start_time" => start_time,
          "end_time" => end_time
        },
        socket
      ) do
    start_slot = parse_time(start_time)
    end_slot = parse_time(end_time)

    cond do
      is_nil(start_slot) or is_nil(end_slot) ->
        {:noreply, socket}

      true ->
        {range_start, range_end} = ordered_slot_range(start_slot, end_slot)
        duration = slot_range_duration_minutes(range_start, range_end)

        params =
          socket.assigns.booking_params
          |> Map.put("suite_id", suite_id)
          |> Map.put("court_id", court_id)
          |> Map.put("start_time", Time.to_string(range_start))
          |> Map.put("duration", Integer.to_string(duration))

        {:noreply, socket |> sync_booking_form(params) |> assign(:selection_active, true)}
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

    {:noreply, socket |> sync_booking_form(params) |> assign(:selection_active, true)}
  end

  def handle_event("book", %{"booking" => params}, socket) do
    merged = Map.merge(socket.assigns.booking_params, params)

    if socket.assigns.selection_active do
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
    else
      {:noreply, put_flash(socket, :error, "Nejprve vyberte čas rezervace.")}
    end
  end

  @impl true
  def handle_info({:bookings_changed, date, _payload}, socket) do
    if Date.compare(date, socket.assigns.selected_date) == :eq do
      {:noreply, assign_day(socket)}
    else
      {:noreply, socket}
    end
  end

  defp sync_booking_form(socket, params) do
    date = parse_date(params["date"]) || socket.assigns.selected_date
    bookings = Bookings.list_day(date)
    date_changed? = Date.compare(date, socket.assigns.selected_date) != :eq
    duration = normalize_duration(parse_duration(params["duration"]) || 60)

    suite_id =
      valid_suite_id(params["suite_id"], socket.assigns.suites) || socket.assigns.selected_suite

    suite = Enum.find(socket.assigns.suites, &(&1.id == suite_id))

    court_id =
      case valid_court_id(params["court_id"], suite) do
        nil -> suite.courts |> hd() |> Map.get(:id)
        value -> value
      end

    requested_time = parse_time(params["start_time"]) || socket.assigns.selected_time

    {resolved_suite, resolved_court, resolved_time} =
      cond do
        date_changed? ->
          earliest_available_for_date(
            bookings,
            date,
            socket.assigns.suites,
            suite_id,
            socket.assigns.slots,
            duration
          ) || {suite_id, court_id, requested_time}

        slot_range_available?(bookings, date, suite_id, court_id, requested_time, duration) ->
          {suite_id, court_id, requested_time}

        true ->
          case first_available_range_in_suite(
                 bookings,
                 date,
                 suite,
                 duration,
                 socket.assigns.slots,
                 requested_time
               ) do
            {next_court_id, next_time} -> {suite_id, next_court_id, next_time}
            nil -> nil
          end ||
            earliest_available_for_date(
              bookings,
              date,
              socket.assigns.suites,
              suite_id,
              socket.assigns.slots,
              duration
            ) || {suite_id, court_id, requested_time}
      end

    normalized =
      params
      |> Map.put("date", Date.to_iso8601(date))
      |> Map.put("suite_id", resolved_suite)
      |> Map.put("court_id", resolved_court)
      |> Map.put("start_time", Time.to_string(resolved_time))
      |> Map.put("duration", Integer.to_string(duration))

    socket
    |> assign(:selected_date, date)
    |> assign(:selected_suite, resolved_suite)
    |> assign(:selected_court, resolved_court)
    |> assign(:selected_time, resolved_time)
    |> assign(:selection_active, Map.get(socket.assigns, :selection_active, true))
    |> assign(
      :soonest_slot,
      earliest_available_for_date(
        bookings,
        date,
        socket.assigns.suites,
        resolved_suite,
        socket.assigns.slots,
        duration
      )
    )
    |> assign(:booking_params, normalized)
    |> assign(:booking_form, to_form(normalized, as: :booking))
    |> assign(:selected_price_czk, Rules.price_for_duration(duration))
  end

  defp maybe_refresh_day(socket, old_date) do
    if Date.compare(old_date, socket.assigns.selected_date) == :eq do
      socket
    else
      socket
      |> resubscribe_day_topic(old_date, socket.assigns.selected_date)
      |> assign_day()
    end
  end

  defp subscribe_day_topic(socket, date) do
    if connected?(socket) do
      Bookings.subscribe_day(date)
    end

    socket
  end

  defp resubscribe_day_topic(socket, old_date, new_date) do
    if connected?(socket) and Date.compare(old_date, new_date) != :eq do
      Bookings.unsubscribe_day(old_date)
      Bookings.subscribe_day(new_date)
    end

    socket
  end

  defp assign_day(socket) do
    date = socket.assigns.selected_date
    bookings = Bookings.list_day(date)
    stats = Bookings.day_stats(date)
    suites = socket.assigns.suites
    duration = selected_duration_minutes(socket.assigns.booking_params)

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
      soonest_slot:
        earliest_available_for_date(
          bookings,
          date,
          suites,
          socket.assigns.selected_suite,
          socket.assigns.slots,
          duration
        ),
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

  defp normalize_duration(minutes) when is_integer(minutes) do
    slot_minutes = Rules.slot_minutes()
    max_minutes = div(Time.diff(Rules.close_time(), Rules.open_time()), 60)
    bounded = max(minutes, slot_minutes)
    rounded = div(bounded + slot_minutes - 1, slot_minutes) * slot_minutes

    rounded
    |> min(max_minutes)
  end

  defp selected_duration_minutes(params) do
    params
    |> Map.get("duration")
    |> parse_duration()
    |> Kernel.||(60)
    |> normalize_duration()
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

  defp selected_slot_label(_suites, _suite_id, _court_id, nil), do: "Čas není vybrán"

  defp selected_slot_label(suites, suite_id, court_id, time) do
    "#{suite_name(suites, suite_id)} · #{court_name(suites, suite_id, court_id)} · #{slot_label(time)}"
  end

  defp slot_label(time), do: time |> Time.to_string() |> String.slice(0, 5)

  defp slot_window_label(time) do
    end_time = Time.add(time, Rules.slot_minutes() * 60, :second)
    "#{slot_label(time)} - #{slot_label(end_time)}"
  end

  defp booking_window_label(nil, _duration_value), do: "Vyberte čas v kalendáři."

  defp booking_window_label(start_time, duration_value) do
    duration = normalize_duration(parse_duration(duration_value) || 60)
    end_time = Time.add(start_time, duration * 60, :second)
    "#{slot_label(start_time)} - #{slot_label(end_time)} (#{duration} min)"
  end

  defp slot_in_selected_range?(_slot, nil, _duration_value), do: false

  defp slot_in_selected_range?(slot, start_time, duration_value) do
    duration = normalize_duration(parse_duration(duration_value) || 60)
    offset_seconds = Time.diff(slot, start_time)
    duration_seconds = duration * 60

    offset_seconds >= 0 and offset_seconds < duration_seconds and
      rem(offset_seconds, Rules.slot_minutes() * 60) == 0
  end

  defp slot_status_label(:available), do: "Volný"
  defp slot_status_label(:booked), do: "Obsazeno"
  defp slot_status_label(:blocked), do: "Blokováno"
  defp slot_status_label(_status), do: "Obsazeno"

  defp soonest_slot?(soonest_slot, suite_id, court_id, slot) do
    case soonest_slot do
      {^suite_id, ^court_id, ^slot} -> true
      _ -> false
    end
  end

  defp soonest_slot_label(_suites, nil), do: "Pro vybraný den není volný slot."

  defp soonest_slot_label(suites, {suite_id, court_id, slot}) do
    selected_slot_label(suites, suite_id, court_id, slot)
  end

  defp maybe_put_suite(params, %{"suite" => suite_id}), do: Map.put(params, "suite_id", suite_id)
  defp maybe_put_suite(params, _payload), do: params

  defp ordered_slot_range(slot_a, slot_b) do
    if Time.compare(slot_a, slot_b) in [:lt, :eq], do: {slot_a, slot_b}, else: {slot_b, slot_a}
  end

  defp slot_range_duration_minutes(start_slot, end_slot) do
    slot_minutes = Rules.slot_minutes()
    div(Time.diff(end_slot, start_slot), 60) + slot_minutes
  end

  defp slot_fits_duration?(start_time, duration_minutes) do
    end_time = Time.add(start_time, duration_minutes * 60, :second)
    Time.compare(end_time, Rules.close_time()) in [:lt, :eq]
  end

  defp slot_range_available?(bookings, date, suite_id, court_id, start_time, duration_minutes) do
    slot_minutes = Rules.slot_minutes()

    cond do
      duration_minutes < slot_minutes ->
        false

      rem(duration_minutes, slot_minutes) != 0 ->
        false

      not slot_fits_duration?(start_time, duration_minutes) ->
        false

      true ->
        slot_count = div(duration_minutes, slot_minutes)

        Enum.all?(0..(slot_count - 1), fn offset ->
          slot_time = Time.add(start_time, offset * slot_minutes * 60, :second)
          key = Bookings.slot_key(date, suite_id, court_id, slot_time)
          not Map.has_key?(bookings, key)
        end)
    end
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

  defp earliest_available_for_date(
         bookings,
         date,
         suites,
         preferred_suite_id,
         slots,
         duration_minutes
       ) do
    preferred_suite = Enum.find(suites, &(&1.id == preferred_suite_id))

    case first_available_range_in_suite(bookings, date, preferred_suite, duration_minutes, slots) do
      {court_id, slot} -> {preferred_suite_id, court_id, slot}
      nil -> first_available_range_any_suite(bookings, date, suites, duration_minutes, slots)
    end
  end

  defp first_available_range_any_suite(bookings, date, suites, duration_minutes, slots) do
    Enum.find_value(suites, fn suite ->
      case first_available_range_in_suite(bookings, date, suite, duration_minutes, slots) do
        nil -> nil
        {court_id, slot} -> {suite.id, court_id, slot}
      end
    end)
  end

  defp first_available_slot_any_suite(bookings, date, suites, slots) do
    first_available_range_any_suite(bookings, date, suites, 60, slots)
  end

  defp first_available_range_in_suite(
         bookings,
         date,
         suite,
         duration_minutes,
         slots,
         from_time \\ nil
       ) do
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
          if slot_range_available?(bookings, date, suite.id, court.id, slot, duration_minutes) do
            {court.id, slot}
          else
            nil
          end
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

  defp visible_suites(suites, selected_suite) do
    Enum.filter(suites, &(&1.id == selected_suite))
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
          <a href="#client-schedule">1. Datum a čas</a>
          <a href="#client-suite-selection">2. Areál</a>
          <a href="#client-booking-form">3. Kontakt</a>
          <a href="#client-rules">Podmínky</a>
          <a href="#client-day-stats">Přehled dne</a>
        </nav>

        <div class="section-divider" id="client-divider-overview" role="presentation">
          <span>Přehled dne</span>
        </div>

        <section class="focus-strip" id="client-focus-strip">
          <article class="focus-card">
            <p class="focus-label">Vybraný čas</p>
            <p class="focus-value">
              {selected_slot_label(
                @suites,
                @selected_suite,
                @selected_court,
                if(@selection_active, do: @selected_time, else: nil)
              )}
            </p>
          </article>
          <article class="focus-card">
            <p class="focus-label">Cena za hodinu</p>
            <p class="focus-value">{@selected_price_czk} CZK</p>
          </article>
          <article class="focus-card">
            <p class="focus-label">Volno dnes po 17:00</p>
            <p class="focus-value">{@focus_tonight_available} slotů</p>
          </article>
          <article class="focus-card">
            <p class="focus-label">Obsazenost dne</p>
            <p class="focus-value">{@stats.occupancy_pct}%</p>
          </article>
        </section>

        <div class="section-divider" id="client-divider-sales" role="presentation">
          <span>Rychlá rezervace</span>
        </div>

        <section
          class="sales-panel bento-card span-full"
          id="client-sales-panel"
          phx-hook="SpringReveal"
          data-stagger="20"
        >
          <div class="sales-header">
            <div>
              <h2>Rychlá rezervace</h2>
              <p class="muted" id="client-sales-help">
                Postup: zvolte datum a čas, vyplňte kontakt a potvrďte.
              </p>
            </div>
            <a
              id="client-sales-cta"
              class="btn btn-primary"
              href="#client-schedule-date"
            >
              1) Vybrat datum
            </a>
          </div>

          <div
            class="stats stats-vertical lg:stats-horizontal shadow sales-stats"
            id="client-sales-stats"
            tabindex="0"
            aria-label="Přehled rychlých statistik rezervací"
          >
            <div class="stat">
              <div class="stat-title">Rezervací dnes</div>
              <div class="stat-value text-2xl">{@stats.bookings_count}</div>
              <div class="stat-desc">živá poptávka klientů</div>
            </div>
            <div class="stat">
              <div class="stat-title">Volno po 17:00</div>
              <div class="stat-value text-2xl">{@focus_tonight_available}</div>
              <div class="stat-desc">rychle mizí večerní sloty</div>
            </div>
            <div class="stat">
              <div class="stat-title">Doporučený slot</div>
              <div class="stat-value text-lg">
                {selected_slot_label(
                  @suites,
                  @selected_suite,
                  @selected_court,
                  if(@selection_active, do: @selected_time, else: nil)
                )}
              </div>
              <div class="stat-desc">nejrychlejší cesta k potvrzení</div>
            </div>
          </div>

          <div class="alert sales-alert" id="client-sales-alert" role="status">
            <.icon name="hero-bolt" class="w-5 h-5" />
            <span>
              Dnes už rezervovalo {@stats.bookings_count} hráčů. Klikněte na volný čas co nejdřív.
            </span>
          </div>

          <div class="sales-badges" id="client-sales-badges">
            <span class="badge badge-outline">Bez registrace</span>
            <span class="badge badge-outline">Potvrzení e-mailem ihned</span>
            <span class="badge badge-outline">Telefonická pomoc na recepci</span>
          </div>
        </section>

        <div class="section-divider" id="client-divider-calendar" role="presentation">
          <span>Kalendář dostupnosti</span>
        </div>

        <section
          class="schedule"
          id="client-schedule"
          phx-hook="SlotRangePicker"
          data-slot-minutes={Rules.slot_minutes()}
        >
          <div class="section-header">
            <div>
              <h2>1. Vyberte datum a čas</h2>
              <p class="muted calendar-note" id="client-calendar-note">
                Nejprve vyberte datum. Potom klikněte nebo táhněte přes zelené sloty pro výběr rozsahu.
              </p>
            </div>
            <div class="section-actions">
              <.form for={@booking_form} id="client-schedule-date-form" phx-change="update_form">
                <.input
                  field={@booking_form[:date]}
                  id="client-schedule-date"
                  type="date"
                  label="Datum rezervace"
                  required
                />
              </.form>
              <button
                id="client-find-by-date"
                type="button"
                class="btn-ghost cta-physics"
                phx-click="pick_next_available"
                phx-hook="CTAImpulse"
              >
                Najít nejbližší volno pro zvolené datum
              </button>
              <button
                id="client-clear-selection"
                type="button"
                class="btn-ghost"
                phx-click="clear_selection"
                disabled={not @selection_active}
              >
                Zrušit výběr času
              </button>
              <.link class="link" navigate={~p"/admin/bookings"}>Admin + účetní pohled →</.link>
            </div>
          </div>

          <div class="schedule-status-row" id="client-schedule-status-row">
            <p class="soonest-info" id="client-soonest-info">
              Nejbližší volno: {soonest_slot_label(@suites, @soonest_slot)}
            </p>
            <button
              id="client-clear-selection-inline"
              type="button"
              class="btn-ghost btn-inline-clear"
              phx-click="clear_selection"
              disabled={not @selection_active}
            >
              Zrušit výběr
            </button>
          </div>

          <div class="block-hint calendar-legend" id="client-schedule-legend">
            <span class="badge soonest">Nejbližší volno</span>
            <span class="badge available">Volný</span>
            <span class="badge booked">Obsazeno</span>
            <span class="badge blocked">Blokováno</span>
            <span class="badge selected">Vybraný slot</span>
            <span class="badge selected-court">Vybraný kurt</span>
          </div>

          <%= for {suite, si} <- Enum.with_index(visible_suites(@suites, @selected_suite)) do %>
            <% suite_active = suite.id == @selected_suite %>
            <div
              class={[
                "suite-block",
                "client-calendar-suite",
                suite_active && "is-active-suite"
              ]}
              phx-hook="SpringReveal"
              id={"client-suite-#{suite.id}"}
              data-stagger={"#{320 + si * 80}"}
            >
              <div class="suite-header client-suite-header">
                <div>
                  <h3>{suite.name}</h3>
                  <p class="muted">
                    Vyberte kurt v hlavičce sloupce nebo rovnou klikněte na volný slot.
                  </p>
                </div>
                <div class="suite-pills" id={"client-suite-courts-#{suite.id}"}>
                  <%= for court <- suite.courts do %>
                    <% court_active = suite_active and @selected_court == court.id %>
                    <button
                      id={"client-court-tab-#{suite.id}-#{court.id}"}
                      type="button"
                      class={["calendar-court-tab", court_active && "active"]}
                      phx-click="select_court"
                      phx-value-suite={suite.id}
                      phx-value-court={court.id}
                    >
                      <span>{court.name}</span>
                      <span class="tiny">{if(court_active, do: "vybraný", else: "zvolit")}</span>
                    </button>
                  <% end %>
                </div>
              </div>

              <div
                class="calendar-shell"
                id={"client-calendar-shell-#{suite.id}"}
                tabindex="0"
                aria-label={"Horizontální kalendář dostupnosti pro #{suite.name}"}
              >
                <div
                  class="calendar-grid"
                  id={"client-schedule-calendar-#{suite.id}"}
                  style={"--calendar-courts: #{length(suite.courts)}"}
                >
                  <div class="calendar-corner">Čas</div>
                  <%= for court <- suite.courts do %>
                    <% court_active = suite_active and @selected_court == court.id %>
                    <button
                      id={"client-calendar-court-#{suite.id}-#{court.id}"}
                      type="button"
                      class={["calendar-column-head", court_active && "active"]}
                      phx-click="select_court"
                      phx-value-suite={suite.id}
                      phx-value-court={court.id}
                    >
                      <span>{court.name}</span>
                      <span class="tiny">
                        {if(court_active, do: "vybraný kurt", else: "nastavit jako výchozí")}
                      </span>
                    </button>
                  <% end %>

                  <%= for slot <- @slots do %>
                    <div class={[
                      "calendar-time-label",
                      (suite_active and slot == @selected_time) && "active"
                    ]}>
                      <strong>{slot_label(slot)}</strong>
                      <span>{slot_window_label(slot)}</span>
                    </div>

                    <%= for court <- suite.courts do %>
                      <% key = Bookings.slot_key(@selected_date, suite.id, court.id, slot) %>
                      <% status = slot_status(@bookings, key) %>
                      <% court_active = suite_active and @selected_court == court.id %>
                      <% is_selected =
                        @selection_active and suite_active and court_active and slot == @selected_time %>
                      <% is_soonest = soonest_slot?(@soonest_slot, suite.id, court.id, slot) %>
                      <% in_selected_range =
                        @selection_active and suite_active and court_active and
                          slot_in_selected_range?(slot, @selected_time, @booking_params["duration"]) %>
                      <button
                        id={"client-slot-#{suite.id}-#{court.id}-#{slot |> Time.to_string() |> String.replace(":", "-")}"}
                        class={[
                          "calendar-slot",
                          "status-" <> Atom.to_string(status),
                          slot_arrived?(@bookings, key) && "arrived",
                          is_soonest && "soonest-slot",
                          court_active && "selected-court",
                          in_selected_range && "selected-range",
                          (in_selected_range and is_selected) && "selected-range-start",
                          (is_selected and status == :available) && "selected"
                        ]}
                        phx-click="select_time"
                        phx-value-time={Time.to_string(slot)}
                        phx-value-suite={suite.id}
                        phx-value-court={court.id}
                        disabled={status != :available}
                        type="button"
                        data-time={Time.to_string(slot)}
                        data-suite={suite.id}
                        data-court={court.id}
                        data-minute-of-day={slot.hour * 60 + slot.minute}
                      >
                        <span :if={is_soonest} class="slot-soonest-tag">Nejbližší</span>
                        <span class="slot-window">{slot_window_label(slot)}</span>
                        <span class="slot-status">
                          {if(is_soonest and status == :available,
                            do: "Nejbližší volno",
                            else: slot_status_label(status)
                          )}
                        </span>
                      </button>
                    <% end %>
                  <% end %>
                </div>
              </div>
            </div>
          <% end %>
        </section>

        <div class="section-divider" id="client-divider-booking" role="presentation">
          <span>Výběr areálu + kontakt</span>
        </div>

        <section class="bento-grid" id="client-top-grid">
          <article
            class="bento-card"
            phx-hook="SpringReveal"
            id="client-suite-selection"
            data-stagger="0"
          >
            <h2>2. Vyberte areál</h2>
            <p class="suite-selection-help" id="client-suite-help">
              Klikněte na jedno místo. Tmavé tlačítko je aktuálně vybrané.
            </p>
            <div class="suite-list">
              <%= for suite <- @suites do %>
                <% avail = @suite_avail[suite.id] %>
                <% selected_suite? = @selected_suite == suite.id %>
                <button
                  id={"suite-choice-#{suite.id}"}
                  class={["pill", "suite-choice-pill", selected_suite? && "active"]}
                  phx-click="select_suite"
                  phx-value-suite={suite.id}
                  aria-pressed={if(selected_suite?, do: "true", else: "false")}
                  type="button"
                >
                  <span class="suite-choice-title">
                    {if(selected_suite?, do: "Vybráno: #{suite.name}", else: "Vybrat: #{suite.name}")}
                  </span>
                  <span class="tiny suite-choice-meta">
                    {if(selected_suite?,
                      do: "Tohle je aktuální volba",
                      else: "#{avail.available}/#{avail.total} volných časů dnes"
                    )}
                  </span>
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
            <h2>3. Vyplňte kontakt a potvrďte</h2>
            <div class="step-flow" id="client-step-flow">
              <span class="step active">1 Datum a čas</span>
              <span class="step active">2 Kontakt</span>
              <span class="step">3 Potvrzení e-mailem</span>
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
                  value={
                    if(@selection_active,
                      do: Time.to_string(@selected_time) |> String.slice(0, 5),
                      else: "—"
                    )
                  }
                  readonly
                />
              </label>

              <.input
                field={@booking_form[:duration]}
                id="client-duration-minutes"
                type="number"
                label="Délka (minuty)"
                min={Rules.slot_minutes()}
                step={Rules.slot_minutes()}
                required
              />
              <p class="tiny" id="client-duration-hint">
                Můžete zadat libovolné minuty, systém délku automaticky zaokrouhlí nahoru na 30 minut.
              </p>
              <p class="tiny" id="client-booking-window">
                Rozsah rezervace: {booking_window_label(
                  if(@selection_active, do: @selected_time, else: nil),
                  @booking_params["duration"]
                )}
              </p>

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

              <button
                class="btn-primary cta-physics"
                id="client-booking-submit"
                phx-hook="CTAImpulse"
                type="submit"
                disabled={not @selection_active}
              >
                Potvrdit rezervaci
              </button>
              <p :if={not @selection_active} class="tiny" id="client-select-time-required">
                Nejprve vyberte čas v kalendáři.
              </p>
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

        <div class="section-divider" id="client-divider-rules" role="presentation">
          <span>Pravidla a podmínky</span>
        </div>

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
      </div>
    </Layouts.app>
    """
  end
end
