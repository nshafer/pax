defmodule Pax.Admin.LinkTest do
  use ExUnit.Case, async: true

  alias Pax.Admin.Link
  alias Pax.Admin.Section

  @section %Section{name: :tools, path: "tools", label: "Tools"}

  describe "new!/5" do
    test "fills in the default options" do
      assert Link.new!(:site, "Site", "/", [], nil) == %Link{
               name: :site,
               label: "Site",
               to: "/",
               section: nil,
               method: :get,
               target: nil,
               icon: nil,
               confirm: nil
             }
    end

    test "keeps the options and the section" do
      opts = [method: :delete, target: "_self", icon: "fa-solid fa-door-open", confirm: "Sure?"]

      assert %Link{method: :delete, target: "_self", icon: "fa-solid fa-door-open", confirm: "Sure?", section: @section} =
               Link.new!(:sign_out, "Sign out", "/sign-out", opts, @section)
    end

    test "raises on an invalid name, label or destination" do
      # Built at runtime, so the type checker does not statically reject the call
      name = to_string(:site)
      nil_name = List.first([])
      to_fun = Function.identity(fn _socket -> "/" end)
      atom_label = Function.identity(:site)

      assert_raise ArgumentError, ~r/^invalid link name "site", must be an atom/, fn ->
        Link.new!(name, "Site", "/", [], nil)
      end

      assert_raise ArgumentError, ~r/^invalid link name nil/, fn -> Link.new!(nil_name, "Site", "/", [], nil) end

      assert_raise ArgumentError, "invalid label for link 'site', must be a string: :site", fn ->
        Link.new!(:site, atom_label, "/", [], nil)
      end

      assert_raise ArgumentError, ~r/^invalid destination for link 'site', must be a path or URL/, fn ->
        Link.new!(:site, "Site", to_fun, [], nil)
      end
    end

    test "raises on invalid options" do
      assert_raise ArgumentError, ~r/^Invalid options for link 'site': .*:method/, fn ->
        Link.new!(:site, "Site", "/", [method: :fetch], nil)
      end

      assert_raise ArgumentError, ~r/^Invalid options for link 'site': unknown options \[:placement\]/, fn ->
        Link.new!(:site, "Site", "/", [placement: :header], nil)
      end

      assert_raise ArgumentError, ~r/^Invalid options for link 'site', expected a keyword list/, fn ->
        Link.new!(:site, "Site", "/", %{method: :get}, nil)
      end
    end
  end
end
