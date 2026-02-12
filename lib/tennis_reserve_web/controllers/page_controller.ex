defmodule TennisReserveWeb.PageController do
  use TennisReserveWeb, :controller

  def redirect_home(conn, _params) do
    redirect(conn, to: "/client")
  end
end
