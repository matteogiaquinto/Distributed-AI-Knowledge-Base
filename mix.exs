defmodule Knowledge.MixProject do
  use Mix.Project

  def project do
    [
      app: :knowledge,
      version: "0.1.0",
      elixir: "~> 1.17",
      deps: deps()
    ]
  end

  def application do
    [
      extra_applications: [:logger, :crypto, :inets, :ssl],
      mod: {Knowledge.Application, []}
    ]
  end

  defp deps do
    [{:plug_cowboy, "~> 2.7"}, {:jason, "~> 1.4"}]
  end
end
