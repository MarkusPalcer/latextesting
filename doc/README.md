# LatexTesting Documentation

Choose a guide based on your role:

- **Users** write fixture tests and consume the framework as a black box. Start
  with the [user guide](user/README.md) or go directly to the
  [quick start](user/quick-start.md). For VS Code discovery and execution, see
  the [Test Explorer guide](user/vscode-test-explorer.md).
- **Developers** work on the framework itself. The
  [developer guide](developer/README.md) documents the implementation and
  development workflow, including the [VS Code adapter](developer/vscode-adapter.md).

LatexTesting includes a `latexmk` build callback and accepts custom compiler
callbacks. The [build lifecycle guide](developer/build-lifecycle.md) documents
the callback contract and artifact handling.
