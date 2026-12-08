defmodule Mix.Tasks.Watch do
  @moduledoc """
  Watches and rebuilds Pax assets (JS and CSS).

  By default the assets are built minified, with the same flags as `mix assets.deploy`, so the output matches the
  copies committed in `priv/` and a rebuild only shows up in git when the sources really changed.

  ## Options

    * `--dev` - build unminified, with inline source maps, for debugging. The output will differ from the committed
      assets, so restore them with `git checkout priv/assets` (or run `mix assets.deploy`) before committing.

  This is not intended to be run by users of the Pax library. It is only useful when developing Pax itself.
  """

  use Mix.Task

  @shortdoc "Watches and rebuilds Pax assets (JS and CSS)"

  @impl Mix.Task
  def run(args) do
    {opts, _} = OptionParser.parse!(args, strict: [dev: :boolean])

    {esbuild_args, sass_args} =
      if opts[:dev] do
        {~w(--sourcemap=inline), ~w(--embed-source-map)}
      else
        {~w(--minify), ~w(--no-source-map --style=compressed)}
      end

    tasks = [
      Task.async(Esbuild, :install_and_run, [:pax, esbuild_args ++ ~w(--watch)]),
      Task.async(DartSass, :install_and_run, [:pax, sass_args ++ ~w(--watch)]),
      Task.async(Esbuild, :install_and_run, [:pax_admin, esbuild_args ++ ~w(--watch)]),
      Task.async(DartSass, :install_and_run, [:pax_admin, sass_args ++ ~w(--watch)]),
      Task.async(Phoenix.Copy, :watch, [:static])
    ]

    Task.await_many(tasks, :infinity)
  end
end
