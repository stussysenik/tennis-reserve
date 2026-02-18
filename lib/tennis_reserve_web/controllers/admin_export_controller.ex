defmodule TennisReserveWeb.AdminExportController do
  use TennisReserveWeb, :controller

  alias TennisReserve.Bookings

  def bookings(conn, params) do
    date = parse_date(params["date"])

    csv =
      case params["scope"] do
        "day" when not is_nil(date) -> Bookings.export_csv(date: date)
        _ -> Bookings.export_csv(scope: :all)
      end

    filename = export_filename(params["scope"], date)

    conn
    |> put_resp_content_type("text/csv")
    |> put_resp_header("content-disposition", "attachment; filename=#{filename}")
    |> send_resp(200, csv)
  end

  defp parse_date(nil), do: nil

  defp parse_date(value) do
    case Date.from_iso8601(value) do
      {:ok, date} -> date
      _ -> nil
    end
  end

  defp export_filename("day", %Date{} = date), do: "rezervace-#{Date.to_iso8601(date)}.CSV"
  defp export_filename(_, _), do: "rezervace-vse.CSV"
end
