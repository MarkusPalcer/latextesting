# VS Code Adapter

[← Developer Guide](README.md)

The local VS Code extension lives in `vscode/` at the LatexTesting repository
root. It is an independently packaged TypeScript project and does not add
Node.js dependencies to the Ruby gem.

## Components and protocol

- `src/extension.ts` owns the VS Code `TestController`, hierarchical test
  items, run profiles, cancellation, and result presentation.
- `src/protocol.ts` contains the pure tree-selection and result-mapping
  functions used by unit tests.
- `bin/bridge.rb` reads one JSON request from stdin and writes one JSON response
  to stdout. The extension starts it with `bundle exec ruby`.
- `lib/latextesting/vscode_bridge.rb` scans definition files and serializes
  identifiers. Run requests resolve file, fixture, or test selections, group
  selected tests by fixture, and call `Fixture#execute(tests: ...)` so each
  fixture builds once.

The bridge protocol accepts `operation` (`discover` or `run`),
`project_root`, `test_root`, and `output_dir`. Run requests also accept `ids`.
Discovery returns definition files containing fixtures and named tests. Run
responses return each selected test's `passed`, `failed`, or `skipped` state,
failure message, and captured fixture output. Manual tests are never prompted
for by the bridge; the regular default execution records them as skipped.
Definition and test identifiers are deterministic hashes of their relative
definition path, fixture name, and (for tests) test name.

Each VS Code run uses a fresh Ruby process. This matters because LatexTesting
caches parsed definitions and registers fixture objects process-wide.

## Development and packaging

From `vscode/`, use Node.js 20 or newer:

```sh
npm ci
npm test
npm run package
```

`npm test` compiles TypeScript and runs the Mocha unit suite. `npm run package`
creates a local `latextesting.vsix`. The extension is not published to a
Marketplace as part of this project.

For iterative extension development, launch the **Debug LatexTesting Test
Explorer** configuration in either the PnP-Prep workspace or the standalone
LatexTesting repository's root `.vscode/launch.json`. Both open an Extension
Development Host with the current source. The standalone repository also has
tasks for compiling/packaging the extension and running the Ruby specs.

The Ruby bridge specs are part of the gem's RSpec suite:

```sh
bundle exec rspec spec/vscode_bridge_spec.rb
```

Use the standalone [LatexTesting devcontainer](../../.devcontainer/devcontainer.json)
to work on the gem and extension without checking out PnP-Prep. It installs
Ruby/Bundler, TeX Live/latexmk, and Node.js and installs both the Ruby and
extension dependencies when the container is created.
