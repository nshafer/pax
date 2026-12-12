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
  alias Pax.Admin.Link
  alias Pax.Admin

  defstruct [:admin_mod, :config, :title, :menu, :menu_opts, :navigation, :navigation_opts, :active, :resource]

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

  @doc """
  Returns the admin's menu at runtime, instead of the `menu/2` macro. The menu is the sidebar.

  It returns a keyword list. Each key is an entry's name, and each value is a map with exactly one *kind key*, which
  says what the entry is and holds its main argument. The other keys in the map are the entry's options.

    * `resource: MyResource` - a `Pax.Admin.Resource`. Its options are the same as for the `resource/3` macro.
    * `link: "/path"` - a `Pax.Admin.Link`, to a path or URL. Its options are the same as for the `link/4` macro.

  A section is a keyword list of entries, or a map with the `:entries` key holding that list, and an optional
  `:label`. Sections cannot be nested. To set the menu's options, return `{entries, opts}`. See `menu/2` for the
  options.

      def menu(_params, _session, _socket) do
        [
          books: %{resource: MyAppWeb.Admin.BookResource},
          library: %{
            label: "The Library",
            entries: [
              authors: %{resource: MyAppWeb.Admin.AuthorResource, label: "Writers"},
              catalog: %{link: "https://catalog.example.com", label: "Catalog", target: "_blank"}
            ]
          }
        ]
      end
  """
  @callback menu(
              params :: Phoenix.LiveView.unsigned_params() | :not_mounted_at_router,
              session :: map(),
              socket :: Phoenix.LiveView.Socket.t()
            ) :: keyword() | {keyword(), keyword()}

  @doc """
  Returns the admin's navigation at runtime, instead of the `navigation/2` macro. The navigation is shown in the
  header.

  It returns entries in the same format as `c:menu/3`, without sections. To set the navigation's options, return
  `{entries, opts}`. See `navigation/2` for the options.

      def navigation(_params, _session, _socket) do
        {[sign_out: %{link: "/admin/sign-out", label: "Sign out", method: :delete}], expand: true}
      end
  """
  @callback navigation(
              params :: Phoenix.LiveView.unsigned_params() | :not_mounted_at_router,
              session :: map(),
              socket :: Phoenix.LiveView.Socket.t()
            ) :: keyword() | {keyword(), keyword()}

  @optional_callbacks config: 3, menu: 3, navigation: 3, render_dashboard: 1, render_resource: 1

  @menu_opts_schema NimbleOptions.new!([])

  @navigation_opts_schema NimbleOptions.new!(
                            expand: [
                              type: :boolean,
                              default: false,
                              doc: """
                              Shows the entries in the header, instead of a menu button that opens a list of them. Use it when
                              the entries fit beside the breadcrumbs.
                              """
                            ]
                          )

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
      Module.put_attribute(__MODULE__, :pax_current_list, nil)
      Module.put_attribute(__MODULE__, :pax_declared_lists, [])
      Module.register_attribute(__MODULE__, :pax_menu, accumulate: true)
      Module.put_attribute(__MODULE__, :pax_menu_opts, nil)
      Module.register_attribute(__MODULE__, :pax_navigation, accumulate: true)
      Module.put_attribute(__MODULE__, :pax_navigation_opts, nil)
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

  @doc """
  Declares the admin's menu, the sidebar. It holds resources and links, in optional sections.

  It takes no options.

  ## Example

      menu do
        resource :books, MyAppWeb.Admin.BookResource
        link :site, "Public site", "/", icon: "fa-solid fa-house"

        section :library do
          resource :authors, MyAppWeb.Admin.AuthorResource
          link :catalog, "Catalog", "https://catalog.example.com", target: "_blank"
        end
      end
  """
  defmacro menu(opts \\ [], do: body) do
    quote do
      Pax.Admin.__list__(__MODULE__, :menu, unquote(opts))

      try do
        unquote(body)
      after
        Module.put_attribute(__MODULE__, :pax_current_list, nil)
      end
    end
  end

  @doc """
  Declares the admin's navigation, shown in the header beside the breadcrumbs. It holds resources and links, but no
  sections.

  ## Options

  #{NimbleOptions.docs(@navigation_opts_schema)}

  ## Example

      navigation expand: true do
        resource :account, MyAppWeb.Admin.AccountResource
        link :sign_out, "Sign out", "/admin/sign-out", method: :delete
      end
  """
  defmacro navigation(opts \\ [], do: body) do
    quote do
      Pax.Admin.__list__(__MODULE__, :navigation, unquote(opts))

      try do
        unquote(body)
      after
        Module.put_attribute(__MODULE__, :pax_current_list, nil)
      end
    end
  end

  def __list__(admin_mod, list, opts) do
    if current_list = Module.get_attribute(admin_mod, :pax_current_list) do
      raise "cannot declare #{list} inside #{current_list}"
    end

    declared_lists = Module.get_attribute(admin_mod, :pax_declared_lists)

    if list in declared_lists do
      raise "#{list} can only be declared once"
    end

    Module.put_attribute(admin_mod, :"pax_#{list}_opts", validate_list_opts!(list, opts))
    Module.put_attribute(admin_mod, :pax_declared_lists, [list | declared_lists])
    Module.put_attribute(admin_mod, :pax_current_list, list)
  end

  defp validate_list_opts!(:menu, opts), do: Pax.Options.validate!(opts, @menu_opts_schema, "menu")
  defp validate_list_opts!(:navigation, opts), do: Pax.Options.validate!(opts, @navigation_opts_schema, "navigation")

  @doc """
  Declares a section in the menu, holding resources and links.

  Sections cannot be nested. Only the menu can be broken into sections.

  ## Example

      menu do
        section :library, label: "The Library" do
          resource :authors, MyAppWeb.Admin.AuthorResource
        end
      end
  """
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
    case {Module.get_attribute(admin_mod, :pax_current_list), Module.get_attribute(admin_mod, :pax_current_section)} do
      {nil, _} -> raise "section '#{name}' must be declared inside a menu block"
      {:navigation, _} -> raise "cannot declare section '#{name}' in the navigation, sections are only in the menu"
      {:menu, nil} -> put_section(admin_mod, name, opts)
      {:menu, current_section} -> raise_nested_section!(name, current_section)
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

  @doc """
  Adds a resource to the menu or the navigation. See `Pax.Admin.Resource`.

  A resource's name is unique among the resources and links in the same section, across the menu and the
  navigation, because it is part of the resource's path.

  ## Example

      menu do
        resource :books, MyAppWeb.Admin.BookResource, label: "All Books"
      end
  """
  defmacro resource(name, resource_mod, opts \\ []) when is_atom(name) and is_list(opts) do
    quote do
      Pax.Admin.__resource__(__MODULE__, unquote(name), unquote(resource_mod), unquote(opts))
    end
  end

  def __resource__(admin_mod, name, resource_mod, opts) do
    {list, current_section} = current_place!(admin_mod, :resource, name)

    put_entry(admin_mod, list, %Resource{
      name: name,
      path: to_string(name),
      label: Keyword.get_lazy(opts, :label, fn -> Pax.Util.Introspection.resource_name_to_label(name) end),
      section: current_section,
      mod: resource_mod,
      opts: opts
    })
  end

  @doc """
  Adds a link to the menu or the navigation.

  Examples: User profile, sign-out, internal links, or an external URL.

  `name` is unique among the resources and links in the same section, across the menu and the navigation, like a
  resource name. `to` is a path or URL. See `Pax.Admin.Link` for the options.

  ## Examples

      menu do
        section :tools do
          link :mailbox, "Mailbox", "/dev/mailbox", target: "_blank"
        end
      end

      navigation do
        link :sign_out, "Sign out", "/admin/sign-out", method: :delete
      end
  """
  defmacro link(name, label, to, opts \\ []) when is_atom(name) do
    quote do
      Pax.Admin.__link__(__MODULE__, unquote(name), unquote(label), unquote(to), unquote(opts))
    end
  end

  def __link__(admin_mod, name, label, to, opts) do
    {list, current_section} = current_place!(admin_mod, :link, name)
    put_entry(admin_mod, list, Link.new!(name, label, to, opts, current_section))
  end

  # Returns the list and section a resource or link is being declared in, or raises outside a menu or navigation.
  defp current_place!(admin_mod, kind, name) do
    case Module.get_attribute(admin_mod, :pax_current_list) do
      nil -> raise "#{kind} '#{name}' must be declared inside a menu or navigation block"
      list -> {list, Module.get_attribute(admin_mod, :pax_current_section)}
    end
  end

  # The menu and the navigation share one namespace, since a resource's path doesn't say which one it is in.
  defp put_entry(admin_mod, list, entry) do
    key = entry_key(entry)
    declared = Module.get_attribute(admin_mod, :pax_menu) ++ Module.get_attribute(admin_mod, :pax_navigation)

    if Enum.any?(declared, &(entry_key(&1) == key)) do
      raise_duplicate_entry!(entry)
    end

    Module.put_attribute(admin_mod, :"pax_#{list}", entry)
  end

  defp entry_key(%{name: name, section: section}), do: {section && section.name, name}

  @doc """
  Returns the admin's menu entries and validated options as `{entries, opts}`, from its `c:menu/3` callback or its
  `menu/2` macro.
  """
  def menu_for(admin_mod, params, session, socket) do
    if Code.ensure_loaded?(admin_mod) and function_exported?(admin_mod, :menu, 3) do
      {entries, opts} = split_opts(admin_mod.menu(params, session, socket))
      check_duplicate_sections!(entries)

      entries =
        entries
        |> merge_entries(nil, :menu)
        |> List.flatten()
        |> Enum.reverse()
        |> check_duplicate_entries!()

      {entries, validate_list_opts!(:menu, opts)}
    else
      {admin_mod.__pax__(:menu), admin_mod.__pax__(:menu_opts)}
    end
  end

  @doc """
  Returns the admin's navigation entries and validated options as `{entries, opts}`, from its `c:navigation/3`
  callback or its `navigation/2` macro.
  """
  def navigation_for(admin_mod, params, session, socket) do
    if Code.ensure_loaded?(admin_mod) and function_exported?(admin_mod, :navigation, 3) do
      {entries, opts} = split_opts(admin_mod.navigation(params, session, socket))

      entries =
        entries
        |> merge_entries(nil, :navigation)
        |> Enum.reverse()
        |> check_duplicate_entries!()

      {entries, validate_list_opts!(:navigation, opts)}
    else
      {admin_mod.__pax__(:navigation), admin_mod.__pax__(:navigation_opts)}
    end
  end

  defp split_opts({entries, opts}), do: {entries, opts}
  defp split_opts(entries), do: {entries, []}

  @doc false
  # Assigns the admin's menu and navigation. A resource's path doesn't say which one it is in, so their names are checked
  # for duplicates across both, as the macros do.
  def assign_menus(socket, admin_mod, params, session) do
    {menu, menu_opts} = menu_for(admin_mod, params, session, socket)
    {navigation, navigation_opts} = navigation_for(admin_mod, params, session, socket)
    check_duplicate_entries!(menu ++ navigation)

    assign_admin(socket,
      menu: menu,
      menu_opts: menu_opts,
      navigation: navigation,
      navigation_opts: navigation_opts
    )
  end

  # Merge the tree of entries into a flat list, with every entry containing the section it is in.
  # This mimics how the macros work.
  defp merge_entries(entries, current_section, list) when is_list(entries) do
    for entry <- entries, reduce: {[], current_section} do
      {acc, current_section} -> {[parse_entry(entry, current_section, list) | acc], current_section}
    end
    |> elem(0)
  end

  defp merge_entries(entries, _current_section, list) do
    raise "invalid #{list} format, expected a keyword list: #{inspect(entries)}"
  end

  # This is an example of a complex return from the menu callback:
  #
  # def menu(_params, _session, _socket) do
  #   [
  #     label: %{label: "Record Labels", resource: MyappWeb.MainAdmin.LabelResource}, <- C
  #     artist: %{resource: MyappWeb.MainAdmin.ArtistResource, some_opt: "asdf"},     <- C
  #     library: [                                                                    <- A
  #       label: %{resource: MyappWeb.MainAdmin.LabelResource},                       <- C
  #       artist: %{resource: MyappWeb.MainAdmin.ArtistResource},                     <- C
  #       album: %{resource: MyappWeb.MainAdmin.AlbumResource}                        <- C
  #     ],
  #     library2: %{                                                                  <- B
  #       label: "Music Library Two",
  #       entries: [
  #         album: %{resource: MyappWeb.MainAdmin.AlbumResource},                     <- C
  #         catalog: %{link: "https://catalog.example.com"}                           <- C
  #       ]
  #     }
  #   ]
  # end
  #
  # Comments below explain the parsing logic, with the letters pointing to specific lines they deal with marked above.
  # The navigation callback returns the same entries, without sections.

  # The keys that say what kind of entry a map is. Every entry map has exactly one, and its value is the entry's main
  # argument. A new kind of entry adds a key here and a parse_entry/4 clause, and is never guessed from other keys.
  @entry_kinds [:resource, :link]

  # The navigation has no sections.
  defp parse_entry({name, entries}, _current_section, :navigation)
       when is_atom(name) and (is_list(entries) or is_map_key(entries, :entries)) do
    raise "cannot declare section '#{name}' in the navigation, sections are only in the menu"
  end

  # A. Parse this entry as section name and list of entries to go in it
  defp parse_entry({section_name, entries}, nil, list) when is_atom(section_name) and is_list(entries) do
    merge_entries(
      entries,
      %Section{
        name: section_name,
        path: to_string(section_name),
        label: Pax.Util.Introspection.resource_name_to_label(section_name)
      },
      list
    )
  end

  # If we are inside a section, then we don't allow embedding another section inside it.
  defp parse_entry({name, entries}, current_section, _list) when is_atom(name) and is_list(entries) do
    raise_nested_section!(name, current_section)
  end

  # B. and C. A map is a section when it has the :entries key, or an entry when it has exactly one kind key.
  defp parse_entry({name, %{} = entry}, current_section, list) when is_atom(name) do
    case {Map.has_key?(entry, :entries), Enum.filter(@entry_kinds, &Map.has_key?(entry, &1))} do
      {true, []} -> parse_section(name, entry, current_section, list)
      {false, [kind]} -> parse_entry(kind, name, entry, current_section)
      _ -> raise_invalid_entry!(name, entry, current_section)
    end
  end

  defp parse_entry(entry, current_section, _list) do
    raise_invalid_entry!(entry, current_section)
  end

  # B. Parse a section name and a map with the :entries key in it as a section with extra metadata, and the
  # entries key pointing to a list of entries to go in it.
  defp parse_section(section_name, %{entries: entries} = section, nil, list) do
    merge_entries(
      entries,
      %Section{
        name: section_name,
        path: to_string(section_name),
        label: Map.get_lazy(section, :label, fn -> Pax.Util.Introspection.resource_name_to_label(section_name) end)
      },
      list
    )
  end

  # If we are inside a section, then we don't allow embedding another section inside it.
  defp parse_section(name, _section, current_section, _list) do
    raise_nested_section!(name, current_section)
  end

  # C. Parse an entry by its kind key. The current_section can be nil.
  defp parse_entry(:resource, resource_name, %{resource: resource_mod} = resource, current_section) do
    %Resource{
      name: resource_name,
      path: to_string(resource_name),
      label: Map.get_lazy(resource, :label, fn -> Pax.Util.Introspection.resource_name_to_label(resource_name) end),
      section: current_section,
      mod: resource_mod,
      opts: Map.drop(resource, [:label, :resource]) |> Keyword.new()
    }
  end

  defp parse_entry(:link, link_name, %{link: to} = link, current_section) do
    label = Map.get_lazy(link, :label, fn -> Pax.Util.Introspection.resource_name_to_label(link_name) end)
    opts = Map.drop(link, [:label, :link]) |> Keyword.new()
    Link.new!(link_name, label, to, opts, current_section)
  end

  defp raise_nested_section!(name, current_section) do
    raise "cannot embed section '#{name}' inside another section '#{current_section.name}'"
  end

  defp raise_invalid_entry!(name, entry, nil) do
    raise "invalid entry #{inspect(name)}, expected a map with exactly one of the keys #{entry_kinds()}, " <>
            "or a section with the :entries key, got: #{inspect(entry)}"
  end

  defp raise_invalid_entry!(name, entry, current_section) do
    raise "invalid entry #{inspect(name)} in section '#{current_section.name}', " <>
            "expected a map with exactly one of the keys #{entry_kinds()}, got: #{inspect(entry)}"
  end

  defp raise_invalid_entry!(entry, nil) do
    raise "invalid entry #{inspect(entry)}, expected {name, map}"
  end

  defp raise_invalid_entry!(entry, current_section) do
    raise "invalid entry #{inspect(entry)} in section '#{current_section.name}', expected {name, map}"
  end

  defp entry_kinds, do: Enum.map_join(@entry_kinds, ", ", &inspect/1)

  # The macros reject duplicate sections and entries as they are declared, so check the runtime entries the same way.
  # Sections are checked before merging, since a section's entries are spread through the merged list.
  defp check_duplicate_sections!(entries) when is_list(entries) do
    Enum.reduce(entries, MapSet.new(), fn
      {name, section}, seen when is_atom(name) and (is_list(section) or is_map_key(section, :entries)) ->
        if MapSet.member?(seen, name), do: raise_duplicate_section!(name), else: MapSet.put(seen, name)

      _entry, seen ->
        seen
    end)
  end

  defp check_duplicate_sections!(_entries), do: :ok

  defp check_duplicate_entries!(entries) do
    Enum.reduce(entries, MapSet.new(), fn entry, seen ->
      key = entry_key(entry)
      if MapSet.member?(seen, key), do: raise_duplicate_entry!(entry), else: MapSet.put(seen, key)
    end)

    entries
  end

  defp raise_duplicate_section!(name) do
    raise "duplicate section '#{name}'"
  end

  defp raise_duplicate_entry!(%{name: name, section: nil} = entry) do
    raise "duplicate #{entry_kind(entry)} '#{name}'"
  end

  defp raise_duplicate_entry!(%{name: name, section: section} = entry) do
    raise "duplicate #{entry_kind(entry)} '#{name}' in section '#{section.name}'"
  end

  defp entry_kind(%Resource{}), do: :resource
  defp entry_kind(%Link{}), do: :link

  @doc """
  Finds a resource in a list of menu or navigation entries by its section and resource name or path. Links never
  match.
  """
  def match_resource(entries, nil, resource_name) when is_atom(resource_name) do
    Enum.find(entries, &match?(%Resource{section: nil, name: ^resource_name}, &1))
  end

  def match_resource(entries, nil, resource_path) when is_binary(resource_path) do
    Enum.find(entries, &match?(%Resource{section: nil, path: ^resource_path}, &1))
  end

  def match_resource(entries, section_name, resource_name) when is_atom(section_name) and is_atom(resource_name) do
    Enum.find(entries, &match?(%Resource{section: %{name: ^section_name}, name: ^resource_name}, &1))
  end

  def match_resource(entries, section_path, resource_path)
      when is_binary(section_path) and is_binary(resource_path) do
    Enum.find(entries, &match?(%Resource{section: %{path: ^section_path}, path: ^resource_path}, &1))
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
  #       `config/1` with the `config` macro, `menu/3` with the `menu` macro, and `navigation/3` with the
  #       `navigation` macro.
  defmacro __before_compile__(env) do
    quote do
      def __pax__(:router), do: @pax_router
      def __pax__(:path), do: @pax_router.__pax__(:paths) |> Map.get(__MODULE__)
      def __pax__(:config), do: unquote(Module.get_attribute(env.module, :pax_config) || [])

      @pax_menu_sorted Module.delete_attribute(__MODULE__, :pax_menu) |> Enum.reverse()
      @pax_navigation_sorted Module.delete_attribute(__MODULE__, :pax_navigation) |> Enum.reverse()

      def __pax__(:menu), do: @pax_menu_sorted

      def __pax__(:menu_opts),
        do: unquote(Module.get_attribute(env.module, :pax_menu_opts) || validate_list_opts!(:menu, []))

      def __pax__(:navigation), do: @pax_navigation_sorted

      def __pax__(:navigation_opts),
        do: unquote(Module.get_attribute(env.module, :pax_navigation_opts) || validate_list_opts!(:navigation, []))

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
