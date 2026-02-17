# This file is responsible for configuring your application
# and its dependencies with the aid of the Config module.
#
# This configuration file is loaded before any dependency and
# is restricted to this project.

# General application configuration
import Config

config :tennis_reserve,
  generators: [timestamp_type: :utc_datetime],
  storage: TennisReserve.Storage.InMemory,
  email: [
    provider:
      System.get_env("EMAIL_PROVIDER", "resend")
      |> String.downcase()
      |> case do
        "postmark" -> :postmark
        "mailersend" -> :mailersend
        _ -> :resend
      end,
    api_key:
      System.get_env("EMAIL_API_KEY") ||
        System.get_env("RESEND_API_KEY") ||
        System.get_env("POSTMARK_API_KEY") ||
        System.get_env("MAILERSEND_API_KEY"),
    from: System.get_env("EMAIL_FROM") || System.get_env("RESEND_FROM")
  ],
  notifications: [
    admin_email: System.get_env("ADMIN_NOTIFY_EMAIL") || System.get_env("ADMIN_EMAIL"),
    webhook_url: System.get_env("NOTIFY_WEBHOOK_URL")
  ],
  admin: [
    email: System.get_env("ADMIN_EMAIL"),
    password: System.get_env("ADMIN_PASSWORD")
  ],
  rabbitmq: [
    enabled: System.get_env("RABBITMQ_ENABLED") == "true",
    url: System.get_env("RABBITMQ_URL"),
    exchange: System.get_env("RABBITMQ_EXCHANGE"),
    exchange_type: System.get_env("RABBITMQ_EXCHANGE_TYPE")
  ],
  surreal: [
    url: System.get_env("SURREAL_URL"),
    namespace: System.get_env("SURREAL_NS"),
    database: System.get_env("SURREAL_DB"),
    user: System.get_env("SURREAL_USER"),
    pass: System.get_env("SURREAL_PASS")
  ]

# Configure the endpoint
config :tennis_reserve, TennisReserveWeb.Endpoint,
  url: [host: "localhost"],
  adapter: Bandit.PhoenixAdapter,
  render_errors: [
    formats: [html: TennisReserveWeb.ErrorHTML, json: TennisReserveWeb.ErrorJSON],
    layout: false
  ],
  pubsub_server: TennisReserve.PubSub,
  live_view: [signing_salt: "mwBr0Lho"]

# Configure esbuild (the version is required)
config :esbuild,
  version: "0.25.4",
  tennis_reserve: [
    args:
      ~w(js/app.js --bundle --target=es2022 --outdir=../priv/static/assets/js --external:/fonts/* --external:/images/* --alias:@=.),
    cd: Path.expand("../assets", __DIR__),
    env: %{"NODE_PATH" => [Path.expand("../deps", __DIR__), Mix.Project.build_path()]}
  ]

# Configure tailwind (the version is required)
config :tailwind,
  version: "4.1.12",
  tennis_reserve: [
    args: ~w(
      --input=assets/css/app.css
      --output=priv/static/assets/app.css
    ),
    cd: Path.expand("..", __DIR__)
  ]

# Configure Elixir's Logger
config :logger, :default_formatter,
  format: "$time $metadata[$level] $message\n",
  metadata: [:request_id]

# Use Jason for JSON parsing in Phoenix
config :phoenix, :json_library, Jason

# Import environment specific config. This must remain at the bottom
# of this file so it overrides the configuration defined above.
import_config "#{config_env()}.exs"
