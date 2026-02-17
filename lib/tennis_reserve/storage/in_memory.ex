defmodule TennisReserve.Storage.InMemory do
  @moduledoc false

  use Agent

  alias TennisReserve.Bookings.Booking

  def start_link(_opts) do
    Agent.start_link(fn -> %{bookings: %{}} end, name: __MODULE__)
  end

  def list_day(date) do
    Agent.get(__MODULE__, fn %{bookings: bookings} ->
      bookings
      |> Enum.filter(fn {_key, booking} -> booking.date == date end)
      |> Map.new()
    end)
  end

  def list_all do
    Agent.get(__MODULE__, fn %{bookings: bookings} -> bookings end)
  end

  def get_slot(key) do
    Agent.get(__MODULE__, fn %{bookings: bookings} ->
      case Map.fetch(bookings, key) do
        {:ok, booking} -> {:ok, booking}
        :error -> {:error, :not_found}
      end
    end)
  end

  def insert_slot(%Booking{slot_key: key} = booking) do
    Agent.get_and_update(__MODULE__, fn %{bookings: bookings} = state ->
      if Map.has_key?(bookings, key) do
        {{:error, :unavailable}, state}
      else
        {:ok, %{state | bookings: Map.put(bookings, key, booking)}}
      end
    end)
  end

  def update_slot(%Booking{slot_key: key} = booking) do
    Agent.update(__MODULE__, fn %{bookings: bookings} = state ->
      %{state | bookings: Map.put(bookings, key, booking)}
    end)
  end

  def delete_slot(key) do
    Agent.update(__MODULE__, fn %{bookings: bookings} = state ->
      %{state | bookings: Map.delete(bookings, key)}
    end)

    :ok
  end
end
