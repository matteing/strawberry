import js from "@eslint/js";
import { defineConfig } from "eslint/config";
import stylistic from "@stylistic/eslint-plugin";
import hooks from "eslint-plugin-react-hooks";
import tseslint from "typescript-eslint";

// Match declarations with bodies while keeping the UI package's re-export list compact.
const declarations = [
  "function",
  "class",
  "multiline-type",
  {
    selector:
      "ExportNamedDeclaration[declaration.type=/^(FunctionDeclaration|ClassDeclaration)$/]",
  },
];
const effects = {
  selector: "ExpressionStatement[expression.callee.name=/^use(Effect|LayoutEffect)$/]",
};

export default defineConfig(
  {
    files: ["packages/ui/src/**/*.{ts,tsx}", "apps/client/**/*.{ts,tsx}"],
    ignores: ["**/dist/**"],
    extends: [
      js.configs.recommended,
      tseslint.configs.recommendedTypeChecked,
      hooks.configs.flat.recommended,
    ],
    languageOptions: {
      parserOptions: {
        projectService: true,
        tsconfigRootDir: import.meta.dirname,
      },
    },
    plugins: { "@stylistic": stylistic },
    rules: {
      curly: ["error", "all"],
      "@stylistic/padding-line-between-statements": [
        "error",
        { blankLine: "always", prev: "import", next: "*" },
        { blankLine: "any", prev: "import", next: "import" },
        {
          blankLine: "always",
          prev: "*",
          next: [...declarations, effects, "return", "if", "try"],
        },
        { blankLine: "always", prev: [...declarations, effects, "if", "try"], next: "*" },
      ],
      "@typescript-eslint/no-non-null-assertion": "error",
      "no-nested-ternary": "error",
      "@typescript-eslint/consistent-type-imports": "error",
    },
  },
  {
    files: ["apps/client/{gallery,src}/**/*.tsx"],
    rules: {
      "no-restricted-syntax": [
        "error",
        {
          selector: "JSXAttribute[name.name=/^(style|className)$/]",
          message: "Use a Strawberry UI component or add a semantic variant to the kit.",
        },
      ],
    },
  },
);
