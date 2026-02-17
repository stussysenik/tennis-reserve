defmodule TennisReserve.Rules do
  @moduledoc """
  Booking and pricing rules used by the prototype.
  """

  @allowed_durations [60, 90, 120]
  @max_advance_days 30
  @slot_minutes 30
  @price_per_slot_czk 270
  @open_time ~T[06:00:00]
  @close_time ~T[22:00:00]

  def allowed_durations, do: @allowed_durations
  def max_advance_days, do: @max_advance_days
  def slot_minutes, do: @slot_minutes
  def open_time, do: @open_time
  def close_time, do: @close_time

  def price_for_duration(duration_minutes)
      when is_integer(duration_minutes) and duration_minutes > 0 do
    slots = div(duration_minutes, @slot_minutes)
    slots * @price_per_slot_czk
  end

  def rules_for_ui do
    [
      "Rezervace se vytváří online, ale finální potvrzení přijde e-mailem.",
      "Rezervaci lze vytvořit na 60, 90 nebo 120 minut a max. 30 dní dopředu.",
      "Každá rezervace musí mít jméno a validní e-mail pro potvrzení.",
      "Zrušení méně než 24 hodin před začátkem může být zpoplatněno.",
      "Pokud online nenajdete volný termín, využijte telefonickou rezervaci klubu."
    ]
  end

  def validate(attrs) do
    with :ok <- validate_required(attrs),
         :ok <- validate_date(attrs),
         :ok <- validate_duration(attrs),
         :ok <- validate_times(attrs),
         :ok <- validate_customer(attrs) do
      :ok
    end
  end

  defp validate_required(attrs) do
    required = [
      :date,
      :start_time,
      :end_time,
      :suite_id,
      :court_id,
      :customer_name,
      :customer_email
    ]

    missing =
      Enum.filter(required, fn key ->
        value = Map.get(attrs, key)
        is_nil(value) or value == ""
      end)

    case missing do
      [] -> :ok
      _ -> {:error, {:missing_fields, missing}}
    end
  end

  defp validate_date(%{date: %Date{} = date}) do
    today = Date.utc_today()
    advance = Date.diff(date, today)

    cond do
      Date.compare(date, today) == :lt -> {:error, :date_in_past}
      advance > @max_advance_days -> {:error, :date_too_far}
      true -> :ok
    end
  end

  defp validate_date(_), do: {:error, :invalid_date}

  defp validate_duration(%{start_time: %Time{} = start_time, end_time: %Time{} = end_time}) do
    minutes = div(Time.diff(end_time, start_time), 60)

    if minutes in @allowed_durations do
      :ok
    else
      {:error, :invalid_duration}
    end
  end

  defp validate_duration(_), do: {:error, :invalid_duration}

  defp validate_times(%{start_time: %Time{} = start_time, end_time: %Time{} = end_time}) do
    cond do
      Time.compare(start_time, @open_time) == :lt -> {:error, :outside_open_hours}
      Time.compare(end_time, @close_time) == :gt -> {:error, :outside_open_hours}
      rem(start_time.minute, @slot_minutes) != 0 -> {:error, :invalid_start_interval}
      rem(end_time.minute, @slot_minutes) != 0 -> {:error, :invalid_end_interval}
      Time.compare(end_time, start_time) != :gt -> {:error, :invalid_time_range}
      true -> :ok
    end
  end

  defp validate_times(_), do: {:error, :invalid_time_range}

  defp validate_customer(%{customer_name: name, customer_email: email}) do
    cond do
      String.trim(name) == "" -> {:error, :invalid_customer_name}
      not String.contains?(email, "@") -> {:error, :invalid_customer_email}
      true -> :ok
    end
  end
end
