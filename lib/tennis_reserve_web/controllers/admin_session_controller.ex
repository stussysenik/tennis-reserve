defmodule TennisReserveWeb.AdminSessionController do
  use TennisReserveWeb, :controller

  def new(conn, _params) do
    render(conn, :new)
  end

  def create(conn, %{"admin" => params}) do
    email = params["email"]
    password = params["password"]

    if valid_admin?(email, password) do
      conn
      |> put_session(:admin_user, email)
      |> put_flash(:info, "Vítejte zpět.")
      |> redirect(to: "/admin/bookings")
    else
      conn
      |> put_flash(:error, "Neplatné přihlašovací údaje.")
      |> render(:new)
    end
  end

  def delete(conn, _params) do
    conn
    |> configure_session(drop: true)
    |> redirect(to: "/client")
  end

  defp valid_admin?(email, password) do
    admin_email = Application.get_env(:tennis_reserve, :admin, [])[:email]
    admin_password = Application.get_env(:tennis_reserve, :admin, [])[:password]

    not is_nil(admin_email) and not is_nil(admin_password) and
      email == admin_email and password == admin_password
  end
end
