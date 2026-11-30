# Quality configuration for riddler_a2ui.
#
#   mix quality                 - full gate: format, compile, credo, dialyzer,
#                                 deps audit, full test suite with coverage.
#                                 Run before every commit.
#
#   mix quality --profile loop  - inner loop while implementing: skips dialyzer
#                                 and coverage, runs only the tests covering
#                                 changed code. Use between edits.
#
# Agents: prefer `--format json --report -` when you want to route on results.
#
# Deliberately small, as riddler's is: adopting a custom stage is a decision to
# record when there is something for it to protect, not a default to inherit.
#
# There is deliberately no .credo.exs either: credo's own defaults under
# --strict are the gate until this package has a reason to deviate from one.
#
[
  format: [
    check: true
  ],
  compile: [
    warnings_as_errors: true
  ],
  credo: [
    strict: true
  ],
  # The docs stages run wherever ex_doc is installed. It is not a dependency
  # of this spike, which never publishes docs, so they report as skipped.
  docs: [
    enabled: :auto
  ],
  doc_links: [
    enabled: :auto
  ],
  # The README stage checks the README keeps the shape of an introduction
  # and a map: what, why, install, one basic-usage snippet, and the links
  # grouped by the reader's question. Findings fail the gate; the stage is
  # never lowered to a warning to get a run green.
  readme: [enabled: :auto, severity: :error],
  profiles: [
    loop: [
      stages: [:format, :compile, :credo, :test],
      test: [scope: :changed, coverage: false]
    ]
  ]
]
