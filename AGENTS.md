For JamOS, its gallery, and Strawberry UI, apply the vendored
[Vercel React best practices](.agents/skills/react-best-practices/SKILL.md).
The upstream snapshot is vercel-labs/agent-skills at
`5a37a6329fbad3666c3207392a6a7c0110e92efb`.
Keep the public components and semantic styling in `packages/ui`.
Run `npm run ui:check`, both Vite builds, and `npm run ui:test` after React changes.
