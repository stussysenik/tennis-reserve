defmodule TennisReserve.Messaging.RabbitMQ do
  @moduledoc false

  require Logger

  def publish(routing_key, payload) do
    enabled? = Application.get_env(:tennis_reserve, :rabbitmq, [])[:enabled] || false

    if enabled? do
      do_publish(
        Application.get_env(:tennis_reserve, :rabbitmq, [])[:url],
        Application.get_env(:tennis_reserve, :rabbitmq, [])[:exchange] || "tennis.events",
        Application.get_env(:tennis_reserve, :rabbitmq, [])[:exchange_type] || "topic",
        routing_key,
        payload
      )
    else
      :ok
    end
  end

  defp do_publish(nil, _exchange, _exchange_type, _routing_key, _payload), do: :ok

  defp do_publish(url, exchange, exchange_type, routing_key, payload) do
    with {:ok, conn} <- AMQP.Connection.open(url),
         {:ok, chan} <- AMQP.Channel.open(conn),
         :ok <- AMQP.Exchange.declare(chan, exchange, exchange_type, durable: true),
         :ok <-
           AMQP.Basic.publish(
             chan,
             exchange,
             routing_key,
             Jason.encode!(payload),
             content_type: "application/json",
             persistent: true
           ) do
      _ = AMQP.Channel.close(chan)
      _ = AMQP.Connection.close(conn)
      :ok
    else
      {:error, reason} ->
        Logger.error("RabbitMQ publish failed: #{inspect(reason)}")
        :ok
    end
  rescue
    error ->
      Logger.error("RabbitMQ publish error: #{Exception.message(error)}")
      :ok
  end
end
