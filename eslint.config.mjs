import js from "@eslint/js";
import { defineConfig } from "eslint/config";
import hooks from "eslint-plugin-react-hooks";
import tseslint from "typescript-eslint";

export default defineConfig(
  {
    files: ["packages/ui/src/**/*.{ts,tsx}", "apps/jamos/**/*.{ts,tsx}"],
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
    rules: {
      "@typescript-eslint/no-non-null-assertion": "error",
      "no-nested-ternary": "error",
      "@typescript-eslint/consistent-type-imports": "error",
    },
  },
  {
    files: ["apps/jamos/{gallery,src}/**/*.tsx"],
    rules: {
      "no-restricted-syntax": [
        "error",
        {
          selector: "JSXAttribute[name.name=/^(style|className)$/]",
          message:
            "Use a Strawberry UI component or add a semantic variant to the kit.",
        },
      ],
    },
  },
);
