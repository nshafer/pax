defmodule Pax.Admin.Components do
  use Phoenix.Component
  alias Phoenix.LiveView.JS
  import Pax.Components
  import Pax.Util.String

  @doc """
  Includes the Pax Admin CSS and JS assets. Should be included in the `<head>` of your
  admin layout, for example:
      <head>
        ...
        <Pax.Admin.Components.assets />
        ...
      </head>
  """
  @doc type: :component
  attr :at, :string, default: "/pax"

  def assets(assigns) do
    ~H"""
    <link phx-track-static rel="stylesheet" href={Pax.Admin.Assets.asset_path(:css, @at, "pax_admin.css")} />
    <script defer phx-track-static type="text/javascript" src={Pax.Admin.Assets.asset_path(:js, @at, "pax_admin.js")}>
    </script>
    """
  end

  @doc """
  Includes the FontAwesome CSS asset for use in admin pages. Should be included in the `<head>` of your
  admin layout, for example:
      <head>
        ...
        <Pax.Admin.Components.fontawesome />
        ...
      </head>
  """

  @doc type: :component
  attr :at, :string, default: "/pax"

  def fontawesome(assigns) do
    ~H"""
    <link phx-track-static rel="stylesheet" href={Pax.Assets.static_path(@at, "fontawesome/css/all.min.css")} />
    """
  end

  attr :pax_admin, Pax.Admin, required: true

  def admin_title(assigns) do
    ~H"""
    <div class="admin-title">
      <%= if @pax_admin.title != nil do %>
        {@pax_admin.title}
      <% else %>
        <i class="fa-solid fa-fire-flame-curved"></i> Pax Admin
      <% end %>
    </div>
    """
  end

  slot :primary
  slot :secondary

  def admin_header(assigns) do
    ~H"""
    <div class="admin-header">
      <div :if={@primary != []} class="admin-header-section">
        {render_slot(@primary)}
      </div>
      <div :if={@secondary != []} class="admin-header-section">
        {render_slot(@secondary)}
      </div>
    </div>
    """
  end

  slot :primary
  slot :secondary

  def admin_sidebar(assigns) do
    ~H"""
    <div class="admin-sidebar">
      <div :if={@primary != []} class="admin-sidebar-section">
        {render_slot(@primary)}
      </div>
      <div :if={@secondary != []} class="admin-sidebar-section">
        {render_slot(@secondary)}
      </div>
    </div>
    """
  end

  attr :pax_admin, Pax.Admin, required: true
  attr :pax, Pax, default: nil
  attr :live_action, :atom, default: nil

  def admin_breadcrumbs(assigns) do
    ~H"""
    <div class="admin-breadcrumbs">
      <%= if @pax_admin.admin_mod do %>
        <.pax_link class="admin-breadcrumb-link" navigate={@pax_admin.admin_mod.dashboard_path()}>
          Dashboard
        </.pax_link>

        <%= if assigns[:pax] && @pax_admin.resource do %>
          <div class="admin-breadcrumb-divider">❯</div>
          <%= if @pax_admin.resource.section do %>
            <div class="admin-breadcrumb-text">
              {truncate(@pax_admin.resource.section.label, 25)}
            </div>
            <div class="admin-breadcrumb-divider">❯</div>
          <% end %>
          <.pax_link class="admin-breadcrumb-link" navigate={@pax.index_path}>
            {truncate(@pax_admin.resource.label, 25)}
          </.pax_link>
          <%= if @live_action == :new do %>
            <div class="admin-breadcrumb-divider">❯</div>
            <div class="admin-breadcrumb-edit">New</div>
          <% end %>

          <%= if @live_action == :show do %>
            <div class="admin-breadcrumb-divider">❯</div>
            <div class="admin-breadcrumb-text">
              {truncate(@pax.object_name, 25)}
            </div>
          <% end %>

          <%= if @live_action == :edit do %>
            <%= if @pax.show_path do %>
              <div class="admin-breadcrumb-divider">❯</div>
              <.pax_link class="admin-breadcrumb-link" navigate={@pax.show_path}>
                {truncate(@pax.object_name, 25)}
              </.pax_link>
            <% else %>
              <div class="admin-breadcrumb-text">
                {truncate(@pax.object_name, 25)}
              </div>
            <% end %>

            <div class="admin-breadcrumb-divider">❯</div>
            <div class="admin-breadcrumb-text">Edit</div>
          <% end %>
        <% end %>
      <% end %>
    </div>
    """
  end

  attr :pax_admin, Pax.Admin, required: true

  def admin_menu(assigns) do
    ~H"""
    <div class="admin-menu">
      <.admin_menu_link
        navigate={Pax.Admin.dashboard_path(@pax_admin.admin_mod)}
        active={@pax_admin.active == :dashboard}
        class="admin-menu-link-dashboard"
      >
        Dashboard
      </.admin_menu_link>

      <%= for group <- menu_tree(@pax_admin.menu) do %>
        <%= if group.section do %>
          <.admin_menu_section pax_admin={@pax_admin} section={group.section} entries={group.entries} />
        <% else %>
          <%= for entry <- group.entries do %>
            <.admin_menu_entry pax_admin={@pax_admin} entry={entry} />
          <% end %>
        <% end %>
      <% end %>
    </div>
    """
  end

  attr :pax_admin, Pax.Admin, required: true
  attr :section, Pax.Admin.Section, default: nil
  attr :entries, :list, default: []

  def admin_menu_section(assigns) do
    active = assigns.pax_admin.resource && assigns.section == assigns.pax_admin.resource.section
    assigns = Map.put(assigns, :active, active)

    ~H"""
    <div id={"admin_menu_section_#{@section.name}"} class={["admin-menu-section", @active && "expanded"]}>
      <button
        class="admin-menu-section-button"
        phx-click={JS.toggle_class("expanded", to: "#admin_menu_section_#{@section.name}")}
      >
        {truncate(@section.label, 35)}
      </button>
      <div class="admin-menu-section-indicator">
        <i class="fa-solid fa-chevron-right "></i>
      </div>
      <div class="admin-menu-section-body">
        <div class="admin-menu-section-contents">
          <%= for entry <- @entries do %>
            <.admin_menu_entry pax_admin={@pax_admin} entry={entry} indented={true} />
          <% end %>
        </div>
      </div>
    </div>
    """
  end

  attr :pax_admin, Pax.Admin, required: true
  attr :entry, :any, required: true, doc: "A `Pax.Admin.Resource` or a `Pax.Admin.Link`."
  attr :indented, :boolean, default: false

  def admin_menu_entry(%{entry: %Pax.Admin.Link{}} = assigns) do
    ~H"""
    <.admin_menu_link
      href={@entry.to}
      method={Atom.to_string(@entry.method)}
      target={@entry.target}
      data-confirm={@entry.confirm}
      indented={@indented}
    >
      <i :if={@entry.icon} class={["admin-menu-link-icon", @entry.icon]}></i>
      {truncate(@entry.label, 35)}
    </.admin_menu_link>
    """
  end

  def admin_menu_entry(assigns) do
    ~H"""
    <.admin_menu_link
      navigate={Pax.Admin.resource_index_path(@pax_admin.admin_mod, @entry.section, @entry)}
      active={@entry == @pax_admin.resource}
      indented={@indented}
    >
      {truncate(@entry.label, 35)}
    </.admin_menu_link>
    """
  end

  attr :class, :string, default: nil
  attr :active, :boolean, default: false
  attr :indented, :boolean, default: false

  attr :rest, :global, include: ~w(
    navigate patch href replace method csrf_token
    download hreflang referrerpolicy rel target type
  )

  slot :inner_block, required: true

  def admin_menu_link(assigns) do
    ~H"""
    <.link class={["admin-menu-link", @indented && "indented", @active && "active", @class]} {@rest}>
      {render_slot(@inner_block)}
    </.link>
    """
  end

  @doc """
  Renders the admin's navigation, for the header. By default it renders a menu button that opens the list
  of entries. With `expand: true` it renders the entries themselves.
  """
  attr :pax_admin, Pax.Admin, required: true

  def admin_navigation(assigns) do
    ~H"""
    <nav
      id="admin-navigation"
      class={["admin-navigation", !@pax_admin.navigation_opts[:expand] && "collapsed"]}
      phx-click-away={close_navigation()}
    >
      <button
        :if={!@pax_admin.navigation_opts[:expand]}
        type="button"
        class="admin-navigation-toggle"
        aria-label="Navigation"
        aria-haspopup="true"
        aria-expanded="false"
        aria-controls="admin-navigation-entries"
        phx-click={
          JS.toggle_class("open", to: "#admin-navigation")
          |> JS.toggle_attribute({"aria-expanded", "true", "false"})
        }
      >
        <i class="fa-solid fa-bars"></i>
      </button>
      <div id="admin-navigation-entries" class="admin-navigation-entries">
        <.admin_navigation_entry :for={entry <- @pax_admin.navigation} pax_admin={@pax_admin} entry={entry} />
      </div>
    </nav>
    """
  end

  defp close_navigation do
    JS.remove_class("open", to: "#admin-navigation")
    |> JS.set_attribute({"aria-expanded", "false"}, to: "#admin-navigation .admin-navigation-toggle")
  end

  attr :pax_admin, Pax.Admin, required: true
  attr :entry, :any, required: true, doc: "A `Pax.Admin.Resource` or a `Pax.Admin.Link`."

  def admin_navigation_entry(%{entry: %Pax.Admin.Link{}} = assigns) do
    ~H"""
    <.link
      class="admin-navigation-link"
      href={@entry.to}
      method={Atom.to_string(@entry.method)}
      target={@entry.target}
      data-confirm={@entry.confirm}
    >
      <i :if={@entry.icon} class={["admin-navigation-link-icon", @entry.icon]}></i>
      {truncate(@entry.label, 35)}
    </.link>
    """
  end

  def admin_navigation_entry(assigns) do
    ~H"""
    <.link
      class={["admin-navigation-link", @entry == @pax_admin.resource && "active"]}
      navigate={Pax.Admin.resource_index_path(@pax_admin.admin_mod, @entry.section, @entry)}
    >
      {truncate(@entry.label, 35)}
    </.link>
    """
  end

  # Groups the menu's entries into runs by section, in order: a run of entries outside any section, then a section's
  # entries, and so on.
  defp menu_tree(entries) do
    Enum.reduce(entries, {[], nil}, fn
      entry, {[], nil} ->
        {[%{section: entry.section, entries: [entry]}], entry.section}

      %{section: current_section} = entry, {[curr | rest], current_section} ->
        {[%{curr | entries: [entry | curr.entries]} | rest], current_section}

      entry, {acc, _current_section} ->
        {[%{section: entry.section, entries: [entry]} | acc], entry.section}
    end)
    |> elem(0)
    |> Enum.map(fn %{entries: entries} = group -> %{group | entries: Enum.reverse(entries)} end)
    |> Enum.reverse()
  end
end
