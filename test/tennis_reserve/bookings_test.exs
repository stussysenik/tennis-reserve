defmodule TennisReserve.BookingsTest do
  use ExUnit.Case, async: false

  alias TennisReserve.Bookings
  alias TennisReserve.Storage.InMemory

  setup do
    Agent.update(InMemory, fn _ -> %{bookings: %{}} end)
    :ok
  end

  test "creates multi-slot booking and prevents overlap" do
    date = Date.utc_today()

    attrs = %{
      date: Date.to_iso8601(date),
      suite_id: "royal",
      court_id: "c1",
      start_time: "08:00:00",
      duration: "60",
      customer_name: "Test User",
      customer_email: "test@example.com",
      notes: ""
    }

    assert {:ok, booking} = Bookings.create_booking(attrs)

    key1 = Bookings.slot_key(date, "royal", "c1", ~T[08:00:00])
    key2 = Bookings.slot_key(date, "royal", "c1", ~T[08:30:00])

    day = Bookings.list_day(date)
    assert Map.has_key?(day, key1)
    assert Map.has_key?(day, key2)

    assert {:error, :unavailable} = Bookings.create_booking(attrs)

    unique = Bookings.list_unique_day(date)
    assert Enum.any?(unique, &(&1.id == booking.id))
  end

  test "attendance and payment updates propagate to all slots" do
    date = Date.utc_today()

    attrs = %{
      date: Date.to_iso8601(date),
      suite_id: "garden",
      court_id: "c1",
      start_time: "09:00:00",
      duration: "90",
      customer_name: "Ledger User",
      customer_email: "ledger@example.com",
      notes: ""
    }

    assert {:ok, _booking} = Bookings.create_booking(attrs)

    mark_attrs = %{date: date, suite_id: "garden", court_id: "c1", start_time: ~T[09:00:00]}

    assert {:ok, _} = Bookings.mark_attendance(mark_attrs, :arrived)
    assert {:ok, _} = Bookings.mark_payment(mark_attrs, :paid)

    day = Bookings.list_day(date)

    assert Enum.all?(Map.values(day), fn booking ->
             booking.attendance_status == :arrived and booking.payment_status == :paid
           end)
  end

  test "exports csv for day" do
    date = Date.utc_today()

    attrs = %{
      date: Date.to_iso8601(date),
      suite_id: "coastal",
      court_id: "c1",
      start_time: "10:00:00",
      duration: "60",
      customer_name: "Export User",
      customer_email: "export@example.com",
      notes: "export"
    }

    assert {:ok, _booking} = Bookings.create_booking(attrs)

    csv = Bookings.export_csv(date: date)
    assert String.contains?(csv, "id,type,date,start_time")
    assert String.contains?(csv, "Export User")
  end

  test "publishes synchronized day events and supports cancellation lifecycle" do
    date = Date.utc_today()
    Bookings.subscribe_day(date)

    attrs = %{
      date: Date.to_iso8601(date),
      suite_id: "royal",
      court_id: "c2",
      start_time: "11:00:00",
      duration: "60",
      customer_name: "Sync User",
      customer_email: "sync@example.com",
      notes: ""
    }

    assert {:ok, booking} = Bookings.create_booking(attrs)
    assert_receive {:bookings_changed, ^date, %{action: :created, booking_id: created_id}}
    assert created_id == booking.id

    mark_attrs = %{date: date, suite_id: "royal", court_id: "c2", start_time: ~T[11:00:00]}

    assert {:ok, _} = Bookings.mark_attendance(mark_attrs, :arrived)

    assert_receive {:bookings_changed, ^date,
                    %{action: :attendance_updated, booking_id: ^created_id}}

    assert {:ok, _} = Bookings.mark_payment(mark_attrs, :paid)

    assert_receive {:bookings_changed, ^date,
                    %{action: :payment_updated, booking_id: ^created_id}}

    assert :ok = Bookings.cancel_booking(mark_attrs)
    assert_receive {:bookings_changed, ^date, %{action: :cancelled, booking_id: ^created_id}}

    key_1 = Bookings.slot_key(date, "royal", "c2", ~T[11:00:00])
    key_2 = Bookings.slot_key(date, "royal", "c2", ~T[11:30:00])
    day = Bookings.list_day(date)

    refute Map.has_key?(day, key_1)
    refute Map.has_key?(day, key_2)

    Bookings.unsubscribe_day(date)
  end
end
