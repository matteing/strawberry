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
| Desktop and window | Desktop, WindowFrame, Pane |
| Window-scoped task | Sheet in the WindowFrame sheet slot |
| Destructive confirmation | Dialog |
| Labeled input | Field, Select, Checkbox |
| Command or group | Button, ActionRow, Toolbar, Menu |
| Switch views or read records | Tabs, ListDetail, Table, EmptyState |
| Space or illustrate a composition | Stack with controls or section spacing, Icon with a registered name, FormPanel |

Components expose named choices. The public signatures omit style objects, class names, arbitrary prop forwarding, and polymorphic element overrides. The workspace check flags raw controls, inline styling, hard-coded CSS colors, and kit-selector overrides in JamOS source. Propose a new variant alongside a real screen that needs it.

## Review a change

1. Open Log on. Tab through both fields and submit with Enter. Try an empty user name and check the associated error.
2. In Mailbox, choose Desk and use the arrow keys on Inbox and Sent. At phone width, check the long message and horizontal overflow.
3. In UI Kit → Controls, switch among Ready, Pending, Disabled, and Validation error. Use Examples to try a long device name.
4. In Keychain, open Revoke key, cancel with Escape, then confirm. Check initial focus, focus return, and the empty state.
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

## Desktop windows

Use `WindowDesktop` for signed-in apps. Register one labeled dock item and one
`WindowFrame` per app. The dock opens, raises, or restores that app. A single square button with a 6 px top-left corner, 2 px on its other corners, and a centered minus at the left hides the
window and preserves its selection, draft, size, and position. Minimizing
the last visible app reveals the desktop. Session entry and modal
confirmations use their own fixed frames.

Center the first dock slot in the usable workspace between the menu and dock.
Measure from the center of the window. Each successive dock slot adds
18 px on both axes, repeating after five slots. Clamp the whole frame to the
workspace on small screens. Raising a window changes its stacking order.
Inactive windows use 72% opacity across the entire frame, a plain muted title bar, and a flat border. Honor reduced transparency and forced colors with an opaque frame. The active
title bar centers its title within the draggable area. Leave 4 px before the square and 4 px between the square and the rules. Extend the rules to the right inset without reserving a second control slot.

| Frame | Opening width | Minimum resize width | Manual resize ratio (width / height) |
| --- | ---: | ---: | ---: |
| Compact form | 360 px | 320 px | 4:3 |
| Application | 576 px | 420 px | 4:3 |
| Wide inspector | 720 px | 560 px | 3:2 |

Use the same frame ratio at opening and throughout resizing. Dragging changes only position. Scroll long content within the frame. Dragging the lower-right grip sizes the outer
frame at the profile’s ratio and fixes its upper-left corner. Preserve that
size when content changes. Available desktop space takes precedence over the
minimum width. Keep the menu, dock, title bar, and grip reachable. Focus the
title or grip and press an arrow to move or resize. Shift multiplies the step
from 8 to 32 px.

## Choosing a window layout

Use one column when the person can read or complete the view in order.
Compose `WindowFrame → Pane → Stack`. For sibling views, insert one `Tabs`
between the frame and its content. The folder strip spans the whole window,
including both columns when the selected view is split. Keep tab labels stable.
Arrow keys move between tabs, and Home and End choose the first and last.
Use the trailing command slot for one collection action such as New key.

Use two columns when the person needs to see the result while choosing or
adjusting its source. Put the source on the left and the result on the right.
Both panes meet the frame edges. Put padding inside text or control groups.
Use the wide profile for inspectors (720 × 480 initially). Its source column
uses 30% of the width with a 12 rem minimum. At 520 px of window width or
less, stack the source above the result. Across two columns each pane scrolls
independently; in the stacked layout the window body scrolls under the tabs.

| Gallery view | Composition | Interaction |
| --- | --- | --- |
| Notebook | Tabs → Pane → Stack | Read one note in order. |
| Devices | Tabs → ListDetail | Select one device on the left to inspect its properties on the right. |
| Commutes | Tabs → SplitView with controls and PreviewCard | Change departure or arrival settings once to update both sample trips in place. |
| Postcard | Tabs → SplitView with controls and CoverImage | Choose the crop focus and resize the window to preview the image edge to edge. |

`ListDetail` supplies selection and list rows. For settings, pass labeled
controls inside `Pane` and `Stack` to the `sidebar` of `SplitView`. Use a
`PreviewCard` for each independently recognizable result, with its name as
the heading. Use a plain detail pane for a single record. A cover image goes
directly in the result column. It preserves its intrinsic proportions, crops
to fill the available pane, and accepts a left, center, or right focal point.
Use cover cropping for art and photos where losing an edge is acceptable.

