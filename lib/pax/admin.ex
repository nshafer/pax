defmodule Pax.Admin do
  @moduledoc """
  This module is used to define an admin for your application.

  > #### `use Pax.Admin` {: .info}
  >
  > When you `use Pax.Admin` this module will be imported to provide many convenience macros for defining the
  > layout of your Admin. It will declare `@behaviour Pax.Admin` and `@before_compile Pax.Admin`. It
  > will also define many attributes required by Pax.Admin for interoperability with your site. Finally it will define
  > several functions that can be used to generate paths and URLs to parts of your Admin.
  """

  import Phoenix.Component, only: [assign: 3]
  alias Pax.Admin.Config
  alias Pax.Admin.Section
  alias Pax.Admin.Resource
  alias Pax.Admin

  defstruct [:admin_mod, :config, :title, :resources, :active, :resource]

  @doc """
  Renders the dashboard page, replacing the default dashboard.
  """
  @callback render_dashboard(assigns :: map()) :: Phoenix.LiveView.Rendered.t()

  @doc """
  Renders every resource page in this admin, replacing the default. A resource's own `c:Pax.Admin.Resource.render/1`
  takes precedence.
  """
  @callback render_resource(assigns :: map()) :: Phoenix.LiveView.Rendered.t()

  @doc """
  Returns the admin's config at runtime, instead of the `config/1` macro. See `Pax.Admin.Config` for the keys.

  It is called when every page in the admin mounts, for example the dashboard and every resource page, before Pax is initialized.
  """
  @callback config(
              params :: Phoenix.LiveView.unsigned_params() | :not_mounted_at_router,
              session :: map(),
              socket :: Phoenix.LiveView.Socket.t()
            ) :: keyword() | map()

  @callback resources(
              params :: Phoenix.LiveView.unsigned_params() | :not_mounted_at_router,
              session :: map(),
              socket :: Phoenix.LiveView.Socket.t()
            ) :: nil | list()

  @optional_callbacks config: 3, resources: 3, render_dashboard: 1, render_resource: 1

  def assign_admin(socket_or_assigns, key, value)

  def assign_admin(%Phoenix.LiveView.Socket{} = socket, key, value) do
    pax =
      socket.assigns
      |> Map.get(:pax_admin, %Admin{})
      |> Map.put(key, value)

    assign(socket, :pax_admin, pax)
  end

  def assign_admin(%{} = assigns, key, value) do
    pax =
      assigns
      |> Map.get(:pax_admin, %Admin{})
      |> Map.put(key, value)

    assign(assigns, :pax_admin, pax)
  end

  def assign_admin(socket_or_assigns, keyword_or_map) when is_map(keyword_or_map) or is_list(keyword_or_map) do
    Enum.reduce(keyword_or_map, socket_or_assigns, fn {key, value}, acc ->
      assign_admin(acc, key, value)
    end)
  end

  @doc """
  This macro is used to define the Admin for your application. The `:router` option is required and should be
  the module name of your main site Router. This is required so that your Admin module can generate proper
  paths and urls for your Admin, which is used in the interface.

  ## Example

      use Pax.Admin, router: MyAppWeb.Router

  """
  defmacro __using__(opts) do
    router = Keyword.get(opts, :router, nil) || raise "missing :router option"

    quote do
      import Pax.Admin
      @before_compile Pax.Admin
      @behaviour Pax.Admin

      Module.put_attribute(__MODULE__, :pax_router, unquote(router))
      Module.put_attribute(__MODULE__, :pax_config, nil)
      Module.put_attribute(__MODULE__, :pax_current_section, nil)
      Module.register_attribute(__MODULE__, :pax_resources, accumulate: true)
      Module.put_attribute(__MODULE__, :pax_sections, %{})

      def dashboard_path(), do: Pax.Admin.dashboard_path(__MODULE__)

      def resource_index_path(section \\ nil, resource),
        do: Pax.Admin.resource_index_path(__MODULE__, section, resource)

      def resource_new_path(section \\ nil, resource),
        do: Pax.Admin.resource_new_path(__MODULE__, section, resource)

      def resource_show_path(section \\ nil, resource, object_ids),
        do: Pax.Admin.resource_show_path(__MODULE__, section, resource, object_ids)

      def resource_edit_path(section \\ nil, resource, object_ids),
        do: Pax.Admin.resource_edit_path(__MODULE__, section, resource, object_ids)

      def resource_index_url(conn_or_socket_or_endpoint_or_uri, section \\ nil, resource),
        do: Pax.Admin.resource_index_url(__MODULE__, conn_or_socket_or_endpoint_or_uri, section, resource)

      def resource_new_url(conn_or_socket_or_endpoint_or_uri, section \\ nil, resource),
        do: Pax.Admin.resource_new_url(__MODULE__, conn_or_socket_or_endpoint_or_uri, section, resource)

      def resource_show_url(conn_or_socket_or_endpoint_or_uri, section \\ nil, resource, object_ids),
        do: Pax.Admin.resource_show_url(__MODULE__, conn_or_socket_or_endpoint_or_uri, section, resource, object_ids)

      def resource_edit_url(conn_or_socket_or_endpoint_or_uri, section \\ nil, resource, object_ids),
        do: Pax.Admin.resource_edit_url(__MODULE__, conn_or_socket_or_endpoint_or_uri, section, resource, object_ids)
    end
  end

  @doc """
  Sets the admin's config, as a keyword list or map. See `Pax.Admin.Config` for the keys.

  The config is kept unevaluated and compiled into a function, so values can be anonymous functions. It is validated
  when an admin page mounts.

  ## Example

      config title: "My Admin"
  """
  defmacro config(opts) do
    quote do
      Pax.Admin.__config__(__MODULE__, unquote(Macro.escape(opts)))
    end
  end

  def __config__(admin_mod, quoted_opts) do
    if Module.get_attribute(admin_mod, :pax_config) != nil do
      raise "config can only be set once"
    end

    Module.put_attribute(admin_mod, :pax_config, quoted_opts)
  end

  @doc """
  Returns the validated config for an admin, from its `c:config/3` callback or its `config/1` macro.
  """
  def config_for(admin_mod, params, session, socket) do
    {config_data, source} =
      if Code.ensure_loaded?(admin_mod) and function_exported?(admin_mod, :config, 3) do
        {admin_mod.config(params, session, socket), "returned from #{inspect(admin_mod)}.config/3"}
      else
        {admin_mod.__pax__(:config), "given to config in #{inspect(admin_mod)}"}
      end

    if not (is_list(config_data) or is_map(config_data)) do
      raise ArgumentError, "invalid config #{source}, must be a keyword list or map: #{inspect(config_data)}"
    end

    Pax.Config.validate!(Config.config_spec(), config_data)
  end

  @doc false
  # Assigns the admin's validated config, and the values resolved from it. Run this after the rest of the admin's
  # assigns, so config functions can use them.
  def assign_config(socket, admin_mod, params, session) do
    config = config_for(admin_mod, params, session, socket)

    socket
    |> assign_admin(config: config)
    |> assign_admin(title: Pax.Config.get(config, :title, [socket]))
  end

  defmacro section(name, opts \\ [], do: body) when is_atom(name) and is_list(opts) do
    quote do
      Pax.Admin.__section__(__MODULE__, unquote(name), unquote(opts))

      try do
        unquote(body)
      after
        Module.put_attribute(__MODULE__, :pax_current_section, nil)
      end
    end
  end

  def __section__(admin_mod, name, opts) do
    case Module.get_attribute(admin_mod, :pax_current_section) do
      nil ->
        put_section(admin_mod, name, opts)

      _ ->
        current_section = Module.get_attribute(admin_mod, :pax_current_section)
        raise "cannot embed section '#{name}' inside another section '#{current_section.name}'"
    end
  end

  defp put_section(admin_mod, name, opts) do
    sections = Module.get_attribute(admin_mod, :pax_sections)

    if Map.has_key?(sections, name) do
      raise_duplicate_section!(name)
    else
      section = %Section{
        name: name,
        path: to_string(name),
        label: Keyword.get_lazy(opts, :label, fn -> Pax.Util.Introspection.resource_name_to_label(name) end)
      }

      Module.put_attribute(admin_mod, :pax_current_section, section)
      Module.put_attribute(admin_mod, :pax_sections, Map.put(sections, name, section))
    end
  end

  defmacro resource(name, resource_mod, opts \\ []) when is_atom(name) and is_list(opts) do
    quote do
      Pax.Admin.__resource__(__MODULE__, unquote(name), unquote(resource_mod), unquote(opts))
    end
  end

  def __resource__(admin_mod, name, resource_mod, opts \\ []) do
    current_section = Module.get_attribute(admin_mod, :pax_current_section)
    resources = Module.get_attribute(admin_mod, :pax_resources)
    exists? = Enum.any?(resources, &match?(%{section: ^current_section, name: ^name}, &1))

    if exists? do
      raise_duplicate_resource!(name, current_section)
    else
      Module.put_attribute(admin_mod, :pax_resources, %Resource{
        name: name,
        path: to_string(name),
        label: Keyword.get_lazy(opts, :label, fn -> Pax.Util.Introspection.resource_name_to_label(name) end),
        section: current_section,
        mod: resource_mod,
        opts: opts
      })
    end
  end

  # TODO: add link, page, etc macros

  def resources_for(admin_mod, params, session, socket) do
    if Code.ensure_loaded?(admin_mod) and function_exported?(admin_mod, :resources, 3) do
      resources = admin_mod.resources(params, session, socket)
      check_duplicate_sections!(resources)

      resources
      |> merge_resources(nil)
      |> List.flatten()
      |> Enum.reverse()
      |> check_duplicate_resources!()
    else
      admin_mod.__pax__(:resources)
    end
  end

  # Merge the tree of resources into a flat list, with every resource containing the section it is in.
  # This mimics how the macros work.
  defp merge_resources(resources, current_section) when is_list(resources) do
    for resource <- resources, reduce: {[], current_section} do
      {acc, current_section} -> {[parse_resource(resource, current_section) | acc], current_section}
    end
    |> elem(0)
  end

  defp merge_resources(resources, _current_section) do
    raise "invalid resources format: #{inspect(resources)}"
  end

  # This is an example of a complex return from the resources callback:
  #
  # def resources(_params, _session, _socket) do
  #   [
  #     label: %{label: "Record Labels", resource: MyappWeb.MainAdmin.LabelResource},       <- C
  #     artist: %{resource: MyappWeb.MainAdmin.ArtistResource, some_opt: "asdf"},    <- C
  #     library: [                                                                     <- A
  #       label: %{resource: MyappWeb.MainAdmin.LabelResource},                      <- C
  #       artist: %{resource: MyappWeb.MainAdmin.ArtistResource},                    <- C
  #       album: %{resource: MyappWeb.MainAdmin.AlbumResource}                       <- C
  #     ],
  #     library2: %{                                                                   <- B
  #       label: "Music Library Two",
  #       resources: [
  #         album: %{resource: MyappWeb.MainAdmin.AlbumResource}                     <- C
  #       ]
  #     }
  #   ]
  # end
  #
  # Comments below explain the parsing logic, with the letters pointing to specific lines they deal with marked above.

  # A. Parse this entry as section name and list of resources to go in it
  defp parse_resource({section_name, resources}, nil) when is_atom(section_name) and is_list(resources) do
    merge_resources(resources, %Section{
      name: section_name,
      path: to_string(section_name),
      label: Pax.Util.Introspection.resource_name_to_label(section_name)
    })
  end

  # If we are inside a section, then we don't allow embedding another section inside it.
  defp parse_resource({name, resources}, current_section) when is_atom(name) and is_list(resources) do
    raise "cannot embed section '#{name}' inside another section '#{current_section.name}'"
  end

  # B. Parse a section name and a map with the :resources key in it as a section with extra metadata, and the
  #    resources key pointing to a list of resources to go in it.
  defp parse_resource({section_name, %{resources: resources} = section}, nil) when is_atom(section_name) do
    merge_resources(resources, %Section{
      name: section_name,
      path: to_string(section_name),
      label: Map.get_lazy(section, :label, fn -> Pax.Util.Introspection.resource_name_to_label(section_name) end)
    })
  end

  # If we are inside a section, then we don't allow embedding another section inside it.
  defp parse_resource({name, %{resources: resources}}, current_section) when is_atom(name) and is_list(resources) do
    raise "cannot embed section '#{name}' inside another section '#{current_section.name}'"
  end

  # C. Treat an entry as a Resource if there is the :resource key in it. The current_section can be nil.
  defp parse_resource({resource_name, %{resource: resource_mod} = resource}, current_section)
       when is_atom(resource_name) do
    %Resource{
      name: resource_name,
      path: to_string(resource_name),
      label: Map.get_lazy(resource, :label, fn -> Pax.Util.Introspection.resource_name_to_label(resource_name) end),
      section: current_section,
      mod: resource_mod,
      opts: Map.drop(resource, [:label, :resource]) |> Keyword.new()
    }
  end

  # TODO: parse links, pages, etc

  # Handle invalid resources
  defp parse_resource({name, resource}, nil) do
    raise "invalid resource #{inspect(name)}: '#{inspect(resource)}'"
  end

  defp parse_resource({name, resource}, current_section) do
    raise "invalid resource #{inspect(name)}: '#{inspect(resource)}' in section '#{inspect(current_section.name)}'"
  end

  defp parse_resource(arg, nil) do
    raise "invalid resource #{inspect(arg)}"
  end

  defp parse_resource(arg, current_section) do
    raise "invalid resource #{inspect(arg)} in section '#{inspect(current_section.name)}'"
  end

  # The macros reject duplicate sections and resources as they are declared, so check the runtime resources the same way.
  # Sections are checked before merging, since a section's resources are spread through the merged list.
  defp check_duplicate_sections!(resources) when is_list(resources) do
    Enum.reduce(resources, MapSet.new(), fn
      {name, section}, seen when is_atom(name) and (is_list(section) or is_map_key(section, :resources)) ->
        if MapSet.member?(seen, name), do: raise_duplicate_section!(name), else: MapSet.put(seen, name)

      _resource, seen ->
        seen
    end)
  end

  defp check_duplicate_sections!(_resources), do: :ok

  defp check_duplicate_resources!(resources) do
    Enum.reduce(resources, MapSet.new(), fn %Resource{name: name, section: section}, seen ->
      key = {section && section.name, name}
      if MapSet.member?(seen, key), do: raise_duplicate_resource!(name, section), else: MapSet.put(seen, key)
    end)

    resources
  end

  defp raise_duplicate_section!(name) do
    raise "duplicate section '#{name}'"
  end

  defp raise_duplicate_resource!(name, nil) do
    raise "duplicate resource '#{name}'"
  end

  defp raise_duplicate_resource!(name, section) do
    raise "duplicate resource '#{name}' in section '#{section.name}'"
  end

  def match_resource(resources, nil, resource_name) when is_atom(resource_name) do
    Enum.find(resources, &match?(%Resource{section: nil, name: ^resource_name}, &1))
  end

  def match_resource(resources, nil, resource_path) when is_binary(resource_path) do
    Enum.find(resources, &match?(%Resource{section: nil, path: ^resource_path}, &1))
  end

  def match_resource(resources, section_name, resource_name) when is_atom(section_name) and is_atom(resource_name) do
    Enum.find(resources, &match?(%Resource{section: %{name: ^section_name}, name: ^resource_name}, &1))
  end

  def match_resource(resources, section_path, resource_path)
      when is_binary(section_path) and is_binary(resource_path) do
    Enum.find(resources, &match?(%Resource{section: %{path: ^section_path}, path: ^resource_path}, &1))
  end

  # TODO: if the user's router.ex does not `use Pax.Admin.Router` then we should raise an error here
  #       Right now there is just a warning during compilation
  #
  #   warning: SandboxWeb.Router.__pax__/1 is undefined or private
  #   │
  # 1 │ defmodule SandboxWeb.Admin do
  #   │ ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
  #   │
  #   └─ lib/sandbox_web/admin.ex:1: SandboxWeb.Admin.__pax__/1

  # TODO: raise if an admin both defines a callback and uses the equivalent macros, since the callback silently wins:
  #       `config/1` with the `config` macro, and `resources/3` with the `section` and `resource` macros.
  defmacro __before_compile__(env) do
    quote do
      def __pax__(:router), do: @pax_router
      def __pax__(:path), do: @pax_router.__pax__(:paths) |> Map.get(__MODULE__)
      def __pax__(:config), do: unquote(Module.get_attribute(env.module, :pax_config) || [])

      @pax_resources_sorted Module.delete_attribute(__MODULE__, :pax_resources) |> Enum.reverse()
      def __pax__(:resources), do: @pax_resources_sorted

      defmodule DashboardLive do
        use Phoenix.LiveView, container: {:div, class: "admin admin-layout"}

        def render(assigns), do: Pax.Admin.Dashboard.Live.render(unquote(env.module), assigns)

        def mount(params, session, socket),
          do: Pax.Admin.Dashboard.Live.mount(unquote(env.module), params, session, socket)
      end

      defmodule ResourceLive do
        use Phoenix.LiveView, container: {:div, class: "admin admin-layout"}
        use Pax.Interface

        def render(assigns), do: Pax.Admin.Resource.Live.render(unquote(env.module), assigns)

        def pax_init(params, session, socket),
          do: Pax.Admin.Resource.Live.pax_init(unquote(env.module), params, session, socket)

        defdelegate pax_adapter(socket), to: Pax.Admin.Resource.Live
        defdelegate pax_plugins(socket), to: Pax.Admin.Resource.Live
        defdelegate pax_config(socket), to: Pax.Admin.Resource.Live
        defdelegate handle_params(params, uri, socket), to: Pax.Admin.Resource.Live
        defdelegate count_objects(criteria, socket), to: Pax.Admin.Resource.Live
        defdelegate list_objects(criteria, socket), to: Pax.Admin.Resource.Live
        defdelegate new_object(socket), to: Pax.Admin.Resource.Live
        defdelegate get_object(lookup, criteria, socket), to: Pax.Admin.Resource.Live
        defdelegate change_object(object, socket), to: Pax.Admin.Resource.Live
        defdelegate validate_object(object, change_data, params, socket), to: Pax.Admin.Resource.Live
        defdelegate create_object(object, change_data, params, socket), to: Pax.Admin.Resource.Live
        defdelegate update_object(object, change_data, params, socket), to: Pax.Admin.Resource.Live
      end
    end
  end

  def dashboard_path(admin_mod) do
    path = admin_mod.__pax__(:path)
    "#{path}"
  end

  defp section_path(nil), do: nil
  defp section_path(%Section{} = section), do: encode_path(section)
  defp section_path(section_path) when is_binary(section_path), do: encode_path(section_path)
  defp section_path(section_name) when is_atom(section_name), do: encode_path(section_name)
  defp section_path(arg), do: raise("invalid section path: #{inspect(arg)}")

  defp resource_path(%Resource{} = resource), do: encode_path(resource)
  defp resource_path(resource_path) when is_binary(resource_path), do: encode_path(resource_path)
  defp resource_path(resource_name) when is_atom(resource_name), do: encode_path(resource_name)
  defp resource_path(arg), do: raise("invalid resource path: #{inspect(arg)}")

  defp object_path(object_ids) when is_list(object_ids) do
    object_ids
    |> Enum.map(&encode_path/1)
    |> Enum.join("/")
  end

  defp encode_path(path) do
    path
    |> Phoenix.Param.to_param()
    |> URI.encode(&URI.char_unreserved?/1)
  end

  def resource_index_path(admin_mod, section \\ nil, resource) do
    path = admin_mod.__pax__(:path)
    section_path = section_path(section)
    resource_path = resource_path(resource)

    cond do
      section_path -> "#{path}/#{section_path}/r/#{resource_path}"
      true -> "#{path}/r/#{resource_path}"
    end
  end

  def resource_new_path(admin_mod, section \\ nil, resource) do
    path = admin_mod.__pax__(:path)
    section_path = section_path(section)
    resource_path = resource_path(resource)

    cond do
      section_path -> "#{path}/#{section_path}/r/#{resource_path}/new"
      true -> "#{path}/r/#{resource_path}/new"
    end
  end

  @doc """
  Get the path to the show page for a resource object.
  """
  def resource_show_path(admin_mod, section \\ nil, resource, object_ids) do
    path = admin_mod.__pax__(:path)
    section_path = section_path(section)
    resource_path = resource_path(resource)
    object_path = object_path(object_ids)

    cond do
      section_path -> "#{path}/#{section_path}/r/#{resource_path}/#{object_path}"
      true -> "#{path}/r/#{resource_path}/#{object_path}"
    end
  end

  @doc """
  Get the path to the show page for a resource object.
  """
  def resource_edit_path(admin_mod, section \\ nil, resource, object_ids) do
    path = admin_mod.__pax__(:path)
    section_path = section_path(section)
    resource_path = resource_path(resource)
    object_path = object_path(object_ids)

    cond do
      section_path -> "#{path}/#{section_path}/r/#{resource_path}/edit/#{object_path}"
      true -> "#{path}/r/#{resource_path}/edit/#{object_path}"
    end
  end

  def resource_index_url(admin_mod, conn_or_socket_or_endpoint_or_uri, section, resource) do
    path = resource_index_path(admin_mod, section, resource)
    Phoenix.VerifiedRoutes.unverified_url(conn_or_socket_or_endpoint_or_uri, path)
  end

  def resource_new_url(admin_mod, conn_or_socket_or_endpoint_or_uri, section, resource) do
    path = resource_new_path(admin_mod, section, resource)
    Phoenix.VerifiedRoutes.unverified_url(conn_or_socket_or_endpoint_or_uri, path)
  end

  def resource_show_url(admin_mod, conn_or_socket_or_endpoint_or_uri, section \\ nil, resource, object_ids) do
    path = resource_show_path(admin_mod, section, resource, object_ids)
    Phoenix.VerifiedRoutes.unverified_url(conn_or_socket_or_endpoint_or_uri, path)
  end

  def resource_edit_url(admin_mod, conn_or_socket_or_endpoint_or_uri, section \\ nil, resource, object_ids) do
    path = resource_edit_path(admin_mod, section, resource, object_ids)
    Phoenix.VerifiedRoutes.unverified_url(conn_or_socket_or_endpoint_or_uri, path)
  end
end
