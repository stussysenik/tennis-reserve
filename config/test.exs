import Config

# We don't run a server during test. If one is required,
# you can enable the server option below.
config :tennis_reserve, TennisReserveWeb.Endpoint,
  http: [ip: {127, 0, 0, 1}, port: 4002],
  secret_key_base: "HHxI4uwMteAC8ZydYdqs3XvmZdxXjn0UVSWlDqsVFBSFc5nUBR/bBC2ZyYAxYass",
  server: false

# Print only warnings and errors during test
config :logger, level: :warning

# Initialize plugs at runtime for faster test compilation
config :phoenix, :plug_init_mode, :runtime

config :tennis_reserve, :admin,
  email: "admin@resort.com",
  password: "admin123"

# Enable helpful, but potentially expensive runtime checks
config :phoenix_live_view,
  enable_expensive_runtime_checks: true

# Sort query params output of verified routes for robust url comparisons
config :phoenix,
  sort_verified_routes_query_params: true
