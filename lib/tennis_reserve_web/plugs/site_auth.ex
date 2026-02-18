defmodule TennisReserveWeb.SiteAuth do
  @moduledoc "Simple site-wide basic auth. Active only when :site_password is configured."

  def init(opts), do: opts

  def call(conn, _opts) do
    case Application.get_env(:tennis_reserve, :site_password) do
      nil -> conn
      "" -> conn
      password -> Plug.BasicAuth.basic_auth(conn, username: "tennis", password: password)
    end
  end
end
