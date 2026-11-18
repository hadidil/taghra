# TAGHRA Milestone 5 — Grocery experience and UX

Milestone 4 checkpoint `2e15d22` contains its 29 verified implementation, test and report files. Fresh analysis and all 227 baseline tests passed before the checkpoint. Milestone 5 was developed on `milestone-5-grocery-experience`. Existing staged and unstaged account, environment and configuration work was preserved.

## Features and user experience

- **First-time choice.** Home offers **Start shopping manually** or **Prepare a smart grocery cart**. Manual shopping opens the saved cart immediately after saving the choice. The smart path asks about household size, shopping cadence and dietary safety. An expandable section holds the optional budget and city. Unknown answers are valid and saved. A first smart setup with no fixed limit uses estimate mode.
- **Category-first review.** The smart setup carries the shopper into the existing category and product selectors. **Review selected** displays the estimated quantity range and assumptions, pantry evidence, possible restriction matches and dated price evidence for each selected item. The shopper can set exact amounts, select or deselect products, and then approve the additions.
- **Returning shops.** **Prepare my groceries** proposes items saved as regularly bought or seen in at least two distinct confirmed purchases in the last 90 days. **Review a repeat shop** opens a specific confirmed purchase from history. Automatic proposals skip avoided and occasional purchases, items marked as already owned, nominated occasional pantry essentials, household goods and products matching saved restrictions. A fully stocked candidate starts unselected.
- **Quantity and price entry.** The cart and shopping checklist let shoppers tap a quantity to edit it directly. Where a deterministic quantity rule is unavailable, a suitable recorded purchase can supply a starting amount. Other products ask the shopper to enter an amount. Price entry can reuse the shop and unit details from a compatible saved quote. The previous date, price and provenance stay visible, and recording a new observation requires a price entry.
- **Saved drafts.** The review appends approved additions to the current cart. It leaves existing lines, manual quantities, price selections and active trips in place. Product selections are saved while browsing. Only accepted visible selections are consumed, in the same journal write as the additions.
- **Shopping and pantry.** The existing trip flow works offline. Trip review previews each eligible pantry entry and the resulting quantity. The shopper opts in and may exclude individual products. Substituted products stay out of the transfer. An acknowledged finish records the purchase, optional pantry changes and eligible cart cleanup once.
- **Accessibility.** The new flows use labeled Material controls, wrapping layouts, scrollable review content, exact quantity editors and live error text. The quick setup has widget coverage at 200% text scale. The Home entry points and cart quantity controls expose screen-reader labels.

## Exact files changed

| Area | Paths |
| --- | --- |
| Routing | `lib/app/router.dart` |
| Local persistence | `lib/data/profile_persistence.dart`, `lib/data/purchase_completion.dart` |
| Domain and calculations | `lib/domain/cart_item.dart`, `lib/domain/grocery_plan.dart`, `lib/domain/pantry.dart`, `lib/domain/profile.dart` |
| Price entry | `lib/features/budget/price_entry_sheet.dart` |
| Cart | `lib/features/cart/cart_provider.dart`, `lib/features/cart/cart_screen.dart`, `lib/features/cart/quantity_editor.dart` |
| Household and onboarding | `lib/features/profile/profile_providers.dart`, `lib/features/profile/profile_screen.dart`, `lib/features/profile/quick_setup_screen.dart` |
| Shopping and repeat planning | `lib/features/shop/category_grid_screen.dart`, `lib/features/shop/current_selection.dart`, `lib/features/shop/grocery_home_screen.dart`, `lib/features/shop/grocery_plan_providers.dart`, `lib/features/shop/prepare_groceries_screen.dart`, `lib/features/shop/product_selection_screen.dart` |
| Trip and history | `lib/features/shopping/purchase_history_screen.dart`, `lib/features/shopping/shopping_providers.dart`, `lib/features/shopping/trip_line_sheet.dart`, `lib/features/shopping/trip_review_screen.dart` |
| Verification and report | `test/grocery_experience_test.dart`, `test/grocery_experience_widget_test.dart`, `docs/TAGHRA_MILESTONE_5.md` |

The planner is pure Dart and uses existing catalog, quantity, pantry and price rules. Riverpod derives the review from local records. At approval it recomputes time-sensitive evidence and rejects a saved duplicate or a changed basis before writing. The same stock-transfer calculation drives the trip preview and durable confirmation.

