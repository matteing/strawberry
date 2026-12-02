For JamOS, its gallery, and Strawberry UI, apply the vendored
[Vercel React best practices](.agents/skills/react-best-practices/SKILL.md).
The upstream snapshot is vercel-labs/agent-skills at
`5a37a6329fbad3666c3207392a6a7c0110e92efb`.
Keep the public components and semantic styling in `packages/ui`. JamOS and
its gallery live in `apps/client`. Both frontend workspaces use the root
`eslint.config.mjs`, `tsconfig.json`, and `.prettierrc.json`.
Run `npm run ui:check`, both Vite builds, and `npm run ui:test` after React changes.

## React readability

- Give each function one sequence a reader can follow. In a component, keep related
  state together, then handlers, then the rendered window. Use a blank line when
  moving from one of those jobs to the next.
- Use braces for every branch. Separate guards, effects, functions, and the final
  return with a blank line. Keep related declarations together, such as the two
  state values for a login form.
- Pair each error message with its recovery action. In JamOS, a failed logout
  retries logout and a failed session fetch retries the fetch. Give those branches
  names when an inline callback would make the distinction hard to see.
- Keep comments beside decisions that depend on product behavior, such as why a
  receipt is written when a message opens. Let names explain ordinary rendering.

Run `npm run ui:format` to apply the ESLint fixes and Prettier. Run
`npm run ui:check` to verify formatting, lint, types, and kit boundaries.
CI runs that same check through mise.
