# Taghra design system

Milestone 6.5 · Final visual refinement for review. The [approved pastel reference](taghra-pastel-reference.png) sets the visual direction. The implementation guide supplies the accessibility and grocery rules. See the [refined preview](taghra-design-preview.html), [UX implementation plan](TAGHRA_UX_IMPLEMENTATION_PLAN.md), and [asset inventory](TAGHRA_ASSET_INVENTORY.md).

## Visual direction

Bring forward the reference’s warm cream, soft greens, rounded cards, compact checklist, and quiet typography. Give Home a full-width sage preparation card with a single circular affordance, a balanced row of small secondary actions, and a separate soft-peach resumption card when relevant. Use butter yellow for planning review or attention and peach for secondary emphasis. Layer warm near-white surfaces, warm-toned shadows, and small color accents around the actions. Reserve the sage-to-green gradient for featured Home and Expenses cards, with subtle cream shading on the page. Avoid placing functional text over photographs. Welcome uses a single softly framed real photo, and grocery rows remain typographic.

The reference’s French labels inform layout and hierarchy. The prototype includes representative English, French, and Arabic layout modes. Current Flutter screens are English. Product-name aliases and UI translation are distinct capabilities. Production localization and native-speaker review are pending.

## Color and roles

Define both schemes explicitly with Material 3 `ColorScheme` and add a `ThemeExtension` for semantic surface/ink pairs, spacing, and shadows. Start with [the existing theme](../../lib/app/theme.dart). Bind tokens to component themes so screens can use roles consistently. Honor system brightness through `ThemeMode.system`. Preserve semantic meaning in dark mode by tuning each surface and foreground as a pair.

| Token | Light | Dark | Application |
| --- | --- | --- | --- |
| `canvas` | `#FFF9F2` | `#1D251F` | Main warm cream or green-charcoal canvas |
| `surface` | `#FFFDFA` | `#252F27` | Cards, sheets, inputs, action bar |
| `surfaceSubtle` | `#F7EFE4` | `#2C382F` | Grouping and low-emphasis fills |
| `text` | `#222923` | `#F4F1E9` | Primary neutral text and icons |
| `textMuted` | `#4B574C` | `#BDC9BD` | Descriptions, quantities, dates |
| `outlineSubtle` | `#E4D9C8` | `#465347` | Decorative dividers and passive cards |
| `outlineInteractive` | `#796F61` | `#AA9D8D` | Input, checkbox and other required boundaries |
| `primary` / `onPrimary` | `#3B5834` / `#FFFFFF` | `#C3DEAD` / `#1E2D20` | Filled actions, checked states |
| `sage` / `onSage` | `#D6E6D1` / `#3B5834` | `#344635` / `#E4EDD9` | Selected nav pill, brand surface |
| `mint` / `onMint` | `#DCEBE1` / `#3C6454` | `#263F35` / `#C1E7D3` | Confirmed, optionally fresh pantry |
| `butter` / `onButter` | `#FFF2C7` / `#674600` | `#493A21` / `#FFE4A1` | Missing/stale evidence, pending checks |
| `peach` / `onPeach` | `#FFD6C8` / `#774632` | `#502F26` / `#FFD1BB` | Optional emphasis, never required for meaning |
| `danger` / `onDanger` | `#FCE8E5` / `#8C302C` | `#512E2B` / `#FFD1CC` | Restriction match, blocked/error state |
| `focus` | `#215943` | `#B9E7CE` | 2 dp visible focus ring with 2 dp separation |
| `featureWash` → `featureEnd` | `#EDF2D9` → `#BDD7B7` | `#394938` → `#355041` | Home preparation and Expenses overview cards, with the corresponding ink pair |
| `chartFill` / `chartStroke` | `#F6E6A6` / `#3B5834` | `#7B6740` / `#C3DEAD` | Decorative area under the weekly series and visible data line |

Use deep text on the light feature gradient and light text on its dark equivalent. The preview’s dominant filled action uses the existing high-contrast primary pair. Neutral “Unknown” uses the subdued outline and a text label. Keep `None reported`, `Unknown`, `Possible match`, and `Unverified label` distinct. Put scope in status text such as “Confirmed pantry stock” or “Recorded payment,” where color alone could suggest a broader claim.

Calculated solid-color contrast, rounded to two decimals. Recheck it for hover, focus, disabled labels where relevant, opacity, and any overlay in rendered Flutter.

| Foreground on background | Light | Dark |
| --- | ---: | ---: |
| Text on canvas | 14.25 | 13.92 |
| Muted text on surface | 7.48 | 8.09 |
| On-primary on primary | 7.98 | 9.90 |
| Sage / mint semantic pairs | 6.12 / 5.41 | 8.40 / 8.48 |
| Butter / peach semantic pairs | 7.66 / 5.80 | 8.83 / 8.50 |
| Danger pair | 6.92 | 8.59 |
| Interactive outline on surface | 4.86 | 5.23 |
| Text / muted text on feature end | 9.63 / 4.90 | 7.83 / 5.16 |
| Chart line on solid chart fill | 6.38 | 3.73 |

