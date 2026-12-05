export type TestOutcome = "passed" | "failed" | "skipped";

export interface TestCase {
  id: string;
  name: string;
}

export interface Fixture {
  id: string;
  name: string;
  tests: TestCase[];
}

export interface DefinitionFile {
  id: string;
  path: string;
  fixtures: Fixture[];
}

export interface DiscoveryResponse {
  files: DefinitionFile[];
}

export interface RunResponse {
  fixtures: Array<{ id: string; output: string }>;
  tests: Array<{
    id: string;
    fixture_id: string;
    name: string;
    result: TestOutcome;
    message: string | null;
  }>;
}

export interface MappedResult {
  outcome: TestOutcome;
  message?: string;
}

export function selectTestIds(
  files: DefinitionFile[],
  includedIds?: string[],
  excludedIds: string[] = [],
): string[] {
  const includeAll = !includedIds || includedIds.length === 0;
  const selected: string[] = [];

  for (const file of files) {
    for (const fixture of file.fixtures) {
      for (const test of fixture.tests) {
        const ancestors = [file.id, fixture.id, test.id];
        const included = includeAll || ancestors.some((id) => includedIds.includes(id));
        const excluded = ancestors.some((id) => excludedIds.includes(id));
        if (included && !excluded) selected.push(test.id);
      }
    }
  }
  return selected;
}

export function mapResult(test: RunResponse["tests"][number]): MappedResult {
  switch (test.result) {
    case "passed":
    case "skipped":
      return { outcome: test.result };
    case "failed":
      return { outcome: "failed", message: test.message || test.name };
    default: {
      const exhaustive: never = test.result;
      throw new Error(`Unknown LatexTesting result: ${String(exhaustive)}`);
    }
  }
}

export function mapExecutionError(error: unknown, cancelled: boolean): MappedResult {
  if (cancelled) return { outcome: "skipped" };
  return {
    outcome: "failed",
    message: error instanceof Error ? error.message : String(error),
  };
}

export function indexRunResults(
  response: RunResponse,
  expectedIds: string[],
): Map<string, RunResponse["tests"][number]> {
  const results = new Map(response.tests.map((test) => [test.id, test]));
  for (const id of expectedIds) {
    if (!results.has(id)) throw new Error(`LatexTesting returned no result for ${id}`);
  }
  return results;
}
