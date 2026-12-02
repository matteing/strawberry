# JamOS human interface guidelines

JamOS is Strawberry’s compact desktop for accounts, devices, and messages. Open the gallery with `mise run ui:install` and `mise run ui:gallery`. Its three specimens are working React compositions with sample data. Use them to review a change at desktop size, at 320 px, and with the keyboard. [Approved visual reference](https://strawberry-jamos-design-room.matteing.chatgpt.site)

## Develop the kit live

From the repository root, run `mise run ui:install` once and `mise run ui:gallery`. Open the local URL printed by Vite. Edit a component under `packages/ui/src/` or its shared theme while its specimen is open. React Fast Refresh preserves compatible component state, including the selected Mailbox message. Run `mise run ui:build` to write the static gallery to `apps/client/gallery/dist/`.

## A window has one job

![Welcome to JamOS with aligned fields and one trailing Log on button](images/logon.png)

`WindowFrame` supplies the accessible window name and ruled title bar. Choose `compact` for a short form or the default application size for a working view. Place the transparent illustration in `FormPanel`. Supply one instruction, the fields, and a submit action. Enter submits the form. A field owns its label, focus indication, and associated error message. Put a correction next to the field that needs it.

Keep the initial desktop still. A window appears immediately. Use the title once. Write supporting text when it explains an action, consequence, or next step. Omit decorative captions, idle footers, and repeated branding.

## Reading and navigation

![Mailbox with its Desk message selected in the list and open in the reading pane](images/mailbox.png)

`Tabs` selects a view. Tab enters the selected tab, Left and Right cycle through the views, and Home and End select the first and last. The app supplies stable values and owns the selection. `ListDetail` takes stable row IDs, titles, and previews. The reading pane uses the same data selection as the list. A selected row has a blush fill and an inked leading edge. On a phone, the list stacks above the reading pane.

Use `Toolbar` for a labeled group of related controls. Each control takes its normal place in the tab order. `Menu` is a disclosure of secondary commands: open with Enter or Space, Tab through its commands, and close with Escape. Use `EmptyState` for a short factual message when a collection is empty.

## Confirmation and actions

![Revoke Desk display dialog with its consequence, Cancel, and Revoke key actions](images/revoke.png)

Open `Dialog` when a destructive action needs confirmation. Name the affected item in the title, state the consequence in a sentence, and name the operation on the button. Cancel comes first and receives initial focus. The native modal contains keyboard focus. Escape cancels and returns focus to the opener. If confirmation removes the opener, the app places focus on the resulting status or next useful control.

`Button` has three appearances. **Standard** performs an ordinary command. **Default** outlines the main action in a form. **Destructive** uses jam for a confirmed destructive action. Use a verb for the label. For a pending action, set `pending` and change the label to the ongoing verb, such as “Saving…”. The button becomes busy and prevents repeat activation. Reserve `disabled` for unavailable actions.

## Type and surfaces

| Element | Rule |
| --- | --- |
| Titles | 12 px Chicago or Krungthep with system fallbacks. Use system lettering for short window titles and the desktop name. |
| Controls and reading | Bundled IBM Plex Sans Condensed, 13 px for controls and 15 px for messages at default browser settings. Use natural wrapping and browser zoom. |
| Palette | Paper `#FFF5E6`, blush `#F2CFD2`, ink `#30232E`, jam `#A52E4B`, leaf `#496747`. Keep the icon artwork on its native pixel grid. |
| Texture | Desktop grain and faint scanlines, lighter paper grain on window surfaces, smooth fields and reading panes. |
| Corners | 6 px windows, 5 px launcher, 4 px buttons, 3 px fields. Stack list rows edge to edge. |
| Depth | Thin ink outlines and inset button bevels. The existing compact launcher shadow lifts the group. |
| Spacing | 4 px label-to-control, 8 px between compact controls, 16 px between form sections, 24 px around app content. Use 12 px for list insets and phone form padding. |
| Focus | Keep the focus ring visible. Use a second cue alongside color for selection or errors. Touch controls get a larger target. |

## Public API

Import from `@strawberry/ui`. Import `@strawberry/ui/theme.css` once at the desktop entry. The theme lives under `Desktop`, which supplies the workspace, app launcher, and clock. Application code controls values, validation, navigation, and operations. The kit controls markup, focus behavior, typography, icons, spacing, and surfaces.

```tsx
<WindowFrame title="Welcome to JamOS" size="compact">
  <FormPanel
    illustration="keyring"
    instruction="Enter your user name to log on."
    onSubmit={logOn}
    action={<Button type="submit" kind="default">Log on</Button>}
  >
    <Field label="User name" value={name} onChange={setName} />
    <Field label="Password" type="password" value={password} onChange={setPassword} />
  </FormPanel>
</WindowFrame>
```

| Need | Use |
| --- | --- |
| Window or modal | Desktop, WindowFrame, Pane, Dialog |
| Labeled input | Field, Select, Checkbox |
| Command or group | Button, ActionRow, Toolbar, Menu |
| Switch views or read records | Tabs, ListDetail, Table, EmptyState |
| Space or illustrate a composition | Stack with controls or section spacing, Icon with a registered name, FormPanel |

Components expose named choices. The public signatures omit style objects, class names, arbitrary prop forwarding, and polymorphic element overrides. The workspace check flags raw controls, inline styling, hard-coded CSS colors, and kit-selector overrides in JamOS source. Propose a new variant alongside a real screen that needs it.

## Review a change

1. Open Log on. Tab through both fields and submit with Enter. Try an empty user name and check the associated error.
2. In Mailbox, choose Desk and use the arrow keys on Inbox and Sent. At phone width, check the long message and horizontal overflow.
3. In UI Kit → Controls, switch among Ready, Pending, Disabled, and Validation error. Use Examples to try a long device name.
4. In API Keys, open Revoke key, cancel with Escape, then confirm. Check initial focus, focus return, and the empty state.
5. Run `mise run ui:check`, `mise run ui:build`, and `mise run ui:test`. Install the test browser once with `npx playwright install chromium`. CI uploads the built gallery with the release artifacts.

### Editing the React implementation

The gallery keeps one specimen per file. The connected desktop reads navigation
from the URL. Its session module owns authentication and expiry. Mailbox lists
and message details load independently, with an SWR cache scoped to the signed-in
window. The displayed inbox detail owns the read receipt.

Define palette, spacing, and corner tokens in the kit’s Tailwind theme. Apply
them inside semantic component styles. Screens consume named kit controls and
variants. Direct styling in a screen is an ESLint error. The gallery and desktop
both run the same Tailwind Vite plugin and preserve the native control styles.

Run `npm run ui:check` for type-aware ESLint, strict TypeScript, and the kit
boundary test. Run `npm run ui:test` for keyboard navigation, small-screen
layout, session navigation, and read-receipt behavior.
