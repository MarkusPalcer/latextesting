# Running Tests

[← User Guide](README.md)

## Using a Host Task

Run definitions with the test command configured by the host application. The
host task is responsible for loading the gem and connecting its compiler
workflow.

## Using the Runner API Directly

For a host application that manages its own task, load the gem and use the
public runner methods:

```ruby
require "latextesting"

fixtures = LatexTesting.scan("test")
LatexTesting.run
```

`scan` recursively discovers recognized definition files and returns fixtures.
Pass a fixture to `run` to execute all of its tests, or pass one of its tests
to run just that test (the fixture is still compiled):

```ruby
LatexTesting.run(fixture: fixtures.first)
LatexTesting.run(test: fixtures.first.tests.first)
```

Pass options to select output, enable manual visual tests, and choose the JUnit
XML report path:

```ruby
LatexTesting.run(user_interaction: true)
LatexTesting.run(
  output: :short,
  summary: true,
  failures: true,
  junit_report: "out/testresults.xml"
)
```

Manual tests are skipped by default and recorded as skipped in the XML report.
Interactive runs show each test description and the persistent PDF path, then
prompt for `yes`/`y` or `no`/`n`. A yes response prints `PASSED`; a no
response fails that test. A fixture build failure or unexpected compilation
result fails its selected tests; a failed test does not stop later tests.

`output` accepts `:verbose`, `:test`, `:fixture`, `:short`, or `:quiet`.
`:verbose` preserves the detailed per-test output; `:test` prints only
`PASS`/`FAIL`/`SKIP` per test; `:fixture` prints one outcome-count line per
fixture; `:short` prints `.`/`F`/`S` without separators and is the default.
`:quiet` suppresses progress output, while enabled final failure details and
the summary are still printed. The `summary` and `failures` options default to
`true`; failures are listed before the summary. The success rate divides
successful tests by executed tests, excluding skips. With no executed tests,
the rate is `n/a`. Statuses are colorized consistently in every output mode:
success is green, failure is red, and skip is yellow.

Each run overwrites the JUnit XML report with only the tests executed in that
run. The report option is `junit_report`; when omitted, it writes
`testresults.xml` in the current working directory. JUnit `<testsuite>`
elements represent fixtures.

To load one particular definition file instead, use `LatexTesting.parse_file`
and then call `LatexTesting.run`.