```tsx
<Tabs label="Transit views" options={views} value={view} onChange={setView}>
  <SplitView sidebar={<Pane><DepartureControls /></Pane>}>
    <Pane>
      <Stack>
        {trips.map(trip => (
          <PreviewCard key={trip.id} title={trip.name}>
            <ArrivalTimes trip={trip} />
          </PreviewCard>
        ))}
      </Stack>
    </Pane>
  </SplitView>
</Tabs>
```

Open **UI Kit → Guidelines → Open layout samples** in the Vite gallery,
or append `?study=layouts` to its URL.

## Collection inspectors

Choose the wide frame for a collection of named objects with several
properties. Put mutually exclusive, stable filters in one row of `Tabs`
directly beneath the title bar and above `ListDetail`. Let the tab strip and split view meet the frame edges. The enclosing pane owns the content inset (24 px normally, 16 px on narrow screens). EmptyState supplies text only, so empty, loading, and populated text align to the same content edge. Keep one selected row, with its name and a short identifying
detail on the left. Use `Properties` for aligned label/value pairs on the
right. At 520 px of available window width or less, stack list and detail.
Stretch both columns to the lower edge of the window and scroll long columns independently. In a stacked layout, scroll the panes together beneath the filter strip. Place actions with the object they affect.

Keychain opens on Active. Use Revoked for historical keys and preserve access
to their details. After a confirmed revocation, select that same device under
Revoked. Give empty filters one short sentence and keep New key available.


Use folder tabs for sibling views. All tabs share a 30 px minimum height and 4 px upper corners. Keep their dimensions fixed across selection. Use shaded paper for inactive tabs and an open lower edge for the selected tab. Reserve pink for selection in the list. Keep the collection command in its own
raised button at the trailing edge.

Keep the primary collection command visible while the records scroll. In Keychain,
place New key at the trailing end of the pinned filter strip. Keep Revoke with
the selected key’s details. Reserve the concluding action row for commands that
finish a task, such as Create and Cancel. This applies Apple’s toolbar guidance
and the Windows distinction between commands and dialog commit buttons.
[Apple HIG on toolbars](https://developer.apple.com/design/human-interface-guidelines/toolbars)
and [Windows desktop dialog guidance](https://learn.microsoft.com/en-us/windows/win32/uxguide/win-dialog-box).

## Sheets

Use a `Sheet` for a short task owned by one window, such as creating a key.
Give the sheet a concise task title. Pass it to the window’s single `sheet`
slot and keep the inspector in the window body. The kit attaches the sheet
under the title bar and lets long sheet content scroll within the window.
The owner’s body stays visible and inert. Other windows and the dock stay
usable. Minimizing and restoring the owner preserves the draft.

```tsx
<WindowFrame
  title="Keychain"
  size="wide"
  sheet={creating ? (
    <Sheet title="New device key" onCancel={cancel}>
      <KeyForm onCancel={cancel} onSubmit={issueKey} />
    </Sheet>
  ) : null}
>
  <DeviceInspector />
</WindowFrame>
```

The app owns visibility, form state, and actions. Use a labeled Cancel button
and pass the same handler to `onCancel` for Escape. While a request must
finish, disable Cancel and omit the handler. For a one-time result, show it
in the sheet with a Done button so the user chooses when to dismiss it.

Opening the sheet focuses its first enabled field or button, falling back to
the sheet itself. Keep the invoking control mounted so dismissing the sheet
can return focus to it. Use `Dialog` for destructive confirmations that need
the desktop’s full attention.

## Wizard windows

Use a wizard when an earlier choice determines later settings or when the user
needs to review several grants together. Keep short, independent forms on one
sheet. The gallery’s Keychain prototype has device, app access, optional
connections, and review steps. A Mailbox-only key skips connections. Muni read access requires one or more owned commutes: use independent checkboxes. Minecraft read or write access binds one server; directory-only access skips the binding. Present each grantable scope independently and show the exact grants and selected resources at review.

Every wizard launcher carries the kit’s magic wand immediately before its
verb label. Use `<Button opens="wizard">` or set `opens: "wizard"` on a tab
strip command. Reserve the wand for launching a guided flow.

Register the wizard as a separate task in `WindowDesktop`. The `Wizard` primitive supplies its own wide window frame. Give the open wizard one dock entry; relaunching restores its draft. Give steps stable IDs, a short title, content,
and a validity flag where needed. Keep one draft in the owner across steps.
Show named stages in a rail (across the top on narrow windows), with aligned square number markers, a filled marker on the current stage and checks on completed stages. Preserve answers on Back. Keep the frame height and footer fixed across stages; scroll the page content independently. Next validates and advances.
Use compact, label-sized navigation buttons. Frame the wide stage rail with a static strawberry runner along its outer edge and an illustrated fruiting branch below the labels. Keep the compact stage strip clear of artwork. The final button names the operation and performs it only after review.
Cancel and Escape discard the draft. Show a one-time result in the same window.
