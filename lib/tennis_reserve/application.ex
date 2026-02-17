defmodule TennisReserve.Application do
  # See https://hexdocs.pm/elixir/Application.html
  # for more information on OTP Applications
  @moduledoc false

  use Application

  @impl true
  def start(_type, _args) do
    storage_child =
      case Application.get_env(:tennis_reserve, :storage, TennisReserve.Storage.InMemory) do
        TennisReserve.Storage.InMemory -> TennisReserve.Storage.InMemory
        _other -> nil
      end

    children = [
      TennisReserveWeb.Telemetry,
      {DNSCluster, query: Application.get_env(:tennis_reserve, :dns_cluster_query) || :ignore},
      {Phoenix.PubSub, name: TennisReserve.PubSub},
      {Task.Supervisor, name: TennisReserve.NotificationSupervisor},
      # Start a worker by calling: TennisReserve.Worker.start_link(arg)
      # {TennisReserve.Worker, arg},
      storage_child,
      # Start to serve requests, typically the last entry
      TennisReserveWeb.Endpoint
    ]

    children = Enum.reject(children, &is_nil/1)
    # See https://hexdocs.pm/elixir/Supervisor.html
    # for other strategies and supported options
    opts = [strategy: :one_for_one, name: TennisReserve.Supervisor]
    Supervisor.start_link(children, opts)
  end

  # Tell Phoenix to update the endpoint configuration
  # whenever the application is updated.
  @impl true
  def config_change(changed, _new, removed) do
    TennisReserveWeb.Endpoint.config_change(changed, removed)
    :ok
  end
end
