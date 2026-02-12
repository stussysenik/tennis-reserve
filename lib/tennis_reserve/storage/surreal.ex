defmodule TennisReserve.Storage.Surreal do
  @moduledoc false

  alias TennisReserve.Bookings.Booking

  @behaviour TennisReserve.Storage

  def list_day(date) do
    case query("SELECT * FROM booking WHERE date = $date;", %{date: Date.to_iso8601(date)}) do
      {:ok, rows} ->
        rows
        |> Enum.map(&decode_booking/1)
        |> Enum.into(%{}, fn booking -> {booking.slot_key, booking} end)

      {:error, _reason} ->
        %{}
    end
  end

  def get_slot(key) do
    case query("SELECT * FROM booking WHERE slot_key = $key LIMIT 1;", %{key: key}) do
      {:ok, [row | _]} -> {:ok, decode_booking(row)}
      _ -> {:error, :not_found}
    end
  end

  def insert_slot(%Booking{} = booking) do
    payload = encode_booking(booking)

    case query("SELECT * FROM booking WHERE slot_key = $key LIMIT 1;", %{key: booking.slot_key}) do
      {:ok, []} ->
        case query("CREATE booking CONTENT $data;", %{data: payload}) do
          {:ok, _} -> :ok
          _ -> {:error, :unavailable}
        end

      {:ok, _} ->
        {:error, :unavailable}

      _ ->
        {:error, :unavailable}
    end
  end

  def update_slot(%Booking{} = booking) do
    payload = encode_booking(booking)
    _ = query("UPDATE booking SET $data WHERE slot_key = $key;", %{data: payload, key: booking.slot_key})
    :ok
  end

  def delete_slot(key) do
    _ = query("DELETE booking WHERE slot_key = $key;", %{key: key})
    :ok
  end

  defp encode_booking(%Booking{} = booking) do
    %{
      id: booking.id,
      type: booking.type,
      suite_id: booking.suite_id,
      suite_name: booking.suite_name,
      court_id: booking.court_id,
      court_name: booking.court_name,
      date: Date.to_iso8601(booking.date),
      start_time: Time.to_string(booking.start_time),
      end_time: Time.to_string(booking.end_time),
      slot_key: booking.slot_key,
      customer_name: booking.customer_name,
      customer_email: booking.customer_email,
      notes: booking.notes,
      arrived: booking.arrived,
      created_at: DateTime.to_iso8601(booking.created_at)
    }
  end

  defp decode_booking(row) do
    %Booking{
      id: row["id"],
      type: parse_type(row["type"]),
      suite_id: row["suite_id"],
      suite_name: row["suite_name"],
      court_id: row["court_id"],
      court_name: row["court_name"],
      date: Date.from_iso8601!(row["date"]),
      start_time: Time.from_iso8601!(row["start_time"]),
      end_time: Time.from_iso8601!(row["end_time"]),
      slot_key: row["slot_key"],
      customer_name: row["customer_name"],
      customer_email: row["customer_email"],
      notes: row["notes"],
      arrived: row["arrived"] || false,
      created_at: parse_datetime(row["created_at"])
    }
  end

  defp parse_type("blocked"), do: :blocked
  defp parse_type("booking"), do: :booking
  defp parse_type(atom) when is_atom(atom), do: atom
  defp parse_type(_), do: :booking

  defp parse_datetime(nil), do: DateTime.utc_now()

  defp parse_datetime(value) do
    case DateTime.from_iso8601(value) do
      {:ok, dt, _} -> dt
      _ -> DateTime.utc_now()
    end
  end

  defp query(sql, vars) do
    url = Application.get_env(:tennis_reserve, :surreal, [])[:url]
    ns = Application.get_env(:tennis_reserve, :surreal, [])[:namespace]
    db = Application.get_env(:tennis_reserve, :surreal, [])[:database]
    user = Application.get_env(:tennis_reserve, :surreal, [])[:user]
    pass = Application.get_env(:tennis_reserve, :surreal, [])[:pass]

    if is_nil(url) or is_nil(ns) or is_nil(db) or is_nil(user) or is_nil(pass) do
      {:error, :missing_config}
    else
      headers = [
        {"Content-Type", "application/json"},
        {"Accept", "application/json"},
        {"NS", ns},
        {"DB", db},
        {"Authorization", "Basic " <> Base.encode64("#{user}:#{pass}")}
      ]

      body = %{query: sql, variables: vars}

      case Req.post(url <> "/sql", json: body, headers: headers) do
        {:ok, %{status: 200, body: response}} ->
          extract_result(response)

        {:ok, _} ->
          {:error, :request_failed}

        {:error, reason} ->
          {:error, reason}
      end
    end
  end

  defp extract_result([%{"result" => result} | _]) when is_list(result), do: {:ok, result}
  defp extract_result(_), do: {:ok, []}
end
