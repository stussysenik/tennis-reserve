defmodule TennisReserve.Bookings do
  @moduledoc false

  alias TennisReserve.Storage

  @type slot_key :: String.t()

  defmodule Booking do
    @moduledoc false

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
      :customer_name,
      :customer_email,
      :notes,
      :arrived,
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

  @open_time ~T[06:00:00]
  @close_time ~T[22:00:00]
  @slot_minutes 30

  def suites, do: @suites

  def slot_times do
    Stream.iterate(@open_time, &Time.add(&1, @slot_minutes * 60, :second))
    |> Enum.take_while(fn time -> Time.compare(time, @close_time) == :lt end)
  end

  def slot_key(date, suite_id, court_id, time) do
    "#{date}|#{suite_id}|#{court_id}|#{Time.to_string(time)}"
  end

  def list_day(date) do
    Storage.list_day(date)
  end

  def get_slot(date, suite_id, court_id, time) do
    key = slot_key(date, suite_id, court_id, time)
    Storage.get_slot(key)
  end

  def create_booking(attrs) do
    with {:ok, booking} <- build_booking(attrs, :booking),
         :ok <- Storage.insert_slot(booking) do
      {:ok, booking}
    end
  end

  def block_slot(attrs) do
    with {:ok, booking} <- build_booking(attrs, :blocked),
         :ok <- Storage.insert_slot(booking) do
      {:ok, booking}
    end
  end

  def unblock_slot(attrs) do
    key = slot_key(attrs.date, attrs.suite_id, attrs.court_id, attrs.start_time)
    Storage.delete_slot(key)
  end

  def mark_arrived(attrs, arrived) when is_boolean(arrived) do
    key = slot_key(attrs.date, attrs.suite_id, attrs.court_id, attrs.start_time)

    case Storage.get_slot(key) do
      {:ok, booking} ->
        Storage.update_slot(%{booking | arrived: arrived})
        {:ok, %{booking | arrived: arrived}}

      {:error, reason} ->
        {:error, reason}
    end
  end

  defp build_booking(attrs, type) do
    now = DateTime.utc_now()

    with {:ok, suite} <- fetch_suite(attrs.suite_id),
         {:ok, court} <- fetch_court(suite, attrs.court_id),
         slot_key <- slot_key(attrs.date, suite.id, court.id, attrs.start_time) do
      booking = %Booking{
        id: "bk_" <> Base.url_encode64(:crypto.strong_rand_bytes(6), padding: false),
        type: type,
        suite_id: suite.id,
        suite_name: suite.name,
        court_id: court.id,
        court_name: court.name,
        date: attrs.date,
        start_time: attrs.start_time,
        end_time: attrs.end_time,
        slot_key: slot_key,
        customer_name: Map.get(attrs, :customer_name),
        customer_email: Map.get(attrs, :customer_email),
        notes: Map.get(attrs, :notes),
        arrived: false,
        created_at: now
      }

      {:ok, booking}
    else
      {:error, reason} -> {:error, reason}
    end
  end

  def day_stats(date) do
    bookings = list_day(date)
    all = Map.values(bookings)
    total_slots = length(slot_times()) * length(List.flatten(Enum.map(@suites, & &1.courts)))
    booked_count = Enum.count(all, &(&1.type == :booking))
    blocked_count = Enum.count(all, &(&1.type == :blocked))
    arrived_count = Enum.count(all, &(&1.arrived == true))
    available_count = total_slots - booked_count - blocked_count

    %{
      total_slots: total_slots,
      booked: booked_count,
      blocked: blocked_count,
      arrived: arrived_count,
      available: available_count,
      occupancy_pct: if(total_slots > 0, do: round(booked_count / total_slots * 100), else: 0)
    }
  end

  def suite_availability(date, suite_id) do
    bookings = list_day(date)
    suite = Enum.find(@suites, &(&1.id == suite_id))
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
end
