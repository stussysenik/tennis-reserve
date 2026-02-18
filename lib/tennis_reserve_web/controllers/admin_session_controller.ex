defmodule TennisReserveWeb.AdminSessionController do
  use TennisReserveWeb, :controller

  def new(conn, _params) do
    render(conn, :new, demo_login: demo_login_credentials())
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
      |> render(:new, demo_login: demo_login_credentials())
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

  defp demo_login_credentials do
    admin = Application.get_env(:tennis_reserve, :admin, [])
    email = admin[:email]
    password = admin[:password]

    if is_binary(email) and email != "" and is_binary(password) and password != "" do
      %{email: email, password: password}
    else
      nil
    end
  end
end
