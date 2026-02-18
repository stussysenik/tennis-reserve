defmodule TennisReserveWeb.Layouts do
  @moduledoc """
  This module holds layouts and related functionality
  used by your application.
  """
  use TennisReserveWeb, :html

  # Embed all files in layouts/* within this module.
  # The default root.html.heex file contains the HTML
  # skeleton of your application, namely HTML headers
  # and other static content.
  embed_templates "layouts/*"

  @doc """
  Renders your app layout.

  This function is typically invoked from every template,
  and it often contains your application menu, sidebar,
  or similar.

  ## Examples

      <Layouts.app flash={@flash}>
        <h1>Content</h1>
      </Layouts.app>

  """
  attr :flash, :map, required: true, doc: "the map of flash messages"

  attr :current_scope, :map,
    default: nil,
    doc: "the current [scope](https://hexdocs.pm/phoenix/scopes.html)"

  slot :inner_block, required: true

  def app(assigns) do
    assigns = assign(assigns, :build_badge, TennisReserve.BuildInfo.badge())

    ~H"""
    <header class="app-nav" id="app-nav">
      <a href="/" class="brand-link" id="app-brand-link">
        <img src={~p"/images/logo.svg"} width="34" alt="Logo Tenis Čechie" />
        <span class="brand-title">Tenis Čechie</span>
      </a>
      <nav class="app-nav-links" id="app-nav-links">
        <.link
          navigate={~p"/client"}
          class={"link" <> if(@current_scope == :client, do: " active", else: "")}
        >
          Klient
        </.link>
        <.link
          navigate={~p"/admin/bookings"}
          class={"link" <> if(@current_scope == :admin, do: " active", else: "")}
        >
          Admin
        </.link>
      </nav>
      <div class="app-nav-cta">
        <button
          id="app-motion-toggle"
          type="button"
          class="btn-ghost motion-toggle"
          phx-hook="MotionToggle"
          aria-label="Přepnout animace"
          title="Přepnout animace"
        >
          <.icon name="hero-cog-6-tooth" class="size-4" />
          <span class="motion-toggle-label" data-role="motion-label">Animace zapnuté</span>
        </button>
        <.link
          :if={@current_scope == :client}
          navigate={~p"/client#client-booking-form"}
          class="btn-ghost"
        >
          Rezervovat
        </.link>
        <.link
          :if={@current_scope == :admin}
          navigate={~p"/admin/bookings#admin-ledger-list"}
          class="btn-ghost"
        >
          Fronta
        </.link>
      </div>
    </header>

    <main class="app-main">{render_slot(@inner_block)}</main>

    <div class="build-badge build-badge-floating" id="app-build-badge" title={@build_badge.detail}>
      <span class="build-label">Build</span>
      <span class="build-number">{@build_badge.number}</span>
    </div>

    <.flash_group flash={@flash} />
    """
  end

  @doc """
  Shows the flash group with standard titles and content.

  ## Examples

      <.flash_group flash={@flash} />
  """
  attr :flash, :map, required: true, doc: "the map of flash messages"
  attr :id, :string, default: "flash-group", doc: "the optional id of flash container"

  def flash_group(assigns) do
    ~H"""
    <div id={@id} aria-live="polite">
      <.flash kind={:info} flash={@flash} />
      <.flash kind={:error} flash={@flash} />

      <.flash
        id="client-error"
        kind={:error}
        title={gettext("We can't find the internet")}
        phx-disconnected={show(".phx-client-error #client-error") |> JS.remove_attribute("hidden")}
        phx-connected={hide("#client-error") |> JS.set_attribute({"hidden", ""})}
        hidden
      >
        {gettext("Attempting to reconnect")}
        <.icon name="hero-arrow-path" class="ml-1 size-3 motion-safe:animate-spin" />
      </.flash>

      <.flash
        id="server-error"
        kind={:error}
        title={gettext("Something went wrong!")}
        phx-disconnected={show(".phx-server-error #server-error") |> JS.remove_attribute("hidden")}
        phx-connected={hide("#server-error") |> JS.set_attribute({"hidden", ""})}
        hidden
      >
        {gettext("Attempting to reconnect")}
        <.icon name="hero-arrow-path" class="ml-1 size-3 motion-safe:animate-spin" />
      </.flash>
    </div>
    """
  end

  @doc """
  Provides dark vs light theme toggle based on themes defined in app.css.

  See <head> in root.html.heex which applies the theme before page load.
  """
  def theme_toggle(assigns) do
    ~H"""
    <div class="card relative flex flex-row items-center border-2 border-base-300 bg-base-300 rounded-full">
      <div class="absolute w-1/3 h-full rounded-full border-1 border-base-200 bg-base-100 brightness-200 left-0 [[data-theme=light]_&]:left-1/3 [[data-theme=dark]_&]:left-2/3 transition-[left]" />

      <button
        class="flex p-2 cursor-pointer w-1/3"
        phx-click={JS.dispatch("phx:set-theme")}
        data-phx-theme="system"
      >
        <.icon name="hero-computer-desktop-micro" class="size-4 opacity-75 hover:opacity-100" />
      </button>

      <button
        class="flex p-2 cursor-pointer w-1/3"
        phx-click={JS.dispatch("phx:set-theme")}
        data-phx-theme="light"
      >
        <.icon name="hero-sun-micro" class="size-4 opacity-75 hover:opacity-100" />
      </button>

      <button
        class="flex p-2 cursor-pointer w-1/3"
        phx-click={JS.dispatch("phx:set-theme")}
        data-phx-theme="dark"
      >
        <.icon name="hero-moon-micro" class="size-4 opacity-75 hover:opacity-100" />
      </button>
    </div>
    """
  end
end
