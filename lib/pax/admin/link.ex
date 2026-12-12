defmodule Pax.Admin.Link do
  @opts_schema NimbleOptions.new!(
                 method: [
                   type: {:in, [:get, :post, :put, :patch, :delete]},
                   default: :get,
                   doc: """
                   The HTTP method. Anything but `:get` renders as `<.link method=...>`, which sends the request
                   with the page's CSRF token, so a prefetch or a crawler never triggers it. Use it for a sign-out.
                   """
                 ],
                 target: [type: :string, doc: ~S(The link's `target`, such as `"_blank"` to open a new tab.)],
                 icon: [type: :string, doc: ~S(Classes for an icon before the label, such as `"fa-solid fa-gear"`.)],
                 confirm: [
                   type: :string,
                   doc: "A message the end user must confirm before the link is followed, rendered as `data-confirm`."
                 ]
               )

  @moduledoc """
  A link in a `Pax.Admin`'s menu or navigation: a sign-out, a link back to the site, or an external tool.

  Declare one with the `Pax.Admin.link/4` macro inside a `Pax.Admin.menu/1` or `Pax.Admin.navigation/1` block, or
  return one from the `c:Pax.Admin.menu/3` or `c:Pax.Admin.navigation/3` callback with the `:link` key:

      navigation do
        link :sign_out, "Sign out", "/admin/sign-out", method: :delete
      end

      def navigation(_params, _session, _socket) do
        [sign_out: %{link: "/admin/sign-out", label: "Sign out", method: :delete}]
      end

  The destination is a path or URL.

  ## Options

  #{NimbleOptions.docs(@opts_schema)}
  """

  @type t() :: %__MODULE__{
          name: atom(),
          label: String.t(),
          to: String.t(),
          section: Pax.Admin.Section.t() | nil,
          method: :get | :post | :put | :patch | :delete,
          target: String.t() | nil,
          icon: String.t() | nil,
          confirm: String.t() | nil
        }

  @enforce_keys [:name, :label, :to, :section, :method]
  defstruct [:name, :label, :to, :section, :method, :target, :icon, :confirm]

  @doc """
  Builds a link, validating its name, label, destination and options. `section` is the `Pax.Admin.Section` the link
  is declared in, or `nil` outside a section.
  """
  @spec new!(atom(), String.t(), String.t(), keyword(), Pax.Admin.Section.t() | nil) :: t()
  def new!(name, label, to, opts, section) do
    if not is_atom(name) or is_nil(name) do
      raise ArgumentError, "invalid link name #{inspect(name)}, must be an atom, such as: link :sign_out, ..."
    end

    if not is_binary(label) do
      raise ArgumentError, "invalid label for link '#{name}', must be a string: #{inspect(label)}"
    end

    if not is_binary(to) do
      raise ArgumentError, "invalid destination for link '#{name}', must be a path or URL: #{inspect(to)}"
    end

    opts = Pax.Options.validate!(opts, @opts_schema, "link '#{name}'")

    %__MODULE__{
      name: name,
      label: label,
      to: to,
      section: section,
      method: opts[:method],
      target: opts[:target],
      icon: opts[:icon],
      confirm: opts[:confirm]
    }
  end
end
