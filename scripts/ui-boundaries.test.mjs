import assert from "node:assert/strict";
import { readdir, readFile } from "node:fs/promises";
import { join } from "node:path";
import { test } from "node:test";
import ts from "typescript";

async function checkDirectory(dir) {
  for (const entry of await readdir(dir, { withFileTypes: true })) {
    if (["node_modules", "dist"].includes(entry.name)) continue;
    const path = join(dir, entry.name);
    if (entry.isDirectory()) {
      await checkDirectory(path);
      continue;
    }
    if (!/\.(css|tsx|jsx)$/.test(path)) continue;
    const source = await readFile(path, "utf8");
    if (path.endsWith(".css")) {
      assert.doesNotMatch(
        source,
        /\.jam-[\w-]+|#[a-f\d]{3,8}\b|\b(?:rgb|hsl)a?\(/i,
        path + " must use kit components and palette tokens",
      );
      continue;
    }
    const file = ts.createSourceFile(
      path,
      source,
      ts.ScriptTarget.Latest,
      true,
      ts.ScriptKind.TSX,
    );
    function visit(node) {
      if (ts.isJsxAttribute(node))
        assert.notEqual(
          node.name.getText(file),
          "style",
          path + " must use the kit for presentation",
        );
      if (ts.isJsxOpeningElement(node) || ts.isJsxSelfClosingElement(node))
        assert.ok(
          !["button", "input", "select", "dialog", "table"].includes(
            node.tagName.getText(file),
          ),
          path + " must use the kit control",
        );
      ts.forEachChild(node, visit);
    }
    visit(file);
  }
}
test("JamOS uses shared controls and theme colors", () =>
  checkDirectory("apps/client"));
