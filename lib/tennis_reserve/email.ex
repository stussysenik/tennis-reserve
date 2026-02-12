defmodule TennisReserve.Email do
  @moduledoc false

  require Logger

  def send_booking_confirmation(booking) do
    api_key = Application.get_env(:tennis_reserve, :resend, [])[:api_key]
    sender = Application.get_env(:tennis_reserve, :resend, [])[:from]

    if is_nil(api_key) or is_nil(sender) or is_nil(booking.customer_email) do
      Logger.info("Email skipped (missing config or email).")
      :ok
    else
      payload = %{
        from: sender,
        to: [booking.customer_email],
        subject: "Tennis reservation confirmed",
        html: """
        <div style=\"font-family: IBM Plex Mono, monospace; line-height:1.5; color:#0f0f0f;\">
          <h2>Reservation confirmed</h2>
          <p>Suite: #{booking.suite_name}</p>
          <p>Court: #{booking.court_name}</p>
          <p>Date: #{Date.to_string(booking.date)}</p>
          <p>Time: #{Time.to_string(booking.start_time)} - #{Time.to_string(booking.end_time)}</p>
          <p>Reference: #{booking.id}</p>
        </div>
        """
      }

      headers = [
        {"Authorization", "Bearer #{api_key}"},
        {"Content-Type", "application/json"}
      ]

      case Req.post("https://api.resend.com/emails", json: payload, headers: headers) do
        {:ok, %{status: 200}} -> :ok
        {:ok, %{status: status, body: body}} ->
          Logger.error("Resend email failed: #{status} #{inspect(body)}")
          :ok

        {:error, reason} ->
          Logger.error("Resend email error: #{inspect(reason)}")
          :ok
      end
    end
  end
end