Aim for WCAG AA as a design baseline. Use at least 4.5:1 for normal text, 3:1 for large text and required non-text indicators, and test the actual adjacency and states. Treat the subtle outline as decoration only. [W3C text contrast](https://www.w3.org/WAI/WCAG22/Understanding/contrast-minimum.html) · [W3C non-text contrast](https://www.w3.org/WAI/WCAG22/Understanding/non-text-contrast.html)

## Typography

Use Nunito Sans for Latin UI and a bundled Noto Sans Arabic fallback once assets are approved. Use the platform system family before the font phase or if the approved font is unavailable. Set tabular figures for quantities and prices where the face supports them. Localize currency placement, decimal separators, dates, plurals, and number shaping. Preserve exact units and keep the numeric value and unit together when possible. Use regular or semibold weights for Arabic and verify line metrics with real strings.

| Role | Size / line height (sp) | Weight | Use |
| --- | --- | ---: | --- |
| Display | 32 / 38 | 800 | Welcome wordmark, rare summary |
| Screen title | 26 / 32 | 700 | Home, My List, Expenses, Profile |
| Section title | 20 / 26 | 700 | Group headings and sheet titles |
| Card title | 17 / 23 | 700 | Primary feature cards |
| Body | 16 / 24 | 400 | Form label, guidance, readable details |
| Compact row | 15 / 21 | 600 | Product name or checklist |
| Label / action | 14 / 20 | 700 | Button, chip, count and tab label |
| Supporting | 13 / 18 | 500 | Evidence date or source, never the sole safety text |

Keep visual and semantic reading order aligned. In Flutter, use `TextTheme`, `TextScaler`, directional alignment/margins, and localized strings when that layer is introduced. Keep safety, validation, and consent text at body size. Avoid truncating a price state, warning, or significant purchase detail. [Flutter TextScaler](https://api.flutter.dev/flutter/painting/TextScaler-class.html)

### French and Arabic readiness

| Role | English | French draft | Arabic draft |
| --- | --- | --- | --- |
| Navigation | Home · My List · Expenses · Profile | Accueil · Ma liste · Dépenses · Profil | الرئيسية · قائمتي · المصاريف · حسابي |
| Primary preparation | Prepare my groceries | Préparer mes courses | حضّر مشترياتي |
| Pending price coverage | Budget check pending | Budget à vérifier | الميزانية قيد التحقق |
| Purchase action | Confirm purchases | Confirmer les achats | تأكيد المشتريات |

Plan localized message IDs, plurals, semantic labels, and locale-aware MAD, decimal, date, and unit formatting. Use `fr-MA` and `ar-MA` for the preview review. Use `EdgeInsetsDirectional`, `AlignmentDirectional`, start/end layout, and platform `Directionality` in Flutter. Mirror navigation and back/forward arrows in Arabic. Keep non-directional Lucide glyphs unchanged. In bidirectional copy, isolate a value plus its currency or unit. The weekly chart retains a left-to-right time axis in the prototype, with dated points and also a localized table in reading order. Confirm the chronology convention with Moroccan Arabic users during production validation. Allow two lines or stacked actions if French labels expand, and give Arabic shaping and diacritics adequate line height.

## Layout and dimensions

| Token | Value |
| --- | --- |
| Spacing steps | 4, 8, 12, 16, 20, 24, 32, 40, 48 dp |
| Screen inset | 16 dp at 320–359 dp width, 20 dp at 360–599 dp, 24–32 dp at 600 dp and above |
| Content grid | 4 columns compact, 8 medium, 12 expanded. Gap 12 dp compact, 16 dp medium/expanded |
| Content width | 640 dp for forms and checklist. Home and Expenses may use a two-column layout from 900 dp with an overall 1120 dp max |
| Corners | 8 dp inset status, 12 dp input/row, 16 dp standard card, 24 dp feature card, 28 dp sheet top, 999 dp selection pill |
| Touch targets | At least 48 × 48 dp. Checklist row at least 56 dp, with independent accessible targets for checking and editing |
| Elevated card | Standard cards stay nearly flat. Featured cards and quick actions may use a warm neutral shadow up to 8% alpha, blur 8–16, offset (0, 2–4) in light mode. Dark mode uses a subtle boundary |
| Surface elevation | 0 normal cards, 1 sticky controls if needed, 3 modal surface with a 32% light / 52% dark scrim |
| Main action | Height at least 52 dp, horizontal padding 16–20 dp, 16 dp radius. Wrap or stack controls when text grows |

Below 600 dp, use one vertical reading column and bottom navigation. At 600–899 dp, use a rail where keyboard/focus order remains intuitive and center the active surface. At 900 dp and up, use a rail plus optional details pane for Expenses, Profile, and list details. Full-height shopping and onboarding flows can use a centered column without a rail. Honor safe areas, keyboard insets, split screens, and landscape. At 200% text scale, prioritize wrapping, normal reading order and scroll-reachable actions over densifying content.

## Component contracts

| Component | Visual and UX contract | Flutter implementation target |
| --- | --- | --- |
| Filled / outlined / text button | One filled action per decision surface. Secondary outline or text depending on risk and frequency. Pressed state adds a restrained state layer. Pending action keeps its label and supplies an accessible progress label | `FilledButton`, `OutlinedButton`, `TextButton` with themed states |
| Icon action | Standard 20 dp glyph, 24 dp nav, 16 dp inline where accompanied by text. 48 dp target, tooltip and spoken verb for icon-only actions. The back and direction-dependent chevrons mirror in RTL | `IconButton`, static icon mapping, `Tooltip`, `Semantics` |
| Inputs and quantity editor | Persistent label outside typing area, unit/pack visible, explicit keyboard Done and inline error. Keep previous valid quantity on cancel. Currency/quantity keyboard understands local decimal input. User can edit whole amount with one tap | `TextFormField`, `InputDecorationTheme`, existing `quantity_editor.dart` and unit validators |
| Category tile / list row | 16 dp default card radius and 0 elevation. Category gets a name and optional image or icon. Product name and precise quantity come before status and actions. Move secondary detail to a sheet or expansion | Existing grouped `ListView`/slivers, `ListTile`, `ExpansionTile` where appropriate |
| Evidence/status label | Text with optional icon. “Estimate,” “Recorded payment,” “Price missing,” “Stale,” and “Unknown pack size” each map to an existing data state. Tooltip or details reveal date/place/source/unit and limitations | Existing price formatter/provenance helpers and themed chips. Selected filters expose selected semantics |
| Bottom sheet | 28 dp upper corners, readable title, optional drag handle, scrollable body, fixed footer where it fits. Use full height for keyboard-heavy forms or large text, max 560 dp wide as a centered surface. Restore focus to opener on dismissal | `showModalBottomSheet`, `SafeArea`, keyboard insets and focus handling |
| Confirmation | State object, quantity/financial effect, and destination. Use verb labels such as “Apply 2 adjustments” or “Confirm purchases.” Disable repeat submission while save is pending. Cancel restores prior state | Native dialog/sheet with existing review and save methods |
| Navigation / action footer | Four labeled destinations and shape plus ink for selected state. Footer holds one next action and an optional concise summary. On narrow or large-text layouts use a stacked footer. Let it scroll into view if the keyboard or text consumes the viewport | `NavigationBar`, `NavigationRail`, existing indexed shell, focusable headings |
| Spending overview | Recorded-period summary, weekly area/line series, and category ring may appear when their inputs reconcile. Direct labels show values and status. Keep an accessible weekly table and textual category amounts alongside the graphics. Status and values remain legible without color. Retain a labeled recorded subtotal if payment coverage is incomplete | Display-only views of existing purchase data with documented aggregation, no duplicate money calculation |

## Feedback, motion, and accessibility

- **Loading.** Local data can render as soon as its workspace opens. Use a brief section skeleton or labeled progress for cloud Account loads and a distinct “Opening workspace” gate on account changes. Preserve a stable layout. Pending writes show “Saving…” without reporting success early.
- **Empty.** Name the missing record and provide one relevant action. Examples include “Your list is empty” with “Add items,” and “No price evidence yet” with “Record a price.” Keep unknown pantry stock visible as unknown.
- **Error.** Show form errors beside the field, cloud errors inside Account, and a persistent, accessible recovery banner for journal failures. Preserve form input where supported, retry the same authorized operation, and confirm publication only on acknowledgement. Use incidental snackbars for feedback such as direct list removal with Undo.
- **Motion.** Use 120–160 ms for press/selection feedback, 180–220 ms for expansion and sheets. Respect `MediaQuery.disableAnimationsOf` and platform motion preferences. Remove decorative parallax or looping effects. Keep focus and reading position stable after updates.
- **Semantics.** Use TalkBack/VoiceOver-friendly labels for item actions, selected tabs, partial progress and status. Avoid duplicate readings for glyph plus label. Announce save errors and relevant progress once. Every swipe, drag or overflow action has a discoverable labeled alternative. For 320 dp and 200% text, test dialogs, sheets, navigation, Arabic shaping, RTL order, and focus return.
- **Media.** Decorative photos are excluded from the semantic tree if nearby text supplies the meaning. Functional photos carry a short alternative name. Every image has a footprint-preserving fallback. Preserve scanability by avoiding thumbnails on dense shopping rows.
