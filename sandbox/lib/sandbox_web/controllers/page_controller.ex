defmodule SandboxWeb.PageController do
  use SandboxWeb, :controller

  def home(conn, _params) do
    render(conn, :home)
  end

  # The sandbox has no real sign-in (see SandboxWeb.CurrentUser), so this only says so. It gives the admin's
  # header link a real DELETE route to send to.
  def sign_out(conn, _params) do
    conn
    |> put_flash(:info, "Signed out. The sandbox has no real sign-in, so nothing changed.")
    |> redirect(to: ~p"/")
  end
end
