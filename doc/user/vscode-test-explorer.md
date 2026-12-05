# VS Code Test Explorer

[← User Guide](README.md)

The LatexTesting Test Explorer discovers Ruby definition files and displays
their fixtures and named tests in VS Code's **Testing** view. It runs tests
through the LatexTesting Ruby bridge directly; it does not invoke Rake. Manual
tests remain non-interactive and appear as skipped.

## Requirements

- VS Code 1.80 or newer, with the Testing view enabled (it is built into VS
  Code).
- Ruby 3.2 or newer and Bundler 4.0.22, matching the PnP-Prep lockfile.
- An initialized `gems/latextesting` submodule and the PnP-Prep bundle installed
  from the repository root.
- TeX Live, `latexmk`, and the TeX packages used by the selected fixtures.
  PDF assertions also require the bundle's HexaPDF dependency.
- Node.js 20 or newer and npm to build and package the local VSIX. Node/npm are
  needed to develop/package the adapter, not to run the installed extension.

For the supported Docker/devcontainer environment, initialize the submodule and
install the Ruby dependencies before opening the Test Explorer:

```sh
git submodule update --init --recursive
bundle install
```

In the PnP-Prep devcontainer, Node.js 22 is installed by the Node devcontainer
feature and Bundler dependencies are installed by `postCreateCommand`.

LatexTesting also has its own `.devcontainer/` definition. Clone the
LatexTesting repository independently, open that repository in VS Code, and
choose **Dev Containers: Reopen in Container**. Its container installs TeX
Live/`latexmk`, Ruby development tools, Bundler 4.0.22, and Node.js 22; its
`postCreateCommand` installs the Ruby bundle and the adapter's npm dependencies.
This setup does not require the PnP-Prep repository or submodule.

## Build and install the local extension

From the PnP-Prep root:

```sh
cd gems/latextesting/vscode
npm ci
npm test
npm run package
```

The package command creates `gems/latextesting/vscode/latextesting.vsix`. In
VS Code, open **Extensions**, choose **Install from VSIX...** from the
Extensions view menu, and select that file. When working in a devcontainer,
install it into the active remote/container VS Code environment. After
installation, reload the VS Code window.

When developing from an independent LatexTesting checkout, run the same npm
commands from its `vscode/` directory; the VSIX is written to
`vscode/latextesting.vsix`.

Both PnP-Prep and the standalone LatexTesting repository include a **Debug
LatexTesting Test Explorer** launch configuration for developing the extension
without installing the VSIX. Install Node dependencies first with `npm ci`;
select that launch configuration to open an Extension Development Host window.

## Run and inspect tests

Open the repository's **Testing** view. Definition files, fixtures, and tests
appear as a hierarchy. Use the refresh button to rescan definitions, the
run button beside an item to run that selection, or the view's run-all action
to run all discovered tests. A fixture is built once for each selected group of
tests.

Passed tests are marked passed, failed tests are marked failed with their
failure message, and manual tests are marked skipped. Captured fixture output
is attached to the fixture in the Test Results output. Test PDFs and logs use
the normal LatexTesting output tree under `out/`.

The workspace defaults are in `.vscode/settings.json`:

| Setting | Default | Description |
|---|---|---|
| `latextesting.projectRoot` | `.` | Directory containing the project `Gemfile`. |
| `latextesting.testRoot` | `test` | Definition root, relative to the project root unless absolute. |
| `latextesting.outputDir` | `out` | Artifact directory, relative to the project root unless absolute. |
| `latextesting.bundleCommand` | `bundle` | Bundler executable used to invoke the bridge. |

The extension invokes `bundle exec ruby` from the project root. It does not
need `rake` for discovery or execution. To run the framework's own unit specs,
use `bundle exec rspec` from `gems/latextesting`; these are separate from the
fixture tests shown in the VS Code Testing view.
