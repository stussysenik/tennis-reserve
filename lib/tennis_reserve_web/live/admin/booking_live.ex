defmodule TennisReserveWeb.Admin.BookingLive do
  use TennisReserveWeb, :live_view

  alias TennisReserve.Bookings

  @impl true
  def mount(_params, _session, socket) do
    date = Date.utc_today()
    first_suite = Bookings.suites() |> hd()

    socket =
      socket
      |> assign(:current_scope, :admin)
      |> assign(:page_title, "Admin + Účetní přehled")
      |> assign(:suites, Bookings.suites())
      |> assign(:slots, Bookings.slot_times())
      |> assign(:selected_suite, first_suite.id)
      |> assign(:show_all_suites, false)
      |> assign(:selected_date, date)
      |> assign(:filters_form, to_form(%{"date" => Date.to_iso8601(date)}, as: :filters))
      |> assign_day()
      |> subscribe_day_topic(date)

    {:ok, socket}
  end

  @impl true
  def handle_event("change_date", %{"filters" => %{"date" => date_str}}, socket) do
    case Date.from_iso8601(date_str) do
      {:ok, date} ->
        old_date = socket.assigns.selected_date

        socket =
          socket
          |> assign(:selected_date, date)
          |> assign(:filters_form, to_form(%{"date" => Date.to_iso8601(date)}, as: :filters))
          |> resubscribe_day_topic(old_date, date)
          |> assign_day()

        {:noreply, socket}

      _ ->
        {:noreply, put_flash(socket, :error, "Neplatné datum")}
    end
  end

  def handle_event("select_suite", %{"suite" => suite_id}, socket) do
    {:noreply, assign(socket, :selected_suite, suite_id)}
  end

  def handle_event("toggle_suite_scope", %{"scope" => scope}, socket) do
    {:noreply, assign(socket, :show_all_suites, scope == "all")}
  end

  def handle_event(
        "toggle_block",
        %{"suite" => suite_id, "court" => court_id, "time" => time},
        socket
      ) do
    date = socket.assigns.selected_date
    start_time = parse_time(time)
    end_time = Time.add(start_time, 30 * 60, :second)

    key = Bookings.slot_key(date, suite_id, court_id, start_time)

    socket =
      case Map.get(socket.assigns.bookings, key) do
        %{type: :blocked} ->
          case Bookings.unblock_slot(%{
                 date: date,
                 suite_id: suite_id,
                 court_id: court_id,
                 start_time: start_time
               }) do
            :ok -> assign_day(socket)
            {:error, _} -> put_flash(socket, :error, "Slot nelze odblokovat")
          end

        %{type: :booking} ->
          put_flash(socket, :error, "Obsazený slot nelze blokovat")

        _ ->
          case Bookings.block_slot(%{
                 date: date,
                 suite_id: suite_id,
                 court_id: court_id,
                 start_time: start_time,
                 end_time: end_time,
                 customer_name: "Admin Block",
                 notes: "Operational lock"
               }) do
            {:ok, _} -> assign_day(socket)
            {:error, _} -> put_flash(socket, :error, "Slot nelze zablokovat")
          end
      end

    {:noreply, socket}
  end

  def handle_event(
        "set_attendance",
        %{"suite" => suite_id, "court" => court_id, "time" => time, "status" => status},
        socket
      ) do
    date = socket.assigns.selected_date
    start_time = parse_time(time)

    attendance_status =
      case status do
        "arrived" -> :arrived
        "no_show" -> :no_show
        _ -> :unknown
      end

    case Bookings.mark_attendance(
           %{date: date, suite_id: suite_id, court_id: court_id, start_time: start_time},
           attendance_status
         ) do
      {:ok, _} -> {:noreply, assign_day(socket)}
      {:error, _} -> {:noreply, put_flash(socket, :error, "Nepodařilo se uložit docházku")}
    end
  end

  def handle_event(
        "set_payment",
        %{"suite" => suite_id, "court" => court_id, "time" => time, "status" => status},
        socket
      ) do
    date = socket.assigns.selected_date
    start_time = parse_time(time)
    payment_status = if(status == "paid", do: :paid, else: :pending)

    case Bookings.mark_payment(
           %{date: date, suite_id: suite_id, court_id: court_id, start_time: start_time},
           payment_status
         ) do
      {:ok, _} -> {:noreply, assign_day(socket)}
      {:error, _} -> {:noreply, put_flash(socket, :error, "Nepodařilo se uložit platbu")}
    end
  end

  def handle_event(
        "cancel_booking",
        %{"suite" => suite_id, "court" => court_id, "time" => time},
        socket
      ) do
    date = socket.assigns.selected_date
    start_time = parse_time(time)

    case Bookings.cancel_booking(%{
           date: date,
           suite_id: suite_id,
           court_id: court_id,
           start_time: start_time
         }) do
      :ok ->
        {:noreply, socket |> assign_day() |> put_flash(:info, "Rezervace byla zrušena.")}

      {:error, _} ->
        {:noreply, put_flash(socket, :error, "Rezervaci se nepodařilo zrušit.")}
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

  defp assign_day(socket) do
    date = socket.assigns.selected_date

    snapshot = Bookings.bookkeeping_snapshot(date)
    booking_rows = Enum.filter(snapshot.ledger, &(&1.type == :booking))
    checkin_queue = Enum.filter(booking_rows, &(&1.attendance_status == :unknown))
    cash_queue = Enum.filter(booking_rows, &(&1.payment_status == :pending))

    assign(socket,
      bookings: Bookings.list_day(date),
      bookings_list: snapshot.ledger,
      checkin_queue: Enum.sort_by(checkin_queue, &{&1.start_time, &1.suite_id, &1.court_id}),
      cash_queue: Enum.sort_by(cash_queue, &{&1.start_time, &1.suite_id, &1.court_id}),
      stats: snapshot.stats,
      average_ticket_czk: snapshot.average_ticket_czk,
      total_booking_value_czk: snapshot.total_booking_value_czk,
      accounting_mix: accounting_mix(snapshot.stats),
      hourly_load: hourly_load_series(Bookings.list_day(date), Bookings.suites())
    )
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
      _ -> :booked
    end
  end

  defp slot_attendance_class(bookings, key) do
    case Map.get(bookings, key) do
      %{attendance_status: :arrived} -> " arrived"
      %{attendance_status: :no_show} -> " no-show"
      _ -> ""
    end
  end

  defp attendance_label(status) do
    case status do
      :arrived -> "Dorazil"
      :no_show -> "Nedorazil"
      _ -> "Nepotvrzeno"
    end
  end

  defp payment_label(status) do
    if status == :paid, do: "Platba: Zaplaceno", else: "Platba: Čeká na platbu"
  end

  defp created_at_label(%DateTime{} = created_at) do
    created_at
    |> DateTime.to_time()
    |> Time.to_string()
    |> String.slice(0, 5)
  end

  defp created_at_label(_), do: "n/a"

  defp hourly_load_series(bookings, suites) do
    max_slots_per_hour = total_courts(suites) * 2

    for hour <- 6..21 do
      booked_slots =
        Enum.count(bookings, fn {_slot_key, booking} ->
          booking.type == :booking and slot_hour(booking.slot_key) == hour
        end)

      %{
        hour: hour,
        booked_slots: booked_slots,
        pct: percentage(booked_slots, max_slots_per_hour)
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

  defp accounting_mix(stats) do
    total = max(stats.expected_revenue_czk, 1)

    [
      %{
        id: "paid",
        label: "Zaplaceno",
        value: stats.paid_revenue_czk,
        pct: percentage(stats.paid_revenue_czk, total)
      },
      %{
        id: "pending",
        label: "Čeká úhrada",
        value: stats.pending_revenue_czk,
        pct: percentage(stats.pending_revenue_czk, total)
      }
    ]
  end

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
      <div class="page-shell" id="admin-shell">
        <header class="hero admin-hero" id="admin-top-hero">
          <div>
            <p class="eyebrow">Tenis Čechie · Admin + účetní pohled</p>
            <h1>Denní správa rezervací a plateb</h1>
            <p class="muted">
              Jedna stránka pro docházku, platby, blokace kurtů a export.
            </p>
            <div class="admin-stats">
              <div>
                <span
                  class="stat-hero-sm"
                  phx-hook="ScoreTick"
                  id="admin-bookings-count"
                  data-target={@stats.bookings_count}
                >
                  {@stats.bookings_count}
                </span>
                <span class="stat-label">rezervace</span>
              </div>
              <div>
                <span
                  class="stat-hero-sm"
                  phx-hook="ScoreTick"
                  id="admin-expected-revenue"
                  data-target={@stats.expected_revenue_czk}
                >
                  {@stats.expected_revenue_czk}
                </span>
                <span class="stat-label">čekaný příjem CZK</span>
              </div>
              <div>
                <span
                  class="stat-hero-sm"
                  phx-hook="ScoreTick"
                  id="admin-pending-revenue"
                  data-target={@stats.pending_revenue_czk}
                >
                  {@stats.pending_revenue_czk}
                </span>
                <span class="stat-label">k inkasu CZK</span>
              </div>
            </div>
          </div>

          <div class="admin-actions" id="admin-actions">
            <.form for={@filters_form} id="admin-date-filter" phx-change="change_date">
              <.input
                field={@filters_form[:date]}
                id="admin-selected-date"
                label="Datum"
                type="date"
                required
              />
            </.form>

            <.link
              class="btn-ghost"
              id="admin-export-day-link"
              href={~p"/admin/bookings/export?scope=day&date=#{Date.to_iso8601(@selected_date)}"}
            >
              Export dne CSV
            </.link>

            <.link
              class="btn-ghost"
              id="admin-export-all-link"
              href={~p"/admin/bookings/export?scope=all"}
            >
              Export všeho CSV
            </.link>

            <.form for={%{}} as={:logout} method="delete" action={~p"/admin/logout"}>
              <button class="btn-ghost" id="admin-logout" type="submit">Odhlásit</button>
            </.form>
          </div>
        </header>

        <nav class="context-nav" id="admin-context-nav">
          <a href="#admin-checkin-queue">1. Docházka</a>
          <a href="#admin-ledger-list">2. Platby</a>
          <a href="#admin-kpi-card">3. Přehled</a>
          <a href="#admin-schedule-grid">4. Plán kurtů</a>
          <a href="#admin-actions">Exporty</a>
        </nav>

        <div class="section-divider" id="admin-divider-overview" role="presentation">
          <span>Rychlý denní přehled</span>
        </div>

        <section class="focus-strip admin-focus-strip" id="admin-focus-strip">
          <article class="focus-card attention">
            <p class="focus-label">Čeká potvrzení docházky</p>
            <p class="focus-value">{@stats.unknown_attendance_count}</p>
          </article>
          <article class="focus-card">
            <p class="focus-label">Nedorazil dnes</p>
            <p class="focus-value">{@stats.no_show_count}</p>
          </article>
          <article class="focus-card">
            <p class="focus-label">Neuhrazené rezervace</p>
            <p class="focus-value">{@stats.pending_count}</p>
          </article>
          <article class="focus-card attention">
            <p class="focus-label">K inkasu</p>
            <p class="focus-value">{@stats.pending_revenue_czk} CZK</p>
          </article>
        </section>

        <div class="section-divider" id="admin-divider-guide" role="presentation">
          <span>Operační postup</span>
        </div>

        <section class="bento-grid" id="admin-quick-guide-grid">
          <article class="bento-card span-full" phx-hook="SpringReveal" id="admin-quick-guide">
            <h2>Rychlý postup (90 sekund)</h2>
            <ul class="rules-list admin-guide-list">
              <li>
                Nejdřív potvrďte docházku: <strong>Dorazil</strong> nebo <strong>Nedorazil</strong>.
              </li>
              <li>Potom potvrďte platby: tlačítkem <strong>Označit zaplaceno</strong>.</li>
              <li>Na konci dne stáhněte CSV vpravo nahoře.</li>
              <li>
                <strong>Jedna pravda:</strong>
                klient i admin pracují nad stejnými rezervacemi v reálném čase.
              </li>
            </ul>
          </article>
        </section>

        <section class="sync-banner" id="admin-source-truth" role="status">
          <p>
            Synchronizace: každá změna rezervace se propíše okamžitě do klientského i admin pohledu.
          </p>
          <p>
            Neměnné jádro rezervace: ID a původní čas zůstávají, upravujete pouze stavy (docházka/platba).
          </p>
        </section>

        <div class="section-divider" id="admin-divider-booking" role="presentation">
          <span>Docházka a finance</span>
        </div>

        <section class="bento-grid admin-grid" id="admin-bookkeeping-grid">
          <article class="bento-card" phx-hook="SpringReveal" id="admin-ledger-card">
            <h2>Docházka a platby</h2>
            <div class="queue-grid" id="admin-checkin-queue">
              <section class="queue-card">
                <h3>Kdo dorazil?</h3>
                <p class="muted">Nejdříve potvrďte, kdo dorazil.</p>
                <div class="queue-list">
                  <%= if @checkin_queue == [] do %>
                    <p class="muted">Všechny rezervace mají stav docházky.</p>
                  <% else %>
                    <%= for booking <- Enum.take(@checkin_queue, 8) do %>
                      <div class="queue-row" id={"checkin-queue-#{booking.id}"}>
                        <div>
                          <strong>{booking.customer_name || "Host"}</strong>
                          <span>
                            {Time.to_string(booking.start_time) |> String.slice(0, 5)} · {booking.suite_name}
                          </span>
                        </div>
                        <div class="pill-row">
                          <button
                            class="pill"
                            phx-click="set_attendance"
                            phx-value-suite={booking.suite_id}
                            phx-value-court={booking.court_id}
                            phx-value-time={Time.to_string(booking.start_time)}
                            phx-value-status="arrived"
                            type="button"
                          >
                            Dorazil
                          </button>
                          <button
                            class="pill"
                            phx-click="set_attendance"
                            phx-value-suite={booking.suite_id}
                            phx-value-court={booking.court_id}
                            phx-value-time={Time.to_string(booking.start_time)}
                            phx-value-status="no_show"
                            type="button"
                          >
                            Nedorazil
                          </button>
                        </div>
                      </div>
                    <% end %>
                  <% end %>
                </div>
              </section>

              <section class="queue-card">
                <h3>Fronta plateb</h3>
                <p class="muted">Hotovost, která stále čeká na zapsání.</p>
                <div class="queue-list">
                  <%= if @cash_queue == [] do %>
                    <p class="muted">Všechny rezervace jsou uhrazené.</p>
                  <% else %>
                    <%= for booking <- Enum.take(@cash_queue, 8) do %>
                      <div class="queue-row" id={"cash-queue-#{booking.id}"}>
                        <div>
                          <strong>{booking.customer_name || "Host"}</strong>
                          <span>
                            {booking.total_price_czk} CZK · {Time.to_string(booking.start_time)
                            |> String.slice(0, 5)}
                          </span>
                        </div>
                        <button
                          class="pill payment pending"
                          phx-click="set_payment"
                          phx-value-suite={booking.suite_id}
                          phx-value-court={booking.court_id}
                          phx-value-time={Time.to_string(booking.start_time)}
                          phx-value-status="paid"
                          type="button"
                        >
                          Označit zaplaceno
                        </button>
                      </div>
                    <% end %>
                  <% end %>
                </div>
              </section>
            </div>

            <div class="ledger" id="admin-ledger-list">
              <%= if Enum.filter(@bookings_list, &(&1.type == :booking)) == [] do %>
                <p class="muted">Pro vybrané datum nejsou rezervace.</p>
              <% else %>
                <%= for booking <- Enum.filter(@bookings_list, &(&1.type == :booking)) do %>
                  <div
                    class={"ledger-row " <> if(booking.attendance_status == :arrived, do: "arrived", else: "") <> if(booking.attendance_status == :no_show, do: " no-show", else: "")}
                    id={"ledger-booking-#{booking.id}"}
                  >
                    <div>
                      <strong>{booking.customer_name || "Host"}</strong>
                      <span>
                        {booking.suite_name} · {booking.court_name} · {Time.to_string(
                          booking.start_time
                        )
                        |> String.slice(0, 5)}
                      </span>
                      <span>
                        Stav docházky: {attendance_label(booking.attendance_status)} · Cena: {booking.total_price_czk} CZK
                      </span>
                      <span>
                        ID: {booking.id} · Vytvořeno: {created_at_label(booking.created_at)} · Zdroj: {booking.source}
                      </span>
                    </div>

                    <div class="ledger-meta">
                      <div class="pill-row">
                        <button
                          id={"attend-arrived-#{booking.id}"}
                          class={"pill " <> if(booking.attendance_status == :arrived, do: "active", else: "")}
                          phx-click="set_attendance"
                          phx-value-suite={booking.suite_id}
                          phx-value-court={booking.court_id}
                          phx-value-time={Time.to_string(booking.start_time)}
                          phx-value-status="arrived"
                          type="button"
                        >
                          Dorazil
                        </button>
                        <button
                          id={"attend-noshow-#{booking.id}"}
                          class={"pill " <> if(booking.attendance_status == :no_show, do: "active", else: "")}
                          phx-click="set_attendance"
                          phx-value-suite={booking.suite_id}
                          phx-value-court={booking.court_id}
                          phx-value-time={Time.to_string(booking.start_time)}
                          phx-value-status="no_show"
                          type="button"
                        >
                          Nedorazil
                        </button>
                        <button
                          id={"attend-clear-#{booking.id}"}
                          class="pill"
                          phx-click="set_attendance"
                          phx-value-suite={booking.suite_id}
                          phx-value-court={booking.court_id}
                          phx-value-time={Time.to_string(booking.start_time)}
                          phx-value-status="unknown"
                          type="button"
                        >
                          Nevybráno
                        </button>
                      </div>

                      <button
                        id={"payment-toggle-#{booking.id}"}
                        class={"pill payment " <> if(booking.payment_status == :paid, do: "paid", else: "pending")}
                        phx-click="set_payment"
                        phx-value-suite={booking.suite_id}
                        phx-value-court={booking.court_id}
                        phx-value-time={Time.to_string(booking.start_time)}
                        phx-value-status={
                          if(booking.payment_status == :paid, do: "pending", else: "paid")
                        }
                        type="button"
                      >
                        {payment_label(booking.payment_status)}
                      </button>
                      <button
                        id={"cancel-booking-#{booking.id}"}
                        class="pill destructive"
                        phx-click="cancel_booking"
                        phx-value-suite={booking.suite_id}
                        phx-value-court={booking.court_id}
                        phx-value-time={Time.to_string(booking.start_time)}
                        type="button"
                      >
                        Zrušit rezervaci
                      </button>
                    </div>
                  </div>
                <% end %>
              <% end %>
            </div>
          </article>

          <article class="bento-card" phx-hook="SpringReveal" id="admin-kpi-card">
            <h2>Přehled plateb</h2>
            <div class="metric-row">
              <div>
                <strong id="admin-kpi-paid">{@stats.paid_revenue_czk}</strong>
                <span class="stat-label">zaplaceno CZK</span>
              </div>
              <div>
                <strong id="admin-kpi-unpaid">{@stats.pending_revenue_czk}</strong>
                <span class="stat-label">nezaplaceno CZK</span>
              </div>
              <div>
                <strong id="admin-kpi-ticket">{@average_ticket_czk}</strong>
                <span class="stat-label">průměrná rezervace CZK</span>
              </div>
            </div>

            <div class="accounting-mix" id="admin-accounting-mix">
              <%= for item <- @accounting_mix do %>
                <div class="mix-row" id={"admin-mix-#{item.id}"}>
                  <div class="mix-head">
                    <strong>{item.label}</strong>
                    <span>{item.value} CZK · {item.pct}%</span>
                  </div>
                  <div class="mix-track">
                    <span class={["mix-fill", item.id]} style={"width: #{item.pct}%"}></span>
                  </div>
                </div>
              <% end %>
            </div>

            <div class="divider"></div>

            <div class="chart-card" id="admin-demand-chart">
              <p class="focus-label">Vytíženost dne po hodinách</p>
              <svg class="area-chart" viewBox="0 0 100 100" preserveAspectRatio="none">
                <defs>
                  <linearGradient id="bookingDemandFill" x1="0" y1="0" x2="0" y2="1">
                    <stop offset="0%" stop-color="#ca9b52" stop-opacity="0.44" />
                    <stop offset="100%" stop-color="#ca9b52" stop-opacity="0.05" />
                  </linearGradient>
                </defs>
                <line x1="0" y1="100" x2="100" y2="100" class="area-axis" />
                <path d={chart_area_path(@hourly_load)} class="area-fill"></path>
                <polyline points={chart_line_points(@hourly_load)} class="area-line"></polyline>
                <%= for {point, index} <- Enum.with_index(@hourly_load), rem(index, 3) == 0 do %>
                  <circle
                    cx={point_x(index, length(@hourly_load))}
                    cy={100 - point.pct}
                    r="1.2"
                    class="area-dot"
                  />
                <% end %>
              </svg>
              <div class="chart-axis">
                <%= for {point, index} <- Enum.with_index(@hourly_load), rem(index, 3) == 0 do %>
                  <span>{point.hour}:00</span>
                <% end %>
              </div>
            </div>

            <div class="divider"></div>

            <div class="block-hint">
              <span class="badge">Volný</span>
              <span class="badge booked">Obsazeno</span>
              <span class="badge arrived">Dorazil</span>
              <span class="badge no-show">Nedorazil</span>
            </div>

            <div class="divider"></div>
            <span class="muted">
              Obsazenost: {@stats.occupancy_pct}% · Docházka: {@stats.attendance_pct}% · Uhrazeno: {@stats.paid_pct}%
            </span>
          </article>
        </section>

        <div class="section-divider" id="admin-divider-schedule" role="presentation">
          <span>Plán kurtů</span>
        </div>

        <section class="schedule" id="admin-schedule-grid">
          <div class="section-header">
            <h2>Operační plán kurtů</h2>
            <div class="section-actions">
              <div class="suite-pills">
                <%= for suite <- @suites do %>
                  <button
                    type="button"
                    class={"pill " <> if(@selected_suite == suite.id, do: "active", else: "")}
                    phx-click="select_suite"
                    phx-value-suite={suite.id}
                  >
                    {suite.name}
                  </button>
                <% end %>
              </div>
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
              <.link class="link" navigate={~p"/client"}>Klientský pohled →</.link>
            </div>
          </div>

          <%= for suite <- visible_suites(@suites, @selected_suite, @show_all_suites) do %>
            <div class="suite-block" phx-hook="SpringReveal" id={"admin-suite-#{suite.id}"}>
              <div class="suite-header">
                <h3>{suite.name}</h3>
              </div>

              <div class="grid-18 schedule-grid admin">
                <div class="time-col">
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
                        <button
                          id={"admin-slot-#{suite.id}-#{court.id}-#{slot |> Time.to_string() |> String.replace(":", "-")}"}
                          class={"slot admin " <> Atom.to_string(status) <> slot_attendance_class(@bookings, key)}
                          phx-click="toggle_block"
                          phx-value-suite={suite.id}
                          phx-value-court={court.id}
                          phx-value-time={Time.to_string(slot)}
                          type="button"
                          disabled={status == :booked}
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
