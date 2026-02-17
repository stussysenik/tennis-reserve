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

  def list_all do
    case query("SELECT * FROM booking;", %{}) do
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

    _ =
      query("UPDATE booking SET $data WHERE slot_key = $key;", %{
        data: payload,
        key: booking.slot_key
      })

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
      slot_keys: booking.slot_keys || [booking.slot_key],
      customer_name: booking.customer_name,
      customer_email: booking.customer_email,
      notes: booking.notes,
      attendance_status: booking.attendance_status,
      payment_status: booking.payment_status,
      total_price_czk: booking.total_price_czk,
      source: booking.source,
      created_at: DateTime.to_iso8601(booking.created_at)
    }
  end

  defp decode_booking(row) do
    row = normalize_row(row)

    %Booking{
      id: getv(row, "id"),
      type: parse_type(getv(row, "type")),
      suite_id: getv(row, "suite_id"),
      suite_name: getv(row, "suite_name"),
      court_id: getv(row, "court_id"),
      court_name: getv(row, "court_name"),
      date: row |> getv("date") |> Date.from_iso8601!(),
      start_time: row |> getv("start_time") |> Time.from_iso8601!(),
      end_time: row |> getv("end_time") |> Time.from_iso8601!(),
      slot_key: getv(row, "slot_key"),
      slot_keys: parse_slot_keys(getv(row, "slot_keys"), getv(row, "slot_key")),
      customer_name: getv(row, "customer_name"),
      customer_email: getv(row, "customer_email"),
      notes: getv(row, "notes"),
      attendance_status: parse_attendance(getv(row, "attendance_status"), getv(row, "arrived")),
      payment_status: parse_payment(getv(row, "payment_status")),
      total_price_czk: parse_integer(getv(row, "total_price_czk")),
      source: getv(row, "source") || "web",
      created_at: parse_datetime(getv(row, "created_at"))
    }
  end

  defp getv(row, key), do: Map.get(row, key)

  defp normalize_row(row) do
    Enum.into(row, %{}, fn {key, value} -> {to_string(key), value} end)
  end

  defp parse_slot_keys(keys, _slot_key) when is_list(keys), do: keys
  defp parse_slot_keys(_keys, slot_key), do: [slot_key]

  defp parse_integer(value) when is_integer(value), do: value

  defp parse_integer(value) when is_binary(value) do
    case Integer.parse(value) do
      {parsed, _} -> parsed
      :error -> 0
    end
  end

  defp parse_integer(_), do: 0

  defp parse_type("blocked"), do: :blocked
  defp parse_type("booking"), do: :booking
  defp parse_type(atom) when is_atom(atom), do: atom
  defp parse_type(_), do: :booking

  defp parse_attendance(value, _arrived) when value in [:arrived, :no_show, :unknown], do: value
  defp parse_attendance("arrived", _arrived), do: :arrived
  defp parse_attendance("no_show", _arrived), do: :no_show
  defp parse_attendance("unknown", _arrived), do: :unknown
  defp parse_attendance(nil, true), do: :arrived
  defp parse_attendance(nil, _), do: :unknown
  defp parse_attendance(_, _), do: :unknown

  defp parse_payment(value) when value in [:paid, :pending], do: value
  defp parse_payment("paid"), do: :paid
  defp parse_payment("pending"), do: :pending
  defp parse_payment(_), do: :pending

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
