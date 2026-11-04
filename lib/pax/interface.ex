defmodule Pax.Interface do
  @moduledoc """
  Pax.Interface enables the creation of CRUD interfaces based on Phoenix.LiveView.

  ## The `@pax` assign

  The `@pax` assign contains information on how to build the page.

  This module defines a struct and some helper functions for assigning values into it easily.

  ## Fields

  * `module` - The module that is using the Pax Interface
  * `config` - The processed `Pax.Config` map.
  * `adapter` - The adapter module to use for the interface
  * `plugins` - A list of plugins to use for the interface
  * `action` - The current action being performed, one of `:index`, `:show`, `:edit`, `:new` or `:delete`
  * `objects` - A list of objects to display, for the `:index` action
  * `object` - The current object being displayed in `:show`, `:edit` or `:delete` actions
  * `object_count` - The number of objects in the `:objects` list
  * `path` - The path of the URL of the current page, as a `%URI{}` with only `path` and `query` fields set.
  * `form` - The form to use for the current object in `:new` or `:edit` actions
  * `change_data` - The pending change `form` was built from, kept between validating and saving.
  * `singular_name` - The singular name of the object
  * `plural_name` - The plural name of the object
  * `object_name` - The name of the object being displayed
  * `index_path` - The path to the index page
  * `index_query` - An encoded query for the Index page, if any. Used by Detail Interface views for index links.
  * `new_path` - The path to the new page
  * `show_path` - The path to the show page
  * `edit_path` - The path to the edit page
  * `fields` - A list of fields to display in the index page
  * `criteria` - A map of various criteria for loading data, see the [Criteria](#criteria) section
  * `private` - A map of private values for pax internals and plugins to use, see the [Private](#private) section

  Every data callback receives the socket, so an adapter or a callback module can read any of the above from
  `socket.assigns.pax` rather than being passed it.

  ### Criteria

  The `:criteria` map is used to pass information to the data loading callbacks or the adapter for basic operations,
  such as fetching objects for the index pages, or fetching individual objects for the show, edit and delete pages.
  The main purpose of the criteria is to decouple the interface and plugins from the process of loading data, so they
  can concentrate on building the UI and handling user interactions, and just instruct the data loading layer on what
  to fetch with the given criteria.

  Any keys can be set in the criteria, since it's a map, but adapter(s) will only be expecting certain keys to be set,
  and the interface and plugins will only set certain keys. All of these interactions should be documented in the
  respective modules.

  Example:

      %{
        search: "rock",
        filter: %{
          artist_id: 123,
          %{
            field: :release_year,
            op: :>=,
            value: 2000
          }
        },
        order_by: [asc_nulls_first: :rating],
        limit: 10,
        offset: 10,
      }

  ### Private

  The `:private` map is used to store data for plugins to use. The private map is keyed by a `prefix`, which is
  typically the name of the plugin. This allows plugins to store their own data without interfering with
  each other. The private map is not intended to be used by the interface or the implementing module using Pax.
  """

  import Phoenix.LiveView
  import Phoenix.Component, only: [assign: 3]

  defstruct module: nil,
            config: %{},
            adapter: nil,
            plugins: [],
            action: nil,
            objects: [],
            object: nil,
            object_count: 0,
            path: nil,
            form: nil,
            change_data: nil,
            singular_name: nil,
            plural_name: nil,
            object_name: nil,
            index_path: nil,
            index_query: nil,
            new_path: nil,
            show_path: nil,
            edit_path: nil,
            id_fields: [],
            fields: [],
            default_criteria: %{},
            criteria: %{},
            private: %{}

  @typedoc """
  An opaque object from the data layer for the interface to manipulate. It must be a map or struct with atom keys. The
  value can be anything that the data layer knows how to handle.
  """
  @type object :: %{atom() => any()}

  @typedoc """
  An opaque bit of data from the data layer that is maintained by the Interface during mutation operations, such
  as the user editing a form. The value can be anything that the data layer knows how to handle, but it must implement
  the `Phoenix.HTML.FormData` protocol.
  """
  @type change_data :: term()

  # Common callbacks

  @doc """
  Called when the LiveView mounts, before Pax is initialized. Returns one of:

  * `{:cont, socket}` - initialize Pax and continue mounting.
  * `{:skip, socket}` - continue mounting without initializing Pax, so there is no `@pax` assign.
  * `{:halt, socket}` - stop mounting. The socket must be redirected first, such as with `push_navigate/2`.
  """
  @callback pax_init(
              params :: Phoenix.LiveView.unsigned_params() | :not_mounted_at_router,
              session :: map(),
              socket :: Phoenix.LiveView.Socket.t()
            ) ::
              {:cont, Phoenix.LiveView.Socket.t()}
              | {:skip, Phoenix.LiveView.Socket.t()}
              | {:halt, Phoenix.LiveView.Socket.t()}
  @callback pax_adapter(socket :: Phoenix.LiveView.Socket.t()) ::
              nil | module() | {module(), keyword()} | {module(), module(), keyword()}
  @callback pax_plugins(socket :: Phoenix.LiveView.Socket.t()) :: [Pax.Plugin.pluginspec()]
  @callback pax_config(socket :: Phoenix.LiveView.Socket.t()) :: keyword() | map()

  defmacro __using__(_opts) do
    quote do
      @behaviour Pax.Interface

      use Pax.Interface.Index
      use Pax.Interface.Detail

      on_mount {__MODULE__, :pax_interface}

      def on_mount(:pax_interface, params, session, socket),
        do: Pax.Interface.Live.on_mount(__MODULE__, params, session, socket)

      def pax_init(_params, _session, socket), do: {:cont, socket}
      def pax_adapter(_socket), do: nil
      def pax_plugins(_socket), do: []
      def pax_config(_socket), do: []

      defoverridable pax_init: 3, pax_adapter: 1, pax_plugins: 1, pax_config: 1

      # This is a noop so that when we issue patch requests the user's LiveView doesn't crash if it's not defined.
      def handle_params(_params, _uri, socket), do: {:noreply, socket}
      defoverridable handle_params: 3
    end
  end

  @doc """
  Assigns a value to the `:pax` assign in the socket or assigns map.
  """

  def assign_pax(socket_or_assigns, key, value)

  def assign_pax(%Phoenix.LiveView.Socket{} = socket, key, value) do
    pax = Map.get(socket.assigns, :pax, %Pax.Interface{})
    assign(socket, :pax, %{pax | key => value})
  end

  def assign_pax(%{} = assigns, key, value) do
    pax = Map.get(assigns, :pax, %Pax.Interface{})
    assign(assigns, :pax, %{pax | key => value})
  end

  def assign_pax(socket_or_assigns, keyword_or_map) when is_map(keyword_or_map) or is_list(keyword_or_map) do
    Enum.reduce(keyword_or_map, socket_or_assigns, fn {key, value}, acc ->
      assign_pax(acc, key, value)
    end)
  end

  @doc """
  Makes sure that the given `prefix` exists in the `:private` map in the `:pax` assign in the socket or assigns map.
  """
  def ensure_pax_private(socket_or_assigns, prefix)

  def ensure_pax_private(%Phoenix.LiveView.Socket{} = socket, prefix) do
    private =
      socket.assigns
      |> Map.get(:pax, %Pax.Interface{})
      |> Map.get(:private, %{})

    assign_pax(socket, :private, Map.put_new(private, prefix, %{}))
  end

  def ensure_pax_private(%{} = assigns, prefix) do
    private =
      assigns
      |> Map.get(:pax, %Pax.Interface{})
      |> Map.get(:private, %{})

    assign_pax(assigns, :private, Map.put_new(private, prefix, %{}))
  end

  @doc """
  Assigns the `value` to the `:private` map under the `prefix` in the `:pax` assign in the assigns.
  """
  def assign_pax_private(socket_or_assigns, prefix, key, value)

  def assign_pax_private(%Phoenix.LiveView.Socket{} = socket, prefix, key, value) do
    private =
      socket.assigns
      |> Map.get(:pax, %Pax.Interface{})
      |> Map.get(:private, %{})

    prefixed =
      private
      |> Map.get(prefix, %{})
      |> Map.put(key, value)

    assign_pax(socket, :private, Map.put(private, prefix, prefixed))
  end

  def assign_pax_private(%{} = assigns, prefix, key, value) do
    private =
      assigns
      |> Map.get(:pax, %Pax.Interface{})
      |> Map.get(:private, %{})

    prefixed =
      private
      |> Map.get(prefix, %{})
      |> Map.put(key, value)

    assign_pax(assigns, :private, Map.put(private, prefix, prefixed))
  end

  def assign_pax_private(socket_or_assigns, prefix, keyword_or_map)
      when is_map(keyword_or_map) or is_list(keyword_or_map) do
    Enum.reduce(keyword_or_map, socket_or_assigns, fn {key, value}, acc ->
      assign_pax_private(acc, prefix, key, value)
    end)
  end

  @doc """
  Assigns a value to the `:criteria` map in the `:pax` assign in the socket or assigns map.
  """

  def assign_pax_criteria(socket_or_assigns, key, value)

  def assign_pax_criteria(%Phoenix.LiveView.Socket{} = socket, key, value) do
    criteria =
      socket.assigns
      |> Map.get(:pax, %Pax.Interface{})
      |> Map.get(:criteria, %{})

    assign_pax(socket, :criteria, Map.put(criteria, key, value))
  end

  def assign_pax_criteria(%{} = assigns, key, value) do
    criteria =
      assigns
      |> Map.get(:pax, %Pax.Interface{})
      |> Map.get(:criteria, %{})

    assign_pax(assigns, :criteria, Map.put(criteria, key, value))
  end

  def assign_pax_criteria(socket_or_assigns, keyword_or_map) when is_map(keyword_or_map) or is_list(keyword_or_map) do
    Enum.reduce(keyword_or_map, socket_or_assigns, fn {key, value}, acc ->
      assign_pax_criteria(acc, key, value)
    end)
  end
end
