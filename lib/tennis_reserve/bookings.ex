defmodule TennisReserve.Bookings do
  @moduledoc false

  alias TennisReserve.Rules
  alias TennisReserve.Storage

  @type slot_key :: String.t()
  @pubsub TennisReserve.PubSub

  defmodule Booking do
    @moduledoc false

    @type t :: %__MODULE__{}

    defstruct [
      :id,
      :type,
      :suite_id,
      :suite_name,
      :court_id,
      :court_name,
      :date,
      :start_time,
      :end_time,
      :slot_key,
      :slot_keys,
      :customer_name,
      :customer_email,
      :notes,
      :attendance_status,
      :payment_status,
      :total_price_czk,
      :source,
      :created_at
    ]
  end

  @suites [
    %{
      id: "royal",
      name: "Royal Glass Court",
      courts: [
        %{id: "c1", name: "Court I"},
        %{id: "c2", name: "Court II"}
      ]
    },
    %{
      id: "garden",
      name: "Garden Clay Pavilion",
      courts: [
        %{id: "c1", name: "Court III"},
        %{id: "c2", name: "Court IV"}
      ]
    },
    %{
      id: "coastal",
      name: "Coastal Hard Suite",
      courts: [
        %{id: "c1", name: "Court V"},
        %{id: "c2", name: "Court VI"}
      ]
    }
  ]

  @slot_minutes Rules.slot_minutes()

  def suites, do: @suites

  def slot_times do
    Stream.iterate(Rules.open_time(), &Time.add(&1, @slot_minutes * 60, :second))
    |> Enum.take_while(fn time -> Time.compare(time, Rules.close_time()) == :lt end)
  end

  def slot_key(date, suite_id, court_id, time) do
    "#{date}|#{suite_id}|#{court_id}|#{Time.to_string(time)}"
  end

  def list_day(date) do
    Storage.list_day(date)
  end

  def list_unique_day(date) do
    date
    |> list_day()
    |> Map.values()
    |> uniq_by_booking_id()
    |> Enum.sort_by(&{&1.start_time, &1.suite_id, &1.court_id})
  end

  def list_unique_all do
    Storage.list_all()
    |> Map.values()
    |> uniq_by_booking_id()
    |> Enum.sort_by(&{&1.date, &1.start_time, &1.suite_id, &1.court_id})
  end

  def get_slot(date, suite_id, court_id, time) do
    key = slot_key(date, suite_id, court_id, time)
    Storage.get_slot(key)
  end

  def create_booking(attrs) do
    with {:ok, normalized_attrs} <- normalize_attrs(attrs),
         :ok <- Rules.validate(normalized_attrs),
         {:ok, suite} <- fetch_suite(normalized_attrs.suite_id),
         {:ok, court} <- fetch_court(suite, normalized_attrs.court_id),
         slot_keys <-
           slot_keys_for_range(
             normalized_attrs.date,
             suite.id,
             court.id,
             normalized_attrs.start_time,
             normalized_attrs.end_time
           ),
         :ok <- ensure_slot_keys_available(slot_keys),
         bookings <- build_slot_bookings(normalized_attrs, suite, court, slot_keys, :booking),
         :ok <- persist_all_slots(bookings) do
      booking = hd(bookings)
      notify_day_changed(booking.date, :created, booking.id)
      {:ok, booking}
    else
      {:error, reason} -> {:error, reason}
    end
  end

  def block_slot(attrs) do
    with {:ok, normalized_attrs} <- normalize_block_attrs(attrs),
         {:ok, suite} <- fetch_suite(normalized_attrs.suite_id),
         {:ok, court} <- fetch_court(suite, normalized_attrs.court_id),
         slot_keys <-
           slot_keys_for_range(
             normalized_attrs.date,
             suite.id,
             court.id,
             normalized_attrs.start_time,
             normalized_attrs.end_time
           ),
         :ok <- ensure_slot_keys_available(slot_keys),
         bookings <- build_slot_bookings(normalized_attrs, suite, court, slot_keys, :blocked),
         :ok <- persist_all_slots(bookings) do
      booking = hd(bookings)
      notify_day_changed(booking.date, :blocked, booking.id)
      {:ok, booking}
    else
      {:error, reason} -> {:error, reason}
    end
  end

  def unblock_slot(attrs) do
    key = slot_key(attrs.date, attrs.suite_id, attrs.court_id, attrs.start_time)

    case Storage.get_slot(key) do
      {:ok, %{type: :blocked, slot_keys: keys}} when is_list(keys) and keys != [] ->
        Enum.each(keys, &Storage.delete_slot/1)
        notify_day_changed(attrs.date, :unblocked, nil)
        :ok

      {:ok, %{type: :blocked}} ->
        notify_day_changed(attrs.date, :unblocked, nil)
        Storage.delete_slot(key)

      {:ok, _booking} ->
        {:error, :cannot_unblock_booking}

      {:error, reason} ->
        {:error, reason}
    end
  end

  def cancel_booking(attrs) do
    key = slot_key(attrs.date, attrs.suite_id, attrs.court_id, attrs.start_time)

    case Storage.get_slot(key) do
      {:ok, %{type: :booking} = booking} ->
        keys =
          case booking.slot_keys do
            keys when is_list(keys) and keys != [] -> keys
            _ -> [booking.slot_key]
          end

        Enum.each(keys, &Storage.delete_slot/1)
        notify_day_changed(booking.date, :cancelled, booking.id)
        :ok

      {:ok, %{type: :blocked}} ->
        {:error, :cannot_cancel_blocked_slot}

      {:ok, _} ->
        {:error, :cannot_cancel_blocked_slot}

      {:error, reason} ->
        {:error, reason}
    end
  end

  def mark_attendance(attrs, status) when status in [:arrived, :no_show, :unknown] do
    with {:ok, booking} <- get_slot(attrs.date, attrs.suite_id, attrs.court_id, attrs.start_time) do
      update_booking_group(booking, fn slot_booking ->
        %{slot_booking | attendance_status: status}
      end)

      notify_day_changed(booking.date, :attendance_updated, booking.id)
      {:ok, %{booking | attendance_status: status}}
    end
  end

  def mark_payment(attrs, status) when status in [:pending, :paid] do
    with {:ok, booking} <- get_slot(attrs.date, attrs.suite_id, attrs.court_id, attrs.start_time),
         true <- booking.type == :booking do
      update_booking_group(booking, fn slot_booking ->
        %{slot_booking | payment_status: status}
      end)

      notify_day_changed(booking.date, :payment_updated, booking.id)
      {:ok, %{booking | payment_status: status}}
    else
      false -> {:error, :cannot_update_blocked_slot}
      {:error, reason} -> {:error, reason}
    end
  end

  def subscribe_day(%Date{} = date) do
    Phoenix.PubSub.subscribe(@pubsub, day_topic(date))
  end

  def unsubscribe_day(%Date{} = date) do
    Phoenix.PubSub.unsubscribe(@pubsub, day_topic(date))
  end

  def day_stats(date) do
    day_map = list_day(date)
    day_slots = Map.values(day_map)
    day_unique = uniq_by_booking_id(day_slots)

    total_slots = length(slot_times()) * total_courts()
    booked_slots = Enum.count(day_slots, &(&1.type == :booking))
    blocked_slots = Enum.count(day_slots, &(&1.type == :blocked))
    available_slots = total_slots - booked_slots - blocked_slots

    day_bookings = Enum.filter(day_unique, &(&1.type == :booking))

    arrivals = Enum.count(day_bookings, &(&1.attendance_status == :arrived))
    no_shows = Enum.count(day_bookings, &(&1.attendance_status == :no_show))
    unknown = Enum.count(day_bookings, &(&1.attendance_status == :unknown))
    paid = Enum.count(day_bookings, &(&1.payment_status == :paid))
    pending = Enum.count(day_bookings, &(&1.payment_status == :pending))

    expected_revenue = Enum.reduce(day_bookings, 0, &(&1.total_price_czk + &2))

    paid_revenue =
      day_bookings
      |> Enum.filter(&(&1.payment_status == :paid))
      |> Enum.reduce(0, &(&1.total_price_czk + &2))

    pending_revenue = expected_revenue - paid_revenue

    %{
      total_slots: total_slots,
      booked_slots: booked_slots,
      blocked_slots: blocked_slots,
      available_slots: available_slots,
      bookings_count: length(day_bookings),
      arrived_count: arrivals,
      no_show_count: no_shows,
      unknown_attendance_count: unknown,
      paid_count: paid,
      pending_count: pending,
      expected_revenue_czk: expected_revenue,
      paid_revenue_czk: paid_revenue,
      pending_revenue_czk: pending_revenue,
      occupancy_pct: occupancy_percentage(booked_slots + blocked_slots, total_slots),
      attendance_pct: ratio_percentage(arrivals, length(day_bookings)),
      paid_pct: ratio_percentage(paid, length(day_bookings))
    }
  end

  def suite_availability(date, suite_id) do
    bookings = list_day(date)

    case Enum.find(@suites, &(&1.id == suite_id)) do
      nil ->
        %{available: 0, total: 0}

      suite ->
        court_ids = Enum.map(suite.courts, & &1.id)
        slots = slot_times()

        available =
          for court_id <- court_ids,
              slot <- slots,
              key = slot_key(date, suite_id, court_id, slot),
              not Map.has_key?(bookings, key),
              reduce: 0 do
            acc -> acc + 1
          end

        total = length(court_ids) * length(slots)
        %{available: available, total: total}
    end
  end

  def bookkeeping_snapshot(date) do
    ledger = list_unique_day(date)
    stats = day_stats(date)

    %{
      ledger: ledger,
      stats: stats,
      average_ticket_czk: average_ticket(ledger),
      total_booking_value_czk: Enum.reduce(ledger, 0, &(&1.total_price_czk + &2))
    }
  end

  def export_csv(opts \\ []) do
    date = Keyword.get(opts, :date)

    rows =
      case date do
        %Date{} = dt -> list_unique_day(dt)
        _ -> list_unique_all()
      end

    header =
      "id,type,date,start_time,end_time,suite,court,customer_name,customer_email,attendance,payment,total_price_czk,notes"

    body =
      Enum.map(rows, fn row ->
        [
          row.id,
          row.type,
          Date.to_iso8601(row.date),
          Time.to_string(row.start_time),
          Time.to_string(row.end_time),
          row.suite_name,
          row.court_name,
          row.customer_name,
          row.customer_email,
          row.attendance_status,
          row.payment_status,
          row.total_price_czk,
          row.notes
        ]
        |> Enum.map_join(",", fn value ->
          value
          |> to_string()
          |> String.replace("\"", "\"\"")
          |> then(&"\"#{&1}\"")
        end)
      end)

    Enum.join([header | body], "\n")
  end

  def user_error_message(reason) do
    case reason do
      :unavailable -> "Vybraný čas už není k dispozici."
      :date_in_past -> "Nelze rezervovat do minulosti."
      :date_too_far -> "Rezervace je možná maximálně 30 dní dopředu."
      :invalid_duration -> "Délka rezervace musí být násobek 30 minut."
      :outside_open_hours -> "Kurt je otevřen mezi 06:00 a 22:00."
      :invalid_customer_email -> "Zadejte validní e-mail."
      :invalid_customer_name -> "Zadejte jméno zákazníka."
      {:missing_fields, _missing} -> "Vyplňte prosím všechny povinné údaje."
      _ -> "Rezervaci se nepodařilo uložit. Zkuste to znovu."
    end
  end

  defp normalize_attrs(attrs) do
    with {:ok, date} <- normalize_date(Map.get(attrs, :date) || Map.get(attrs, "date")),
         {:ok, start_time} <-
           normalize_time(Map.get(attrs, :start_time) || Map.get(attrs, "start_time")),
         {:ok, duration} <-
           normalize_integer(
             Map.get(attrs, :duration_minutes) || Map.get(attrs, "duration") ||
               Map.get(attrs, :duration)
           ),
         end_time <- Time.add(start_time, duration * 60, :second) do
      normalized = %{
        date: date,
        suite_id: to_string(Map.get(attrs, :suite_id) || Map.get(attrs, "suite_id")),
        court_id: to_string(Map.get(attrs, :court_id) || Map.get(attrs, "court_id")),
        start_time: start_time,
        end_time: end_time,
        customer_name:
          String.trim(
            to_string(Map.get(attrs, :customer_name) || Map.get(attrs, "customer_name") || "")
          ),
        customer_email:
          String.trim(
            to_string(Map.get(attrs, :customer_email) || Map.get(attrs, "customer_email") || "")
          ),
        notes: String.trim(to_string(Map.get(attrs, :notes) || Map.get(attrs, "notes") || "")),
        source: to_string(Map.get(attrs, :source) || Map.get(attrs, "source") || "web")
      }

      {:ok, normalized}
    end
  end

  defp normalize_block_attrs(attrs) do
    with {:ok, date} <- normalize_date(Map.get(attrs, :date) || Map.get(attrs, "date")),
         {:ok, start_time} <-
           normalize_time(Map.get(attrs, :start_time) || Map.get(attrs, "start_time")),
         {:ok, end_time} <-
           normalize_time(Map.get(attrs, :end_time) || Map.get(attrs, "end_time")) do
      {:ok,
       %{
         date: date,
         suite_id: to_string(Map.get(attrs, :suite_id) || Map.get(attrs, "suite_id")),
         court_id: to_string(Map.get(attrs, :court_id) || Map.get(attrs, "court_id")),
         start_time: start_time,
         end_time: end_time,
         customer_name:
           to_string(
             Map.get(attrs, :customer_name) || Map.get(attrs, "customer_name") || "Admin Block"
           ),
         customer_email: nil,
         notes:
           to_string(Map.get(attrs, :notes) || Map.get(attrs, "notes") || "Blocked by admin"),
         source: "admin"
       }}
    end
  end

  defp normalize_date(%Date{} = date), do: {:ok, date}

  defp normalize_date(value) when is_binary(value) do
    case Date.from_iso8601(value) do
      {:ok, date} -> {:ok, date}
      _ -> {:error, :invalid_date}
    end
  end

  defp normalize_date(_), do: {:error, :invalid_date}

  defp normalize_time(%Time{} = time), do: {:ok, time}

  defp normalize_time(value) when is_binary(value) do
    case Time.from_iso8601(value) do
      {:ok, parsed} ->
        {:ok, parsed}

      _ ->
        case Time.from_iso8601(value <> ":00") do
          {:ok, parsed} -> {:ok, parsed}
          _ -> {:error, :invalid_time}
        end
    end
  end

  defp normalize_time(_), do: {:error, :invalid_time}

  defp normalize_integer(value) when is_integer(value) and value > 0, do: {:ok, value}

  defp normalize_integer(value) when is_binary(value) do
    case Integer.parse(value) do
      {parsed, ""} when parsed > 0 -> {:ok, parsed}
      _ -> {:error, :invalid_duration}
    end
  end

  defp normalize_integer(_), do: {:error, :invalid_duration}

  defp build_slot_bookings(attrs, suite, court, slot_keys, type) do
    booking_id = "bk_" <> Base.url_encode64(:crypto.strong_rand_bytes(6), padding: false)
    created_at = DateTime.utc_now()

    total_price =
      if(type == :booking, do: Rules.price_for_duration(duration_minutes(attrs)), else: 0)

    Enum.map(slot_keys, fn key ->
      %Booking{
        id: booking_id,
        type: type,
        suite_id: suite.id,
        suite_name: suite.name,
        court_id: court.id,
        court_name: court.name,
        date: attrs.date,
        start_time: attrs.start_time,
        end_time: attrs.end_time,
        slot_key: key,
        slot_keys: slot_keys,
        customer_name: attrs.customer_name,
        customer_email: attrs.customer_email,
        notes: attrs.notes,
        attendance_status: :unknown,
        payment_status: if(type == :booking, do: :pending, else: :pending),
        total_price_czk: total_price,
        source: attrs.source,
        created_at: created_at
      }
    end)
  end

  defp duration_minutes(attrs) do
    div(Time.diff(attrs.end_time, attrs.start_time), 60)
  end

  defp slot_keys_for_range(date, suite_id, court_id, start_time, end_time) do
    start_time
    |> slot_time_range(end_time)
    |> Enum.map(&slot_key(date, suite_id, court_id, &1))
  end

  defp slot_time_range(start_time, end_time) do
    Stream.unfold(start_time, fn current ->
      if Time.compare(current, end_time) == :lt do
        {current, Time.add(current, @slot_minutes * 60, :second)}
      else
        nil
      end
    end)
    |> Enum.to_list()
  end

  defp ensure_slot_keys_available(slot_keys) do
    unavailable? =
      Enum.any?(slot_keys, fn key ->
        case Storage.get_slot(key) do
          {:ok, _} -> true
          _ -> false
        end
      end)

    if unavailable?, do: {:error, :unavailable}, else: :ok
  end

  defp persist_all_slots(bookings) do
    Enum.reduce_while(bookings, [], fn booking, inserted ->
      case Storage.insert_slot(booking) do
        :ok ->
          {:cont, [booking.slot_key | inserted]}

        {:error, reason} ->
          Enum.each(inserted, &Storage.delete_slot/1)
          {:halt, {:error, reason}}
      end
    end)
    |> case do
      {:error, reason} -> {:error, reason}
      _inserted -> :ok
    end
  end

  defp update_booking_group(%Booking{} = booking, updater) do
    day = Storage.list_day(booking.date)

    day
    |> Map.values()
    |> Enum.filter(&(&1.id == booking.id))
    |> Enum.each(fn slot_booking ->
      updated = updater.(slot_booking)
      Storage.update_slot(updated)
    end)
  end

  defp uniq_by_booking_id(bookings) do
    bookings
    |> Enum.reduce(%{}, fn booking, acc -> Map.put_new(acc, booking.id, booking) end)
    |> Map.values()
  end

  defp total_courts do
    @suites
    |> Enum.flat_map(& &1.courts)
    |> length()
  end

  defp occupancy_percentage(_num, 0), do: 0
  defp occupancy_percentage(num, den), do: round(num / den * 100)

  defp ratio_percentage(_num, 0), do: 0
  defp ratio_percentage(num, den), do: round(num / den * 100)

  defp average_ticket([]), do: 0

  defp average_ticket(ledger) do
    ledger
    |> Enum.filter(&(&1.type == :booking))
    |> then(fn bookings ->
      if bookings == [] do
        0
      else
        total = Enum.reduce(bookings, 0, &(&1.total_price_czk + &2))
        round(total / length(bookings))
      end
    end)
  end

  defp fetch_suite(suite_id) do
    case Enum.find(@suites, &(&1.id == suite_id)) do
      nil -> {:error, :unknown_suite}
      suite -> {:ok, suite}
    end
  end

  defp fetch_court(suite, court_id) do
    case Enum.find(suite.courts, &(&1.id == court_id)) do
      nil -> {:error, :unknown_court}
      court -> {:ok, court}
    end
  end

  defp notify_day_changed(%Date{} = date, action, booking_id) do
    payload = %{action: action, booking_id: booking_id, occurred_at: DateTime.utc_now()}
    Phoenix.PubSub.broadcast(@pubsub, day_topic(date), {:bookings_changed, date, payload})
  end

  defp day_topic(%Date{} = date), do: "bookings:day:" <> Date.to_iso8601(date)
end
