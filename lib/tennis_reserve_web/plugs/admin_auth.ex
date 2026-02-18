defmodule TennisReserveWeb.AdminAuth do
  @moduledoc false

  import Plug.Conn
  import Phoenix.Controller

  def init(opts), do: opts

  def call(conn, _opts) do
    if get_session(conn, :admin_user) do
      conn
    else
      conn
      |> put_flash(:error, "Pro vstup do administrace se prosím přihlaste.")
      |> redirect(to: "/admin/login")
      |> halt()
    end
  end
end
