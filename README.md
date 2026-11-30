# RiddlerA2UI

RiddlerA2UI is a spike. It asks whether a screen that
[Riddler](https://hex.pm/packages/riddler) presents can be drawn by an
official [A2UI](https://a2ui.org) renderer instead of a renderer of our own.
It answers with one pure function from a presented screen to an A2UI surface,
proven in a browser, and a written report: keep it, seed a package, or drop it.

## Why RiddlerA2UI

Riddler answers what one visitor sees at one step of a Journey: a screen of
questions, such as a patron registration form. Every renderer a host writes for
those screens is code to build and keep in step. If an existing renderer can
draw the screen from a plain data description, a host gets its screens drawn
without that code. The spike finds out whether that holds, and what a mapping
loses on the way, a secret question included: it is mapped to an obscured text
field, and the report says what that leaks.

## Installation

This package is never published: its version is `0.0.0` and stays there, and it
takes no tag, no release and no Hex publish. There is nothing to add to another
project's `mix.exs`. To work on the spike, clone the repository and fetch its
dependencies:

```bash
git clone https://github.com/riddler/riddler_a2ui.git
cd riddler_a2ui
mix deps.get
```

Its own `mix.exs` asks for one runtime dependency and no more:

```elixir
def deps do
  [
    {:riddler, "~> 0.9"}
  ]
end
```

## Basic usage

There is nothing to call yet. Compiling the package is the whole of what it does
at this version:

```bash
mix compile
```

The function from a presented patron registration screen to an A2UI surface
comes with the next piece of work, and the browser page that draws it will live
in `harness/` as a development dependency only.

## Documentation

- Look up
  - [Riddler](https://hexdocs.pm/riddler): the package whose screens this spike draws.
  - [A2UI](https://a2ui.org): the renderer and the surface format under test.

## Compatibility

RiddlerA2UI needs Elixir 1.18 or later (`elixir: "~> 1.18"`). It has one
runtime dependency, [riddler](https://hex.pm/packages/riddler) `~> 0.9`, which
presents each step of a Journey. Nothing in the statifier family is a
dependency.

## License

MIT. See [LICENSE](https://github.com/riddler/riddler_a2ui/blob/main/LICENSE).
