defmodule Pax.Admin.Resource.Live do
  use Phoenix.Component
  import Pax.Admin, only: [assign_admin: 2, assign_admin: 3], warn: false

  def render(admin_mod, assigns) do
    resource_mod = assigns.pax_admin.resource.mod

    cond do
      function_exported?(resource_mod, :render, 1) -> resource_mod.render(assigns)
      function_exported?(admin_mod, :render_resource, 1) -> admin_mod.render_resource(assigns)
      true -> render(assigns)
    end
  end

  def render(assigns) do
    ~H"""
    <%= if assigns[:pax] do %>
      <Pax.Interface.Components.pax_interface pax={@pax} />
    <% else %>
      <div class="admin-loading">
        Loading...
      </div>
    <% end %>
    """
  end

  # Pax.Interface callbacks

  def pax_init(admin_mod, params, session, socket) do
    socket =
      socket
      |> assign_admin(admin_mod: admin_mod)
      |> assign_admin(active: :resource)
      |> Pax.Admin.assign_menus(admin_mod, params, session)

    %{menu: menu, navigation: navigation} = socket.assigns.pax_admin
    resource = get_resource(menu ++ navigation, params)

    socket =
      socket
      |> assign_admin(resource: resource)
      |> Pax.Admin.assign_config(admin_mod, params, session)

    resource.mod.init(params, session, socket)

    # TODO: make this configurable to skip the init call for unconnected sockets?
    # if Phoenix.LiveView.connected?(socket) do
    # resource.mod.init(params, session, socket)
    # else
    #   {:skip, socket}
    # end
  end

  def handle_params(_params, _uri, socket) do
    {:noreply,
     socket
     |> assign_page_title()}
  end

  defp assign_page_title(socket) do
    %{resource: resource} = socket.assigns.pax_admin
    resource_label = Pax.Util.String.truncate(resource.label, 50)
    pax = socket.assigns[:pax]

    if pax == nil do
      assign(socket, page_title: resource_label)
    else
      case pax.action do
        :show ->
          assign(socket, page_title: "#{Pax.Util.String.truncate(pax.object_name, 50)} · #{resource_label}")

        :edit ->
          assign(socket, page_title: "Edit: #{Pax.Util.String.truncate(pax.object_name, 45)} · #{resource_label}")

        :new ->
          assign(socket, page_title: "New #{Pax.Util.String.truncate(pax.singular_name, 50)} · #{resource_label}")

        :delete ->
          assign(socket, page_title: "Delete: #{Pax.Util.String.truncate(pax.object_name, 45)} · #{resource_label}")

        _ ->
          assign(socket, page_title: resource_label)
      end
    end
  end

  # A resource's path is the same whether it is in the menu or the navigation, so it is found in either.
  defp get_resource(entries, params) do
    section = Map.get(params, "section")
    resource = Map.get(params, "resource")

    case Pax.Admin.match_resource(entries, section, resource) do
      nil -> raise Pax.Admin.ResourceNotFoundError.exception(section: section, resource: resource)
      %{} = resource -> resource
    end
  end

  def pax_adapter(socket) do
    resource_mod = socket.assigns.pax_admin.resource.mod

    # Set the resource_mod as the callback_module for the adapter if none were specified
    case resource_mod.adapter(socket) do
      nil -> nil
      {adapter, callback_module, adapter_opts} -> {adapter, callback_module, adapter_opts}
      {adapter, adapter_opts} -> {adapter, resource_mod, adapter_opts}
      adapter when is_atom(adapter) -> {adapter, resource_mod, []}
      _ -> raise ArgumentError, "Invalid adapter returned from #{inspect(resource_mod)}.adapter/1"
    end
  end

  def pax_plugins(socket) do
    resource_mod = socket.assigns.pax_admin.resource.mod

    case resource_mod.plugins(socket) do
      plugins when is_list(plugins) -> plugins
      _ -> raise ArgumentError, "Invalid plugins returned from #{inspect(resource_mod)}.plugins/1"
    end
  end

  def pax_config(socket) do
    resource_mod = socket.assigns.pax_admin.resource.mod

    case resource_mod.config(socket) do
      config_data when is_map(config_data) -> merge_config(config_data)
      config_data when is_list(config_data) -> merge_config(Map.new(config_data))
      _ -> raise ArgumentError, "Invalid config returned from #{inspect(resource_mod)}.config/1"
    end
  end

  defp merge_config(config_data) when is_map(config_data) do
    default_config_data = %{
      lookup_glob: "ids",
      index_path: &index_path/1,
      new_path: &new_path/1,
      show_path: &show_path/2,
      edit_path: &edit_path/2
    }

    Map.merge(default_config_data, config_data)
  end

  def index_path(socket) do
    %{admin_mod: admin_mod, resource: resource} = socket.assigns.pax_admin

    Pax.Admin.resource_index_path(admin_mod, resource.section, resource)
  end

  def new_path(socket) do
    %{admin_mod: admin_mod, resource: resource} = socket.assigns.pax_admin

    Pax.Admin.resource_new_path(admin_mod, resource.section, resource)
  end

  def show_path(object, socket) do
    %{admin_mod: admin_mod, resource: resource} = socket.assigns.pax_admin
    object_ids = object_ids(object, socket)

    Pax.Admin.resource_show_path(admin_mod, resource.section, resource, object_ids)
  end

  def edit_path(object, socket) do
    %{admin_mod: admin_mod, resource: resource} = socket.assigns.pax_admin
    object_ids = object_ids(object, socket)

    Pax.Admin.resource_edit_path(admin_mod, resource.section, resource, object_ids)
  end

  # Build a list of ids for this object based on the value of the `id_fields` config option. These will be appended to
  # the path by the admin module, separated by slashes, so they match the default `/*ids` glob in the default routes.
  defp object_ids(object, socket) do
    %{id_fields: id_fields} = socket.assigns.pax

    for id_field <- id_fields do
      Map.get(object, id_field)
    end
  end

  # Pax.Interface.Index callbacks

  def count_objects(criteria, socket) do
    %{resource: resource} = socket.assigns.pax_admin
    resource.mod.count_objects(criteria, socket)
  end

  def list_objects(criteria, socket) do
    %{resource: resource} = socket.assigns.pax_admin
    resource.mod.list_objects(criteria, socket)
  end

  # Pax.Interface.Detail callbacks

  def new_object(socket) do
    %{resource: resource} = socket.assigns.pax_admin
    resource.mod.new_object(socket)
  end

  def get_object(lookup, criteria, socket) do
    %{resource: resource} = socket.assigns.pax_admin
    resource.mod.get_object(lookup, criteria, socket)
  end

  def change_object(object, socket) do
    %{resource: resource} = socket.assigns.pax_admin
    resource.mod.change_object(object, socket)
  end

  def validate_object(object, change_data, params, socket) do
    %{resource: resource} = socket.assigns.pax_admin
    resource.mod.validate_object(object, change_data, params, socket)
  end

  def create_object(object, change_data, params, socket) do
    %{resource: resource} = socket.assigns.pax_admin
    resource.mod.create_object(object, change_data, params, socket)
  end

  def update_object(object, change_data, params, socket) do
    %{resource: resource} = socket.assigns.pax_admin
    resource.mod.update_object(object, change_data, params, socket)
  end
end
