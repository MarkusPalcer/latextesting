# Build Lifecycle

[← Developer Guide](README.md)

For each configured `Fixture`, the framework:

1. Verifies that a `.tex` file was selected and exists.
2. Creates a temporary directory.
3. Calls its configured build callback with the original absolute source path
   and temporary output directory.
4. Checks the callback's `success` value against the fixture's
   `expect_compilation_failure` setting.
5. Copies or records build artifacts, then runs every named test in order.
   Each test is reported independently, and a failure does not stop later
   tests from running.
6. Removes the temporary directory when fixture execution leaves the block.

By default, the framework uses `LatexTesting::BuildCallbacks.latexmk`. A
callback receives `(source_path, temporary_output_directory)` and returns a
Hash with `success` (`true` or `false`), `pdf_filename`, and `log_filename`.
The artifact names must be relative to the temporary output directory and
must remain inside it. The framework checks that a successful build produced
the reported PDF and copies it to persistent output; a failed build saves its
reported log beside the PDF. A callback should only compile the source file:
temporary-directory creation, artifact validation, and copying belong to
LatexTesting.

Hosts can pass `build_callback:` to `LatexTesting.scan` to use another
compiler. A callback can return artifact names that differ from the source
basename; the runner uses the returned filenames for PDF and log access. A
missing `latexmk` executable is reported as a build failure with an explicit
diagnostic.

## Build Timeout

Each fixture has a build timeout that limits how long the build callback may
run. The timeout defaults to 120 seconds and can be configured per fixture with
the `build_timeout` DSL method or globally via the `build_timeout` option to
`LatexTesting.run`. `Runner.run` options take precedence over fixture-level
settings.

Accepted forms:
* Integer — treated as seconds, e.g. `30`
* String with unit — e.g. `"30s"`, `"5m"`, `"1h30s"`
* String without unit — treated as seconds, e.g. `"90"`

When the build callback exceeds the timeout, `Timeout::Error` is raised and all
tests in the fixture are marked failed with a message like
`Build timed out after 30 seconds`. No test blocks are executed for that
fixture.

Successful PDFs are copied once per fixture to a sibling file named after the
fixture (for example, `out/test/.../A6 Geometry.pdf`). Failed build logs are
stored beside the PDF with a `.log` extension (for example,
`out/test/.../A6 Geometry.log`). The directory hierarchy is derived from the
definition file and fixture name. The output root is selected with
`output_dir:` in `LatexTesting.scan` and defaults to `out/` under the working
directory captured when LatexTesting is loaded. The definition-relative
structure is calculated from `project_root:`, which defaults to that same
captured directory.

`Test#execute` catches `StandardError`, records each result, and renders it
according to the runner's output mode. `:verbose` prints the detailed status
lines; `:test`, `:fixture`, `:short`, and `:quiet` use the corresponding
compact progress behavior. A skipped manual test is tracked separately for
console summaries and is marked skipped in JUnit. A fixture-level build failure
or unexpected build result marks each selected test failed and prevents test
blocks from running.

The PDF is copied to the fixture's persistent output path before tests run.
`pdf_path` and `generated_pdf` use that copied file, while `log` reads the
callback-reported temporary build log. A `manual_test` is skipped by default. When
`LatexTesting.run` receives `user_interaction: true`, it shows the test
description and persistent PDF path and accepts `yes`/`y` or `no`/`n`;
acceptance prints `PASSED` and rejection fails the test. Even when skipped,
`manual_test` verifies that the persistent PDF exists; a missing PDF fails
that test. The module-level runner does not aggregate individual Boolean
results into the process exit status.
