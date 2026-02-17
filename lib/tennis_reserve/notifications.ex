defmodule TennisReserve.Notifications do
  @moduledoc false

  require Logger

  alias TennisReserve.Email
  alias TennisReserve.Messaging.RabbitMQ

  @task_supervisor TennisReserve.NotificationSupervisor

  def booking_created(booking) do
    if Process.whereis(@task_supervisor) do
      Task.Supervisor.start_child(@task_supervisor, fn -> dispatch_booking_created(booking) end)
      :ok
    else
      dispatch_booking_created(booking)
    end
  end

  defp dispatch_booking_created(booking) do
    _ = Email.send_booking_confirmation(booking)
    _ = Email.send_admin_booking_alert(booking)
    _ = send_message_notification(booking)
    _ = RabbitMQ.publish("booking.created", booking_payload(booking))
    :ok
  rescue
    error ->
      Logger.error("Notification dispatch failed: #{Exception.message(error)}")
      :ok
  end

  defp send_message_notification(booking) do
    webhook_url = Application.get_env(:tennis_reserve, :notifications, [])[:webhook_url]

    if is_binary(webhook_url) do
      message =
        "Nova rezervace #{booking.id}: #{booking.customer_name} | #{Date.to_iso8601(booking.date)} " <>
          "#{time_window(booking)} | #{booking.suite_name} #{booking.court_name} | #{booking.total_price_czk} CZK"

      case Req.post(webhook_url, json: %{text: message}) do
        {:ok, %{status: status}} when status in [200, 201, 202, 204] ->
          :ok

        {:ok, %{status: status, body: body}} ->
          Logger.error("Webhook notification failed: #{status} #{inspect(body)}")
          :ok

        {:error, reason} ->
          Logger.error("Webhook notification error: #{inspect(reason)}")
          :ok
      end
    else
      :ok
    end
  end

  defp booking_payload(booking) do
    %{
      id: booking.id,
      date: Date.to_iso8601(booking.date),
      start_time: Time.to_string(booking.start_time),
      end_time: Time.to_string(booking.end_time),
      suite_id: booking.suite_id,
      suite_name: booking.suite_name,
      court_id: booking.court_id,
      court_name: booking.court_name,
      customer_name: booking.customer_name,
      customer_email: booking.customer_email,
      attendance_status: booking.attendance_status,
      payment_status: booking.payment_status,
      total_price_czk: booking.total_price_czk,
      source: booking.source,
      created_at: DateTime.to_iso8601(booking.created_at)
    }
  end

  defp time_window(booking) do
    "#{booking.start_time |> Time.to_string() |> String.slice(0, 5)}-#{booking.end_time |> Time.to_string() |> String.slice(0, 5)}"
  end
end
