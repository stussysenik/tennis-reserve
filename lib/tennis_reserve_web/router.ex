defmodule TennisReserveWeb.Router do
  use TennisReserveWeb, :router

  pipeline :browser do
    plug :accepts, ["html"]
    plug :fetch_session
    plug :fetch_live_flash
    plug :put_root_layout, html: {TennisReserveWeb.Layouts, :root}
    plug :protect_from_forgery
    plug :put_secure_browser_headers
  end

  pipeline :api do
    plug :accepts, ["json"]
  end

  pipeline :admin_auth do
    plug TennisReserveWeb.AdminAuth
  end

  scope "/", TennisReserveWeb do
    pipe_through :browser

    get "/", PageController, :redirect_home
    live "/client", Client.BookingLive
  end

  scope "/admin", TennisReserveWeb do
    pipe_through :browser

    get "/login", AdminSessionController, :new
    post "/login", AdminSessionController, :create
    delete "/logout", AdminSessionController, :delete
  end

  scope "/admin", TennisReserveWeb do
    pipe_through [:browser, :admin_auth]

    get "/bookings/export", AdminExportController, :bookings
    live "/bookings", Admin.BookingLive
  end

  # Other scopes may use custom stacks.
  # scope "/api", TennisReserveWeb do
  #   pipe_through :api
  # end

  # Enable LiveDashboard in development
  if Application.compile_env(:tennis_reserve, :dev_routes) do
    # If you want to use the LiveDashboard in production, you should put
    # it behind authentication and allow only admins to access it.
    # If your application does not have an admins-only section yet,
    # you can use Plug.BasicAuth to set up some basic authentication
    # as long as you are also using SSL (which you should anyway).
    import Phoenix.LiveDashboard.Router

    scope "/dev" do
      pipe_through :browser

      live_dashboard "/dashboard", metrics: TennisReserveWeb.Telemetry
    end
  end
end
