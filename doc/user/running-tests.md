# Running Tests

[← User Guide](README.md)

## Using a Host Task

Run definitions with the test command configured by the host application. The
host task is responsible for loading the gem and connecting its compiler
workflow.

## Using the Runner API Directly

LatexTesting can run directly without a host task or Rake integration. Load
the gem and use the public runner methods:

```ruby
require "latextesting"

project_root = File.expand_path("path/to/project")
fixtures = LatexTesting.scan(
  File.join(project_root, "test"),
  project_root: project_root,
  output_dir: File.join(project_root, "out")
)
LatexTesting.run
```

`scan` recursively discovers recognized definition files and returns fixtures.
The built-in `LatexTesting::BuildCallbacks.latexmk` callback is used by
default; it requires a working `latexmk` command and TeX Live installation.
Pass `build_callback:` to `scan` to use a different compiler. The callback
receives the original source path and a temporary output directory, and
returns a Hash with `success`, `pdf_filename`, and `log_filename`. The
filenames are relative to the temporary directory; LatexTesting validates and
copies the artifacts into its configured output tree.
Pass a fixture to `run` to execute all of its tests, or pass one of its tests
to run just that test (the fixture is still compiled):

```ruby
LatexTesting.run(fixture: fixtures.first)
LatexTesting.run(test: fixtures.first.tests.first)
```

The [VS Code Test Explorer guide](vscode-test-explorer.md) describes the local
extension for discovering and running fixtures from the Testing view.

## Runtime Requirements

LatexTesting is intended to run in a TeX Live Docker container or devcontainer.
The built-in callback requires Ruby 3.2 or newer, the installed Ruby gem
dependencies, the `latexmk` executable, and a TeX Live installation with the
packages used by the source files. Install the gem dependencies with Bundler;
the gem declares HexaPDF for PDF inspection and RSpec expectations for test
execution. When building a development image, include Ruby headers and native
build tools if any bundled gems need compilation. A smaller TeX image must
install `latexmk` and the TeX packages required by the test fixtures.

Pass options to select output, enable manual visual tests, choose the JUnit
XML report path, and set the build timeout:

```ruby
LatexTesting.run(user_interaction: true)
LatexTesting.run(
  output: :short,
  summary: true,
  failures: true,
  junit_report: "out/testresults.xml",
  build_timeout: "5m"
)
```

`build_timeout` accepts an Integer (seconds) or a duration String like
`"30s"`, `"5m"`, or `"1h30s"`. The default is 120 seconds. When a build
exceeds the timeout, every test in that fixture fails with a timeout message.
The option can also be set per fixture with the `build_timeout` method inside a
fixture block; `Runner.run` options take precedence.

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
