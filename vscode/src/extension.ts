import * as childProcess from "node:child_process";
import * as path from "node:path";
import * as vscode from "vscode";
import {
  DefinitionFile,
  DiscoveryResponse,
  indexRunResults,
  mapExecutionError,
  mapResult,
  RunResponse,
  selectTestIds,
} from "./protocol";

export async function activate(context: vscode.ExtensionContext): Promise<void> {
  const output = vscode.window.createOutputChannel("LatexTesting");
  const controller = vscode.tests.createTestController("latextesting", "LatexTesting");
  const testItems = new Map<string, vscode.TestItem>();
  const fixtureItems = new Map<string, vscode.TestItem>();
  let definitions: DefinitionFile[] = [];

  const refresh = async (): Promise<void> => {
    const workspace = vscode.workspace.workspaceFolders?.[0];
    if (!workspace) {
      output.appendLine("LatexTesting needs an open workspace folder.");
      return;
    }

    try {
      const projectRoot = getProjectRoot(workspace);
      definitions = await callBridge<DiscoveryResponse>(
        context,
        workspace,
        { operation: "discover" },
      ).then((response) => response.files);
      controller.items.replace([]);
      testItems.clear();
      fixtureItems.clear();
      addDefinitionItems(controller, definitions, projectRoot, testItems, fixtureItems);
    } catch (error) {
      output.appendLine(`Discovery failed: ${errorMessage(error)}`);
      output.show(true);
    }
  };

  controller.refreshHandler = refresh;
  controller.createRunProfile(
    "Run LatexTesting Tests",
    vscode.TestRunProfileKind.Run,
    async (request, token) => {
      const run = controller.createTestRun(request);
      const includeIds = request.include?.map((item) => item.id);
      const excludeIds = request.exclude?.map((item) => item.id) ?? [];
      const selectedIds = selectTestIds(definitions, includeIds, excludeIds);
      const selectedItems = selectedIds
        .map((id) => testItems.get(id))
        .filter((item): item is vscode.TestItem => item !== undefined);
      selectedItems.forEach((item) => {
        run.enqueued(item);
        run.started(item);
      });

      try {
        const workspace = vscode.workspace.workspaceFolders?.[0];
        if (!workspace) throw new Error("LatexTesting needs an open workspace folder.");
        if (selectedItems.length === 0) return;

        const response = await callBridge<RunResponse>(
          context,
          workspace,
          { operation: "run", ids: selectedIds },
          token,
        );
        const results = indexRunResults(response, selectedIds);

        for (const fixture of response.fixtures) {
          const item = fixtureItems.get(fixture.id);
          if (item && fixture.output) run.appendOutput(toVsCodeOutput(fixture.output), undefined, item);
        }

        for (const id of selectedIds) {
          const item = testItems.get(id);
          const result = results.get(id);
          if (!item || !result) continue;

          const mapped = mapResult(result);
          switch (mapped.outcome) {
            case "passed":
              run.passed(item);
              break;
            case "skipped":
              run.skipped(item);
              break;
            case "failed":
              run.failed(item, new vscode.TestMessage(mapped.message ?? result.name));
              break;
          }
        }
      } catch (error) {
        const mappedError = mapExecutionError(error, token.isCancellationRequested);
        for (const item of selectedItems) {
          if (mappedError.outcome === "skipped") {
            run.skipped(item);
          } else {
            run.errored(item, new vscode.TestMessage(mappedError.message ?? "LatexTesting failed."));
          }
        }
        output.appendLine(`Test run failed: ${errorMessage(error)}`);
      } finally {
        run.end();
      }
    },
    true,
  );

  context.subscriptions.push(controller, output);
  await refresh();
}

function addDefinitionItems(
  controller: vscode.TestController,
  files: DefinitionFile[],
  projectRoot: string,
  testItems: Map<string, vscode.TestItem>,
  fixtureItems: Map<string, vscode.TestItem>,
): void {
  for (const file of files) {
    const fileItem = controller.createTestItem(
      file.id,
      path.basename(file.path),
      vscode.Uri.file(path.join(projectRoot, file.path)),
    );
    controller.items.add(fileItem);

    for (const fixture of file.fixtures) {
      const fixtureItem = controller.createTestItem(fixture.id, fixture.name, fileItem.uri);
      fixtureItems.set(fixture.id, fixtureItem);
      fileItem.children.add(fixtureItem);

      for (const test of fixture.tests) {
        const testItem = controller.createTestItem(test.id, test.name, fileItem.uri);
        testItems.set(test.id, testItem);
        fixtureItem.children.add(testItem);
      }
    }
  }
}

function callBridge<T>(
  context: vscode.ExtensionContext,
  workspace: vscode.WorkspaceFolder,
  payload: Record<string, unknown>,
  token?: vscode.CancellationToken,
): Promise<T> {
  const configuration = vscode.workspace.getConfiguration("latextesting", workspace.uri);
  const projectRoot = getProjectRoot(workspace);
  const bundleCommand = configuration.get<string>("bundleCommand", "bundle");
  const bridgePath = path.join(context.extensionPath, "bin", "bridge.rb");
  const request = {
    ...payload,
    project_root: projectRoot,
    test_root: configuration.get<string>("testRoot", "test"),
    output_dir: configuration.get<string>("outputDir", "out"),
  };

  return new Promise<T>((resolve, reject) => {
    if (token?.isCancellationRequested) {
      reject(new Error("Test run cancelled."));
      return;
    }

    const process = childProcess.spawn(bundleCommand, ["exec", "ruby", bridgePath], {
      cwd: projectRoot,
      stdio: ["pipe", "pipe", "pipe"],
    });
    let stdout = "";
    let stderr = "";
    const cancellation = token?.onCancellationRequested(() => process.kill());

    process.stdout.setEncoding("utf8");
    process.stderr.setEncoding("utf8");
    process.stdout.on("data", (chunk: string) => (stdout += chunk));
    process.stderr.on("data", (chunk: string) => (stderr += chunk));
    process.on("error", (error) => {
      cancellation?.dispose();
      reject(error);
    });
    process.on("close", (code) => {
      cancellation?.dispose();
      if (token?.isCancellationRequested) {
        reject(new Error("Test run cancelled."));
        return;
      }

      try {
        const response = JSON.parse(stdout) as T & { error?: { message?: string } };
        if (response.error) throw new Error(response.error.message ?? "LatexTesting bridge failed.");
        if (code !== 0) throw new Error(stderr || `LatexTesting bridge exited with code ${code}.`);
        resolve(response);
      } catch (error) {
        reject(error);
      }
    });
    process.stdin.end(JSON.stringify(request));
  });
}

function getProjectRoot(workspace: vscode.WorkspaceFolder): string {
  const configuration = vscode.workspace.getConfiguration("latextesting", workspace.uri);
  return path.resolve(workspace.uri.fsPath, configuration.get<string>("projectRoot", "."));
}

function toVsCodeOutput(value: string): string {
  return value.replace(/\r?\n/g, "\r\n");
}

function errorMessage(error: unknown): string {
  return error instanceof Error ? error.message : String(error);
}
