defmodule TennisReserve.Storage do
  @moduledoc false

  @callback list_day(Date.t()) :: %{String.t() => TennisReserve.Bookings.Booking.t()}
  @callback list_all() :: %{String.t() => TennisReserve.Bookings.Booking.t()}
  @callback get_slot(String.t()) ::
              {:ok, TennisReserve.Bookings.Booking.t()} | {:error, :not_found}
  @callback insert_slot(TennisReserve.Bookings.Booking.t()) :: :ok | {:error, :unavailable}
  @callback update_slot(TennisReserve.Bookings.Booking.t()) :: :ok
  @callback delete_slot(String.t()) :: :ok

  defp adapter do
    Application.get_env(:tennis_reserve, :storage, TennisReserve.Storage.InMemory)
  end

  def list_day(date), do: adapter().list_day(date)
  def list_all, do: adapter().list_all()
  def get_slot(key), do: adapter().get_slot(key)
  def insert_slot(booking), do: adapter().insert_slot(booking)
  def update_slot(booking), do: adapter().update_slot(booking)
  def delete_slot(key), do: adapter().delete_slot(key)
end