## Data migration

- The existing journal and snapshot versions remain in use. Household records gain an optional `grocerySetup` marker. Existing completed profiles and saved activity continue directly to the returning Home. Existing household and budget values remain readable.
- New approved suggestion lines use the `groceryPlan` item source. Existing cart identities, quantities, revision tokens and stored item sources remain valid. The current selection key and hidden-category behavior carry forward.
- Old saved trips, purchases, pantry entries and price observations retain their original quantities and provenance. The trip completion operation keeps its existing stable purchase ID. The per-item pantry selection is part of the approved operation and requires no persisted record format change.

## Automated tests and Android build

| Command | Result |
| --- | --- |
| `flutter analyze --no-pub` | Exit 0. No issues found. |
| `flutter test --no-pub --reporter expanded` | Exit 0. **242 tests passed**, including 15 new tests. |
| `flutter build apk --debug --no-pub` | Exit 0. The final Gradle assemble task took 13.5 seconds. |
| `git diff --check HEAD` | Exit 0. |

The added tests cover both first-time paths, incomplete setup, category and product review, exact quantity editing, missing and historical price evidence, returning suggestions, exclusions, confirmed stock, storage retry, restart recovery, selective pantry transfers and purchase idempotency. The offline widget journey covers review of essentials and budget, entry of an actual payment, purchase confirmation with pantry transfer, restart, and opening a repeat shop from history.

- APK — `build/app/outputs/flutter-apk/app-debug.apk`
- Size and timestamp — 205,948,930 bytes, `2026-11-18T20:42:19.3343723Z`
- APK SHA-256 — `B50DAE83D1E2FDBE3D9265B4725684C4130E779552928A8331B9F55B9C9D7F0B`
- Gradle workaround — `C:/Users/hp/.gradle/init.d/taghra-verified-engine-deb28748.init.gradle`, SHA-256 `134897D7968419DDD43A0D5FD945A63A6D4DBF91477D23BD2B819404AA381188`
- Process-local Gradle HTTP settings — 15-second connection timeout and 60-second socket timeout

## Android emulator journey

Android device validation remains pending. The configured Android 16 emulator returned `hasSufficientDiskSpace` failures after the APK build for the isolated images and for the configured AVD. The system drive had about 1.46 GB available during the final attempts. ADB listed zero attached devices at the final check. The debug APK and offline widget coverage are available for the manual journey below.

## Manual testing walkthrough

1. On a fresh installation, try **Start shopping manually**. Add an item without entering household information. Relaunch and confirm Home offers **Prepare my groceries** without repeating the introduction.
2. On a separate fresh test profile, select **Prepare a smart grocery cart**. Set two people and a weekly cadence. Leave restrictions unknown and budget and city blank. Save, choose one or more categories and select products. Use **Review selected**. Confirm the cart stays empty until approval and the review visibly flags unverified allergen information and unknown prices.
3. Choose an item such as chicken and use **Set amount**. Try an invalid amount, then enter a valid exact quantity. Approve the new entries. Tap a quantity again in the saved cart to verify quick edits. Open **Smart Essentials Check** and approve only the items you want. Review any confirmed pantry stock before applying a deduction.
4. Open Budget and check the status. For a product with a dated compatible quote, open price entry and select **Reuse shop and unit details**. Check the original date and price in the quote and the unfilled new price field.
5. Switch the test device to airplane mode. Start a trip. Record an actual amount paid, adjust the bought quantity if needed and mark the item in the basket. In trip review, opt in to pantry and inspect the per-item quantities. Deselect any stock changes you want to skip, then confirm the purchase.
6. Relaunch while still offline. Check saved cart, pantry and purchase history. Expand the completed purchase and choose **Review a repeat shop**. Confirm it uses the saved purchase and current pantry evidence. Approve only the lines you want in the next cart.

## Remaining limitations

- A grocery review is recalculated when reopened. Unapproved checkbox changes and quantity overrides live in the open review. Product selections from browsing and approved cart state persist.
- Regular purchase evidence is limited to local records. An explicit repeat shop can use one confirmed purchase. The planner applies provisional quantity rules and never treats buying as proof of consumption.
- The local price catalog uses recorded observations. Current retailer availability, travel costs and verified ingredient or cross-contact data remain outside the available evidence.
- The app currently uses English interface text and the existing multilingual product aliases.
