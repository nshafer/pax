defmodule Pax.AdminTest do
  use ExUnit.Case, async: true

  alias Pax.Admin
  alias Pax.Admin.Link
  alias Pax.Admin.Resource
  alias Pax.Admin.Section
  alias PaxTest.Owner

  defp compile_admin(name, body) do
    Code.compile_string("""
    defmodule #{name} do
      use Pax.Admin, router: PaxTest.Router
      #{body}
    end
    """)
  end

  defp unique_name, do: "PaxTest.CompiledAdmin#{System.unique_integer([:positive])}"

  describe "use Pax.Admin" do
    test "exposes the router, path, config, menu and navigation" do
      assert PaxTest.Admin.__pax__(:router) == PaxTest.Router
      assert PaxTest.Admin.__pax__(:path) == "/admin"
      assert PaxTest.Admin.__pax__(:config) == [title: "Test Admin"]
      assert PaxTest.Admin.__pax__(:menu_opts) == []
      assert PaxTest.Admin.__pax__(:navigation) == []
      assert PaxTest.Admin.__pax__(:navigation_opts) == [expand: false]

      assert PaxTest.CustomAdmin.__pax__(:path) == "/nested/custom"
      assert PaxTest.CustomAdmin.__pax__(:config) == []
    end

    test "collects the menu in order with its sections" do
      library = %Section{name: :library, path: "library", label: "The Library"}
      misc = %Section{name: :misc, path: "misc", label: "Misc"}

      assert PaxTest.Admin.__pax__(:menu) == [
               %Resource{
                 name: :books,
                 path: "books",
                 label: "Books",
                 section: nil,
                 mod: PaxTest.Admin.BookResource,
                 opts: []
               },
               %Resource{
                 name: :authors,
                 path: "authors",
                 label: "Authors",
                 section: library,
                 mod: PaxTest.Admin.AuthorResource,
                 opts: []
               },
               %Resource{
                 name: :memberships,
                 path: "memberships",
                 label: "Members",
                 section: library,
                 mod: PaxTest.Admin.MembershipResource,
                 opts: [label: "Members"]
               },
               %Resource{
                 name: :books,
                 path: "books",
                 label: "More Books",
                 section: misc,
                 mod: PaxTest.Admin.BookResource,
                 opts: [label: "More Books"]
               },
               %Resource{
                 name: :custom_render,
                 path: "custom_render",
                 label: "Custom Render",
                 section: misc,
                 mod: PaxTest.Admin.CustomRenderResource,
                 opts: []
               }
             ]
    end

    test "collects the menu's links and the navigation separately" do
      tools = %Section{name: :tools, path: "tools", label: "Tools"}

      assert [site, %Resource{name: :books}, mailbox, %Resource{name: :authors, section: ^tools}] =
               PaxTest.NavigationAdmin.__pax__(:menu)

      assert site == %Link{
               name: :site,
               label: "Public site",
               to: "/",
               section: nil,
               method: :get,
               target: nil,
               icon: nil,
               confirm: nil
             }

      assert %Link{section: ^tools, target: "_blank", icon: "fa-solid fa-envelope"} = mailbox

      assert [%Resource{name: :members, section: nil}, %Link{name: :help}, sign_out] =
               PaxTest.NavigationAdmin.__pax__(:navigation)

      assert %Link{to: "/sign-out", method: :delete, confirm: "Sign out?", section: nil} = sign_out
    end

    test "requires a router" do
      assert_raise RuntimeError, "missing :router option", fn ->
        Code.compile_string("defmodule #{unique_name()} do use Pax.Admin end")
      end
    end

    test "defines DashboardLive and ResourceLive" do
      assert Code.ensure_loaded?(PaxTest.Admin.DashboardLive)
      assert function_exported?(PaxTest.Admin.DashboardLive, :mount, 3)
      assert Code.ensure_loaded?(PaxTest.Admin.ResourceLive)
      assert function_exported?(PaxTest.Admin.ResourceLive, :pax_init, 3)
    end
  end

  describe "menu/2 and navigation/2 macros" do
    test "validate their options" do
      name = unique_name()

      ExUnit.CaptureIO.capture_io(:stderr, fn ->
        compile_admin(name, """
        menu do
        end

        navigation expand: true do
        end
        """)
      end)

      assert Module.concat([name]).__pax__(:menu_opts) == []
      assert Module.concat([name]).__pax__(:navigation_opts) == [expand: true]

      assert_raise ArgumentError, ~r/^Invalid options for menu: unknown options \[:expand\]/, fn ->
        compile_admin(unique_name(), "menu expand: true do\nend")
      end

      assert_raise ArgumentError, ~r/^Invalid options for navigation: invalid value for :expand option/, fn ->
        compile_admin(unique_name(), "navigation expand: 3 do\nend")
      end
    end

    test "can each be declared once" do
      assert_raise RuntimeError, "menu can only be declared once", fn ->
        compile_admin(unique_name(), "menu do\nend\nmenu do\nend")
      end

      assert_raise RuntimeError, "navigation can only be declared once", fn ->
        compile_admin(unique_name(), "navigation do\nend\nnavigation do\nend")
      end
    end

    test "cannot be nested" do
      assert_raise RuntimeError, "cannot declare navigation inside menu", fn ->
        compile_admin(unique_name(), "menu do\nnavigation do\nend\nend")
      end
    end

    test "hold every resource, link and section" do
      for {kind, body} <- [
            {"resource 'books'", "resource :books, SomeResource"},
            {"link 'site'", ~S(link :site, "Site", "/")}
          ] do
        assert_raise RuntimeError, "#{kind} must be declared inside a menu or navigation block", fn ->
          compile_admin(unique_name(), body)
        end
      end

      assert_raise RuntimeError, "section 'library' must be declared inside a menu block", fn ->
        compile_admin(unique_name(), "section :library do\nend")
      end
    end

    test "only the menu has sections" do
      assert_raise RuntimeError,
                   "cannot declare section 'library' in the navigation, sections are only in the menu",
                   fn -> compile_admin(unique_name(), "navigation do\nsection :library do\nend\nend") end
    end

    test "raises on nested sections" do
      assert_raise RuntimeError, "cannot embed section 'inner' inside another section 'outer'", fn ->
        compile_admin(unique_name(), """
        menu do
          section :outer do
            section :inner do
            end
          end
        end
        """)
      end
    end

    test "raises on duplicate sections" do
      assert_raise RuntimeError, "duplicate section 'library'", fn ->
        compile_admin(unique_name(), """
        menu do
          section :library do
          end

          section :library do
          end
        end
        """)
      end
    end

    test "raises on duplicate names, across the menu and the navigation" do
      assert_raise RuntimeError, "duplicate resource 'books'", fn ->
        compile_admin(unique_name(), """
        menu do
          resource :books, SomeResource
          resource :books, OtherResource
        end
        """)
      end

      assert_raise RuntimeError, "duplicate resource 'books' in section 'library'", fn ->
        compile_admin(unique_name(), """
        menu do
          section :library do
            link :books, "Books", "/books"
            resource :books, SomeResource
          end
        end
        """)
      end

      assert_raise RuntimeError, "duplicate link 'books'", fn ->
        compile_admin(unique_name(), """
        menu do
          resource :books, SomeResource
        end

        navigation do
          link :books, "Books", "/books"
        end
        """)
      end
    end

    test "allows the same name in different sections" do
      name = unique_name()

      # The router doesn't mount this admin, which the type checker warns about
      ExUnit.CaptureIO.capture_io(:stderr, fn ->
        compile_admin(name, """
        config title: "Compiled"

        menu do
          resource :books, SomeResource
          link :home, "Home", "/"

          section :library do
            resource :books, SomeResource
            link :home, "Home", "/library"
          end
        end
        """)
      end)

      module = Module.concat([name])
      assert module.__pax__(:config) == [title: "Compiled"]

      assert [
               %Resource{section: nil},
               %Link{section: nil},
               %Resource{section: %Section{name: :library}},
               %Link{section: %Section{name: :library}, to: "/library"}
             ] = module.__pax__(:menu)
    end

    test "raises on invalid links when the admin compiles" do
      assert_raise ArgumentError, ~r/^Invalid options for link 'site'/, fn ->
        compile_admin(unique_name(), ~S(menu do link :site, "Site", "/", method: :fetch end))
      end

      assert_raise ArgumentError, ~r/^invalid destination for link 'site', must be a path or URL/, fn ->
        compile_admin(unique_name(), ~S(navigation do link :site, "Site", fn _socket -> "/" end end))
      end
    end
  end

  describe "config/1 macro" do
    test "stores the config unevaluated, so values can be functions" do
      name = unique_name()

      ExUnit.CaptureIO.capture_io(:stderr, fn ->
        compile_admin(name, ~S"""
        config title: fn socket -> "Admin for #{socket.assigns.user}" end
        """)
      end)

      config = Admin.config_for(Module.concat([name]), %{}, %{}, nil)
      assert Pax.Config.get(config, :title, [%{assigns: %{user: "ursula"}}]) == "Admin for ursula"
    end

    test "accepts a map" do
      name = unique_name()
      ExUnit.CaptureIO.capture_io(:stderr, fn -> compile_admin(name, ~S(config %{title: "Mapped"})) end)

      assert Module.concat([name]).__pax__(:config) == %{title: "Mapped"}
    end

    test "can only be used once" do
      assert_raise RuntimeError, "config can only be set once", fn ->
        compile_admin(unique_name(), """
        config title: "One"
        config title: "Two"
        """)
      end
    end
  end

  describe "config_for/4" do
    test "validates the config from the macro" do
      assert Admin.config_for(PaxTest.Admin, %{}, %{}, nil) == %{title: {:string, "Test Admin"}}
      assert Admin.config_for(PaxTest.CustomAdmin, %{}, %{}, nil) == %{}
    end

    test "validates the config from the config/3 callback, as a keyword list or map" do
      assert Admin.config_for(PaxTest.RuntimeAdmin, %{}, %{}, nil) == %{title: {:string, "Runtime Admin"}}

      Owner.put(:runtime_admin_config, fn _params, _session, _socket -> [title: "List"] end)
      assert Admin.config_for(PaxTest.RuntimeAdmin, %{}, %{}, nil) == %{title: {:string, "List"}}
    end

    test "passes the params, session and socket to the callback" do
      Owner.put(:runtime_admin_config, fn params, session, socket ->
        [title: "#{params["page"]} #{session["user"]} #{socket.assigns.title}"]
      end)

      params = %{"page" => "2"}
      session = %{"user" => "ursula"}
      socket = %{assigns: %{title: "Admin"}}

      assert Admin.config_for(PaxTest.RuntimeAdmin, params, session, socket) == %{title: {:string, "2 ursula Admin"}}
    end

    test "raises on unknown keys and wrong types" do
      Owner.put(:runtime_admin_config, fn _params, _session, _socket -> %{made_up: true} end)

      assert_raise Pax.ConfigError, "invalid key :made_up in config", fn ->
        Admin.config_for(PaxTest.RuntimeAdmin, %{}, %{}, nil)
      end

      Owner.put(:runtime_admin_config, fn _params, _session, _socket -> [title: :atom] end)
      assert_raise Pax.Config.TypeError, fn -> Admin.config_for(PaxTest.RuntimeAdmin, %{}, %{}, nil) end
    end

    test "raises when the config isn't a keyword list or map" do
      Owner.put(:runtime_admin_config, fn _params, _session, _socket -> nil end)

      assert_raise ArgumentError,
                   "invalid config returned from PaxTest.RuntimeAdmin.config/3, must be a keyword list or map: nil",
                   fn -> Admin.config_for(PaxTest.RuntimeAdmin, %{}, %{}, nil) end

      name = unique_name()
      ExUnit.CaptureIO.capture_io(:stderr, fn -> compile_admin(name, ~S(config "title")) end)

      assert_raise ArgumentError,
                   ~r/invalid config given to config in PaxTest.CompiledAdmin\d+, must be a keyword/,
                   fn ->
                     Admin.config_for(Module.concat([name]), %{}, %{}, nil)
                   end
    end

    test "has a valid config spec" do
      assert {:ok, _} = Pax.Config.validate(Pax.Admin.Config.config_spec(), %{}, validate_config_spec: true)
    end
  end

  describe "assign_config/4" do
    defp socket(admin_assigns) do
      Admin.assign_admin(%Phoenix.LiveView.Socket{}, admin_assigns)
    end

    defp assign_config(socket, admin_mod) do
      Admin.assign_config(socket, admin_mod, %{}, %{})
    end

    test "assigns the config and resolves the title" do
      socket = socket(admin_mod: PaxTest.Admin) |> assign_config(PaxTest.Admin)

      assert socket.assigns.pax_admin.config == %{title: {:string, "Test Admin"}}
      assert socket.assigns.pax_admin.title == "Test Admin"

      assert (socket(admin_mod: PaxTest.CustomAdmin) |> assign_config(PaxTest.CustomAdmin)).assigns.pax_admin.title ==
               nil
    end

    test "resolves functions with the socket and the admin's other assigns" do
      Owner.put(:runtime_admin_config, fn _params, _session, _socket ->
        [title: fn socket -> "#{length(socket.assigns.pax_admin.menu)} entries" end]
      end)

      socket = socket(menu: [:a, :b]) |> assign_config(PaxTest.RuntimeAdmin)
      assert socket.assigns.pax_admin.title == "2 entries"
    end

    test "raises when a function returns the wrong type" do
      Owner.put(:runtime_admin_config, fn _params, _session, _socket -> [title: fn _socket -> :atom end] end)

      assert_raise Pax.Config.TypeError, ~r/invalid type returned from function for title/, fn ->
        socket([]) |> assign_config(PaxTest.RuntimeAdmin)
      end
    end
  end

  describe "menu_for/4" do
    test "uses the menu from the macros" do
      assert Admin.menu_for(PaxTest.Admin, %{}, %{}, nil) == {PaxTest.Admin.__pax__(:menu), []}
    end

    test "parses the menu/3 callback into the same structure as the macros" do
      assert Admin.menu_for(PaxTest.RuntimeAdmin, %{}, %{}, nil) ==
               {[
                  %Resource{
                    name: :books,
                    path: "books",
                    label: "Runtime Books",
                    section: nil,
                    mod: PaxTest.Admin.BookResource,
                    opts: [extra: "option"]
                  },
                  %Resource{
                    name: :authors,
                    path: "authors",
                    label: "Authors",
                    section: %Section{name: :library, path: "library", label: "Library"},
                    mod: PaxTest.Admin.AuthorResource,
                    opts: []
                  },
                  %Resource{
                    name: :books,
                    path: "books",
                    label: "Books",
                    section: %Section{name: :archive, path: "archive", label: "The Archive"},
                    mod: PaxTest.Admin.BookResource,
                    opts: []
                  }
                ], []}
    end

    defp menu_for(menu) do
      Owner.put(:runtime_admin_menu, fn _, _, _ -> menu end)
      {entries, _opts} = Admin.menu_for(PaxTest.RuntimeAdmin, %{}, %{}, nil)
      entries
    end

    test "accepts options beside the entries, and validates them" do
      Owner.put(:runtime_admin_menu, fn _, _, _ -> {[], []} end)
      assert Admin.menu_for(PaxTest.RuntimeAdmin, %{}, %{}, nil) == {[], []}

      Owner.put(:runtime_admin_menu, fn _, _, _ -> {[], [expand: true]} end)

      assert_raise ArgumentError, ~r/^Invalid options for menu: unknown options \[:expand\]/, fn ->
        Admin.menu_for(PaxTest.RuntimeAdmin, %{}, %{}, nil)
      end
    end

    test "labels sections from their name by default" do
      assert [%Resource{section: %Section{name: :new_releases, label: "New Releases"}}] =
               menu_for(new_releases: %{entries: [books: %{resource: SomeResource}]})
    end

    test "raises when the menu isn't a list" do
      assert_raise RuntimeError, "invalid menu format, expected a keyword list: %{}", fn -> menu_for(%{}) end
    end

    test "raises on nested sections" do
      assert_raise RuntimeError, "cannot embed section 'inner' inside another section 'outer'", fn ->
        menu_for(outer: [inner: [books: %{resource: SomeResource}]])
      end

      assert_raise RuntimeError, "cannot embed section 'inner' inside another section 'outer'", fn ->
        menu_for(outer: [inner: %{entries: []}])
      end
    end

    test "raises on invalid entries in a section" do
      assert_raise RuntimeError,
                   "invalid entry :books in section 'library', expected a map with exactly one of the keys " <>
                     ":resource, :link, got: %{mod: SomeResource}",
                   fn -> menu_for(library: [books: %{mod: SomeResource}]) end

      assert_raise RuntimeError, ~s(invalid entry "books" in section 'library', expected {name, map}), fn ->
        menu_for(library: ["books"])
      end
    end

    test "raises on invalid top level entries" do
      assert_raise RuntimeError,
                   "invalid entry :books, expected a map with exactly one of the keys :resource, :link, " <>
                     "or a section with the :entries key, got: %{mod: SomeResource}",
                   fn -> menu_for(books: %{mod: SomeResource}) end

      assert_raise RuntimeError, ~s(invalid entry "books", expected {name, map}), fn -> menu_for(["books"]) end
    end

    test "raises when an entry has more than one kind key, or a kind key and :entries" do
      assert_raise RuntimeError, ~r/^invalid entry :books, expected a map with exactly one of the keys/, fn ->
        menu_for(books: %{resource: SomeResource, link: "/books"})
      end

      assert_raise RuntimeError, ~r/^invalid entry :books in section 'library', expected a map/, fn ->
        menu_for(library: [books: %{resource: SomeResource, link: "/books"}])
      end

      assert_raise RuntimeError, ~r/^invalid entry :library, expected a map with exactly one of the keys/, fn ->
        menu_for(library: %{entries: [], link: "/library"})
      end
    end

    test "parses links by their :link key, with the same options as the macro" do
      tools = %Section{name: :tools, path: "tools", label: "Tools"}

      assert menu_for(
               site: %{link: "/"},
               tools: [mailbox: %{link: "https://mail.example.com", label: "Mail", target: "_blank"}]
             ) == [
               Link.new!(:site, "Site", "/", [], nil),
               Link.new!(:mailbox, "Mail", "https://mail.example.com", [target: "_blank"], tools)
             ]
    end

    test "raises on invalid links" do
      assert_raise ArgumentError, ~r/^Invalid options for link 'site'/, fn ->
        menu_for(site: %{link: "/", method: :fetch})
      end
    end

    test "raises on duplicate names, like the macros" do
      assert_raise RuntimeError, "duplicate resource 'books'", fn ->
        menu_for(books: %{resource: SomeResource}, authors: %{resource: SomeResource}, books: %{resource: Other})
      end

      assert_raise RuntimeError, "duplicate link 'books'", fn ->
        menu_for(books: %{resource: SomeResource}, books: %{link: "/books"})
      end

      assert_raise RuntimeError, "duplicate resource 'books' in section 'library'", fn ->
        menu_for(library: [books: %{link: "/books"}, books: %{resource: SomeResource}])
      end
    end

    test "raises on duplicate sections, like the macros" do
      assert_raise RuntimeError, "duplicate section 'library'", fn ->
        menu_for(library: [books: %{resource: SomeResource}], library: %{entries: [authors: %{resource: Other}]})
      end
    end

    test "allows the same name at the top level and in different sections" do
      entries =
        menu_for(
          books: %{resource: SomeResource},
          library: [books: %{resource: SomeResource}],
          archive: %{entries: [books: %{resource: SomeResource}]}
        )

      assert Enum.map(entries, &{&1.section && &1.section.name, &1.name}) == [
               {nil, :books},
               {:library, :books},
               {:archive, :books}
             ]
    end
  end

  describe "navigation_for/4" do
    test "uses the navigation from the macros" do
      assert Admin.navigation_for(PaxTest.NavigationAdmin, %{}, %{}, nil) ==
               {PaxTest.NavigationAdmin.__pax__(:navigation), [expand: true]}

      assert Admin.navigation_for(PaxTest.Admin, %{}, %{}, nil) == {[], [expand: false]}
    end

    defp navigation_for(navigation) do
      Owner.put(:runtime_admin_navigation, fn _, _, _ -> navigation end)
      Admin.navigation_for(PaxTest.RuntimeAdmin, %{}, %{}, nil)
    end

    test "parses the navigation/3 callback, with or without options" do
      entries = [members: %{resource: SomeResource}, sign_out: %{link: "/sign-out", method: :delete}]

      expected = [
        %Resource{name: :members, path: "members", label: "Members", section: nil, mod: SomeResource, opts: []},
        Link.new!(:sign_out, "Sign Out", "/sign-out", [method: :delete], nil)
      ]

      assert navigation_for(entries) == {expected, [expand: false]}
      assert navigation_for({entries, expand: true}) == {expected, [expand: true]}
    end

    test "raises on sections, invalid options, and duplicates" do
      for section <- [[books: %{resource: SomeResource}], %{entries: []}] do
        assert_raise RuntimeError,
                     "cannot declare section 'library' in the navigation, sections are only in the menu",
                     fn -> navigation_for(library: section) end
      end

      assert_raise ArgumentError, ~r/^Invalid options for navigation/, fn -> navigation_for({[], expand: 3}) end

      assert_raise RuntimeError, "duplicate link 'help'", fn ->
        navigation_for(help: %{link: "/help"}, help: %{link: "/more-help"})
      end

      assert_raise RuntimeError, "invalid navigation format, expected a keyword list: :nope", fn ->
        navigation_for(:nope)
      end
    end
  end

  describe "assign_menus/4" do
    test "assigns the menu and navigation, with their options" do
      socket = Admin.assign_menus(%Phoenix.LiveView.Socket{}, PaxTest.NavigationAdmin, %{}, %{})

      assert %Admin{
               menu: menu,
               menu_opts: [],
               navigation: navigation,
               navigation_opts: [expand: true]
             } = socket.assigns.pax_admin

      assert menu == PaxTest.NavigationAdmin.__pax__(:menu)
      assert navigation == PaxTest.NavigationAdmin.__pax__(:navigation)
    end

    test "raises on the same name in the menu and the navigation, like the macros" do
      Owner.put(:runtime_admin_navigation, fn _, _, _ -> [books: %{link: "/books"}] end)

      assert_raise RuntimeError, "duplicate link 'books'", fn ->
        Admin.assign_menus(%Phoenix.LiveView.Socket{}, PaxTest.RuntimeAdmin, %{}, %{})
      end
    end
  end

  describe "match_resource/3" do
    setup do
      %{entries: PaxTest.Admin.__pax__(:menu)}
    end

    test "matches by name or path, with or without a section", %{entries: entries} do
      assert %Resource{name: :books, section: nil} = Admin.match_resource(entries, nil, :books)
      assert %Resource{name: :books, section: nil} = Admin.match_resource(entries, nil, "books")
      assert %Resource{label: "More Books"} = Admin.match_resource(entries, :misc, :books)
      assert %Resource{label: "More Books"} = Admin.match_resource(entries, "misc", "books")
    end

    test "returns nil when there is no match", %{entries: entries} do
      assert Admin.match_resource(entries, nil, :authors) == nil
      assert Admin.match_resource(entries, "library", "books") == nil
    end

    test "never matches a link" do
      entries = PaxTest.NavigationAdmin.__pax__(:menu)

      assert Admin.match_resource(entries, nil, :site) == nil
      assert Admin.match_resource(entries, "tools", "mailbox") == nil
      assert %Resource{name: :authors} = Admin.match_resource(entries, "tools", "authors")
    end
  end

  describe "paths and urls" do
    test "dashboard" do
      assert Admin.dashboard_path(PaxTest.Admin) == "/admin"
      assert PaxTest.Admin.dashboard_path() == "/admin"
    end

    test "resource paths without a section" do
      assert Admin.resource_index_path(PaxTest.Admin, :books) == "/admin/r/books"
      assert Admin.resource_new_path(PaxTest.Admin, "books") == "/admin/r/books/new"
      assert Admin.resource_show_path(PaxTest.Admin, :books, [1]) == "/admin/r/books/1"
      assert Admin.resource_edit_path(PaxTest.Admin, :books, [1, "a b/c"]) == "/admin/r/books/edit/1/a%20b%2Fc"
    end

    test "resource paths with a section" do
      [_, resource | _] = PaxTest.Admin.__pax__(:menu)

      assert Admin.resource_index_path(PaxTest.Admin, :library, :authors) == "/admin/library/r/authors"
      assert Admin.resource_new_path(PaxTest.Admin, resource.section, resource) == "/admin/library/r/authors/new"
      assert Admin.resource_show_path(PaxTest.Admin, "library", "authors", [1]) == "/admin/library/r/authors/1"

      assert Admin.resource_edit_path(PaxTest.Admin, resource.section, resource, [1]) ==
               "/admin/library/r/authors/edit/1"
    end

    test "raises on invalid sections and resources" do
      assert_raise RuntimeError, "invalid section path: 123", fn ->
        Admin.resource_index_path(PaxTest.Admin, 123, :books)
      end

      assert_raise RuntimeError, "invalid resource path: 123", fn -> Admin.resource_index_path(PaxTest.Admin, 123) end
    end

    test "the admin module's path functions" do
      assert PaxTest.Admin.resource_index_path(:books) == "/admin/r/books"
      assert PaxTest.Admin.resource_index_path(:library, :authors) == "/admin/library/r/authors"
      assert PaxTest.Admin.resource_new_path(:books) == "/admin/r/books/new"
      assert PaxTest.Admin.resource_new_path(:library, :authors) == "/admin/library/r/authors/new"
      assert PaxTest.Admin.resource_show_path(:books, [1]) == "/admin/r/books/1"
      assert PaxTest.Admin.resource_show_path(:library, :authors, [1]) == "/admin/library/r/authors/1"
      assert PaxTest.Admin.resource_edit_path(:books, [1]) == "/admin/r/books/edit/1"
      assert PaxTest.Admin.resource_edit_path(:library, :authors, [1]) == "/admin/library/r/authors/edit/1"
    end

    test "urls" do
      endpoint = PaxTest.Endpoint

      assert Admin.resource_index_url(PaxTest.Admin, endpoint, nil, :books) == "http://localhost/admin/r/books"

      assert Admin.resource_new_url(PaxTest.Admin, endpoint, :library, :authors) ==
               "http://localhost/admin/library/r/authors/new"

      assert Admin.resource_show_url(PaxTest.Admin, endpoint, :books, [1]) == "http://localhost/admin/r/books/1"
      assert Admin.resource_edit_url(PaxTest.Admin, endpoint, :books, [1]) == "http://localhost/admin/r/books/edit/1"

      assert PaxTest.Admin.resource_index_url(endpoint, :books) == "http://localhost/admin/r/books"

      assert PaxTest.Admin.resource_index_url(endpoint, :library, :authors) ==
               "http://localhost/admin/library/r/authors"

      assert PaxTest.Admin.resource_new_url(endpoint, :books) == "http://localhost/admin/r/books/new"

      assert PaxTest.Admin.resource_show_url(URI.parse("https://example.com"), :books, [1]) ==
               "https://example.com/admin/r/books/1"

      assert PaxTest.Admin.resource_edit_url(endpoint, :library, :authors, [1]) ==
               "http://localhost/admin/library/r/authors/edit/1"
    end
  end

  describe "assign_admin/3" do
    test "assigns into the admin struct on a socket" do
      socket =
        %Phoenix.LiveView.Socket{} |> Admin.assign_admin(:active, :dashboard) |> Admin.assign_admin(title: "A")

      assert socket.assigns.pax_admin == %Admin{active: :dashboard, title: "A"}
    end

    test "assigns into the admin struct in an assigns map" do
      assigns = %{__changed__: %{}, pax: %Pax.Interface{}, pax_admin: %Admin{active: :resource}}
      assigns = Admin.assign_admin(assigns, :title, "A")

      assert assigns.pax_admin == %Admin{active: :resource, title: "A"}
    end
  end
