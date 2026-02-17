defmodule TennisReserve.Email do
  @moduledoc false

  require Logger

  def send_booking_confirmation(booking) do
    to = booking.customer_email

    html =
      """
      <div style=\"font-family: Open Sans, Arial, sans-serif; line-height:1.6; color:#171717;\">
        <h2 style=\"font-family: 'Playfair Display', Georgia, serif;\">Rezervace potvrzena</h2>
        <p><strong>Reference:</strong> #{booking.id}</p>
        <p><strong>Datum:</strong> #{Date.to_string(booking.date)}</p>
        <p><strong>Čas:</strong> #{Time.to_string(booking.start_time)} - #{Time.to_string(booking.end_time)}</p>
        <p><strong>Kurt:</strong> #{booking.suite_name} / #{booking.court_name}</p>
        <p><strong>Cena:</strong> #{booking.total_price_czk} CZK</p>
      </div>
      """

    send_email(%{
      to: to,
      subject: "Potvrzení rezervace #{booking.id}",
      html: html
    })
  end

  def send_admin_booking_alert(booking) do
    admin_to = Application.get_env(:tennis_reserve, :notifications, [])[:admin_email]

    html =
      """
      <div style=\"font-family: Open Sans, Arial, sans-serif; line-height:1.6; color:#171717;\">
        <h2 style=\"font-family: 'Playfair Display', Georgia, serif;\">Nová rezervace</h2>
        <p><strong>Zákazník:</strong> #{booking.customer_name}</p>
        <p><strong>Email:</strong> #{booking.customer_email}</p>
        <p><strong>Datum:</strong> #{Date.to_string(booking.date)}</p>
        <p><strong>Čas:</strong> #{Time.to_string(booking.start_time)} - #{Time.to_string(booking.end_time)}</p>
        <p><strong>Kurt:</strong> #{booking.suite_name} / #{booking.court_name}</p>
        <p><strong>Cena:</strong> #{booking.total_price_czk} CZK</p>
      </div>
      """

    send_email(%{
      to: admin_to,
      subject: "Nová rezervace #{booking.id}",
      html: html
    })
  end

  defp send_email(%{to: nil}), do: :ok

  defp send_email(%{to: to, subject: subject, html: html}) do
    provider = Application.get_env(:tennis_reserve, :email, [])[:provider] || :resend

    case provider do
      :postmark -> send_via_postmark(to, subject, html)
      :mailersend -> send_via_mailersend(to, subject, html)
      _ -> send_via_resend(to, subject, html)
    end
  end

  defp send_via_resend(to, subject, html) do
    api_key = Application.get_env(:tennis_reserve, :email, [])[:api_key]
    from = Application.get_env(:tennis_reserve, :email, [])[:from]

    if is_nil(api_key) or is_nil(from) do
      Logger.info("Email skipped (Resend not configured)")
      :ok
    else
      headers = [
        {"Authorization", "Bearer #{api_key}"},
        {"Content-Type", "application/json"}
      ]

      payload = %{from: from, to: [to], subject: subject, html: html}

      case Req.post("https://api.resend.com/emails", json: payload, headers: headers) do
        {:ok, %{status: status}} when status in [200, 201, 202] ->
          :ok

        {:ok, %{status: status, body: body}} ->
          Logger.error("Resend email failed: #{status} #{inspect(body)}")
          :ok

        {:error, reason} ->
          Logger.error("Resend email error: #{inspect(reason)}")
          :ok
      end
    end
  end

  defp send_via_postmark(to, subject, html) do
    token = Application.get_env(:tennis_reserve, :email, [])[:api_key]
    from = Application.get_env(:tennis_reserve, :email, [])[:from]

    if is_nil(token) or is_nil(from) do
      Logger.info("Email skipped (Postmark not configured)")
      :ok
    else
      headers = [
        {"X-Postmark-Server-Token", token},
        {"Content-Type", "application/json"}
      ]

      payload = %{From: from, To: to, Subject: subject, HtmlBody: html}

      case Req.post("https://api.postmarkapp.com/email", json: payload, headers: headers) do
        {:ok, %{status: status}} when status in [200, 201] ->
          :ok

        {:ok, %{status: status, body: body}} ->
          Logger.error("Postmark email failed: #{status} #{inspect(body)}")
          :ok

        {:error, reason} ->
          Logger.error("Postmark email error: #{inspect(reason)}")
          :ok
      end
    end
  end

  defp send_via_mailersend(to, subject, html) do
    token = Application.get_env(:tennis_reserve, :email, [])[:api_key]
    from = Application.get_env(:tennis_reserve, :email, [])[:from]

    if is_nil(token) or is_nil(from) do
      Logger.info("Email skipped (MailerSend not configured)")
      :ok
    else
      headers = [
        {"Authorization", "Bearer #{token}"},
        {"Content-Type", "application/json"}
      ]

      payload = %{
        from: %{email: from},
        to: [%{email: to}],
        subject: subject,
        html: html
      }

      case Req.post("https://api.mailersend.com/v1/email", json: payload, headers: headers) do
        {:ok, %{status: status}} when status in [200, 201, 202] ->
          :ok

        {:ok, %{status: status, body: body}} ->
          Logger.error("MailerSend email failed: #{status} #{inspect(body)}")
          :ok

        {:error, reason} ->
          Logger.error("MailerSend email error: #{inspect(reason)}")
          :ok
      end
    end
  end
end
