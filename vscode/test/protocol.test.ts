import * as assert from "node:assert/strict";
import { describe, it } from "mocha";
import {
  DefinitionFile,
  indexRunResults,
  mapExecutionError,
  mapResult,
  selectTestIds,
} from "../src/protocol";

const tree: DefinitionFile[] = [
  {
    id: "file:one",
    path: "test/one_tests.rb",
    fixtures: [
      {
        id: "fixture:one",
        name: "One",
        tests: [
          { id: "test:one-a", name: "A" },
          { id: "test:one-b", name: "B" },
        ],
      },
    ],
  },
  {
    id: "file:two",
    path: "test/two_tests.rb",
    fixtures: [
      {
        id: "fixture:two",
        name: "Two",
        tests: [{ id: "test:two-a", name: "C" }],
      },
    ],
  },
];

describe("VS Code test protocol", () => {
  it("expands file and fixture selections while retaining test selections", () => {
    assert.deepEqual(selectTestIds(tree, ["file:one", "test:two-a"]), [
      "test:one-a",
      "test:one-b",
      "test:two-a",
    ]);
    assert.deepEqual(selectTestIds(tree, ["fixture:two"]), ["test:two-a"]);
  });

  it("runs all tests when no items are included and applies exclusions", () => {
    assert.deepEqual(selectTestIds(tree), ["test:one-a", "test:one-b", "test:two-a"]);
    assert.deepEqual(selectTestIds(tree, ["file:one"], ["fixture:one"]), []);
  });

  it("maps passed, failed, and skipped results and preserves failure details", () => {
    assert.deepEqual(
      mapResult({ id: "a", fixture_id: "f", name: "A", result: "passed", message: null }),
      { outcome: "passed" },
    );
    assert.deepEqual(
      mapResult({ id: "b", fixture_id: "f", name: "B", result: "failed", message: "details" }),
      { outcome: "failed", message: "details" },
    );
    assert.deepEqual(
      mapResult({ id: "c", fixture_id: "f", name: "C", result: "skipped", message: null }),
      { outcome: "skipped" },
    );
  });

  it("rejects incomplete bridge responses", () => {
    assert.throws(
      () => indexRunResults({ fixtures: [], tests: [] }, ["test:missing"]),
      /returned no result/,
    );
  });

  it("maps cancelled executions to skipped and other bridge errors to failures", () => {
    assert.deepEqual(mapExecutionError(new Error("cancel"), true), { outcome: "skipped" });
    assert.deepEqual(mapExecutionError(new Error("bridge failed"), false), {
      outcome: "failed",
      message: "bridge failed",
    });
  });
});