end

defmodule Pax.Admin.RouterTest do
  use ExUnit.Case, async: true

  defmodule Router do
    use Phoenix.Router
    use Pax.Admin.Router
    import Phoenix.LiveView.Router

    pax_admin "/one", PaxTest.Admin

    scope "/scoped", PaxTest do
      pax_admin "/two", RuntimeAdmin,
        as: :two,
        root_layout: {MyLayouts, :root},
        layout: false,
        on_mount: PaxTest.CustomAdmin.Hook,
        session: %{"key" => "value"}
    end
  end

  defp live_route(path) do
    %{phoenix_live_view: {view, action, opts, live_session}} =
      Phoenix.Router.route_info(Router, "GET", path, "localhost")

    %{view: view, action: action, as: opts[:as], live_session: live_session}
  end

  test "records the full path of each admin" do
    assert Router.__pax__(:paths) == %{PaxTest.Admin => "/one", PaxTest.RuntimeAdmin => "/scoped/two"}
  end

  test "generates dashboard and resource routes, with and without sections" do
    for {path, view, action} <- [
          {"/one", PaxTest.Admin.DashboardLive, :dashboard},
          {"/one/r/books", PaxTest.Admin.ResourceLive, :index},
          {"/one/r/books/new", PaxTest.Admin.ResourceLive, :new},
          {"/one/r/books/edit/1/2", PaxTest.Admin.ResourceLive, :edit},
          {"/one/r/books/delete/1", PaxTest.Admin.ResourceLive, :delete},
          {"/one/r/books/1/2", PaxTest.Admin.ResourceLive, :show},
          {"/one/library/r/authors", PaxTest.Admin.ResourceLive, :index},
          {"/one/library/r/authors/new", PaxTest.Admin.ResourceLive, :new},
          {"/one/library/r/authors/edit/1", PaxTest.Admin.ResourceLive, :edit},
          {"/one/library/r/authors/delete/1", PaxTest.Admin.ResourceLive, :delete},
          {"/one/library/r/authors/1", PaxTest.Admin.ResourceLive, :show}
        ] do
      assert %{view: ^view, action: ^action} = live_route(path)
    end
  end

  test "infers the route helper names and default layouts" do
    assert %{as: :admin_dashboard, live_session: session} = live_route("/one")
    assert %{as: :admin_resource} = live_route("/one/r/books")
    assert session.name == PaxTest.Admin
    assert session.extra == %{root_layout: {Pax.Admin.Layouts, :root}, layout: {Pax.Admin.Layouts, :admin}}
  end

  test "accepts options for the helper names and live session" do
    assert %{as: :two_dashboard, view: PaxTest.RuntimeAdmin.DashboardLive, live_session: session} =
             live_route("/scoped/two")

    assert %{as: :two_resource} = live_route("/scoped/two/r/books")

    assert %{root_layout: {MyLayouts, :root}, layout: false, on_mount: [%{id: {PaxTest.CustomAdmin.Hook, :default}}]} =
             session.extra

    assert session.extra.session == %{"key" => "value"}
  end

  test "requires :as when it can't be inferred from the admin module" do
    assert_raise ArgumentError, ~r/could not infer :as option from Elixir.PaxTest.Owner/, fn ->
      Code.compile_string("""
      defmodule PaxTest.BadAdminRouter#{System.unique_integer([:positive])} do
        use Phoenix.Router
        use Pax.Admin.Router
        import Phoenix.LiveView.Router

        pax_admin "/bad", PaxTest.Owner
      end
      """)
    end
  end

  test "infers :as from nested admin modules" do
    {full_path, admin_mod, modules, opts} = compile_and_capture("PaxTest.MainAdmin.Nested")

    assert full_path == "/nested"
    assert admin_mod == PaxTest.MainAdmin.Nested

    assert modules == %{
             dashboard: PaxTest.MainAdmin.Nested.DashboardLive,
             resource: PaxTest.MainAdmin.Nested.ResourceLive
           }

    assert opts.dashboard == [as: :main_admin_nested_dashboard]
  end

  # __pax_admin__/4 needs a router that is still compiling, so capture its result from inside one
  defp compile_and_capture(admin) do
    name = "PaxTest.CaptureRouter#{System.unique_integer([:positive])}"

    module = Module.concat([name])

    Code.compile_string("""
    defmodule #{name} do
      use Phoenix.Router
      @result Pax.Admin.Router.__pax_admin__(__MODULE__, "/nested", #{admin}, [])
      def result, do: @result
    end
    """)

    module.result()
  end
end
