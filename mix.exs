defmodule RiddlerA2UI.MixProject do
  use Mix.Project

  # A spike: the version stays at 0.0.0 and the package is never published.
  @version "0.0.0"
  @source_url "https://github.com/riddler/riddler_a2ui"

  def project do
    [
      app: :riddler_a2ui,
      version: @version,
      elixir: "~> 1.18",
      elixirc_paths: elixirc_paths(Mix.env()),
      start_permanent: Mix.env() == :prod,
      deps: deps(),
      name: "RiddlerA2UI",
      description: "A spike: can a screen Riddler presents be drawn by an official A2UI renderer",
      source_url: @source_url,
      test_coverage: [tool: ExCoveralls],
      dialyzer: [plt_add_apps: [:ex_unit, :mix]],
      preferred_cli_env: [
        coveralls: :test,
        "coveralls.detail": :test,
        "coveralls.html": :test
      ]
    ]
  end

  defp elixirc_paths(:test), do: ["lib", "test/support"]
  defp elixirc_paths(_env), do: ["lib"]

  def application do
    [
      extra_applications: [:logger]
    ]
  end

  # One runtime dependency and no more. `riddler` presents what a visitor
  # sees at one step of a Journey, and that is the input of the spike's one
  # function. There is deliberately no `package` block: nothing here is built
  # for Hex.
  defp deps do
    [
      # Runtime
      {:riddler, "~> 0.10"},

      # Dev / test
      {:ex_quality, "~> 0.16", only: :dev, runtime: false},
      {:credo, "~> 1.7", only: [:dev, :test], runtime: false},
      {:dialyxir, "~> 1.4", only: [:dev, :test], runtime: false},
      {:excoveralls, "~> 0.18", only: :test}
    ]
  end
end
