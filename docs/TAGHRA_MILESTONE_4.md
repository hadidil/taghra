# TAGHRA Milestone 4 — Price intelligence and budget optimization

Milestone 3 checkpoint `9ac375d` contains the 38 verified household, pantry, essentials, test and report files. Fresh baseline analysis and all 207 baseline tests passed before the checkpoint. Milestone 4 was developed on `milestone-4-budget-intelligence`. The existing account route and other unrelated staged, unstaged and untracked work were preserved. The checkpoint and branch are local.

## Features implemented

- The **Grocery budget** screen displays budget mode, budget city, evidence coverage, the current cart plan, an observed range where supported, and per-item price provenance. It links to the cart and lets users record prices for catalog products and variants outside the cart.
- **Fixed MAD budget**, **Minimize spending** and **Estimate required budget** are available under budget settings. The fixed limit is retained when switching modes. In minimize mode the cart stays as selected while lower-cost choices are available for review.
- Price entry captures the exact product or variant, quantity unit, purchase basis, city, optional store and shop type, and the date observed. The form gives the shopper a separate checkbox for using the observation city in Budget. It starts checked when the budget city is blank. User-entered prices are labeled separately from verified retailer, receipt or admin records.
- Suggested adjustments include a smaller optional quantity, a cheaper recorded pack or offer, a supported alternative, a higher fixed limit and keeping current choices. Reviews show the cart and evidence before and after. Approving an adjustment rechecks dated evidence and current state. Essential entries and manually set quantities are protected during optimization.
- Home links to saved cart, pantry, active trip, confirmed purchases, household profile and Budget. Pantry and purchase history show real record counts.
- The Budget screen shows the planned cost captured at trip start next to recorded actual costs. Partial payment data is shown as a subtotal. Trips with no recorded payment have an unknown actual cost.

## Architecture and files changed

| Layer | Paths |
| --- | --- |
| Navigation and Home | `lib/app/router.dart`, `lib/features/shop/grocery_home_screen.dart` |
| Integer arithmetic and domain | `lib/core/money.dart`, `lib/domain/budget.dart`, `lib/domain/budget_mode.dart`, `lib/domain/budget_proposal.dart`, `lib/domain/cart_item.dart`, `lib/domain/pack_price.dart`, `lib/domain/price_observation.dart`, `lib/domain/profile.dart`, `lib/domain/shopping.dart` |
| Journal-backed codecs | `lib/data/persistence.dart`, `lib/data/profile_persistence.dart`, `lib/data/shopping_persistence.dart` |
| Budget and price entry | `lib/features/budget/budget_providers.dart`, `lib/features/budget/budget_screen.dart`, `lib/features/budget/price_entry_sheet.dart`, `lib/features/budget/price_evidence.dart` |
| Cart and profile | `lib/features/cart/cart_provider.dart`, `lib/features/cart/cart_screen.dart`, `lib/features/profile/profile_screen.dart` |
| Shopping | `lib/features/shopping/purchase_history_screen.dart`, `lib/features/shopping/shopping_providers.dart`, `lib/features/shopping/shopping_screen.dart`, `lib/features/shopping/trip_review_screen.dart` |
| Verification and report | `test/budget_intelligence_test.dart`, `test/budget_intelligence_widget_test.dart`, `test/manual_shopping_test.dart`, `docs/TAGHRA_MILESTONE_4.md` |

Budget selection, pricing, range calculation and proposals are pure Dart. Riverpod supplies cart, catalog, household, price and preference records. The existing clock refresh updates displayed evidence while screens are mounted. Approval recomputes the proposal with the current clock and rejects a changed review. The save coordinator publishes approved cart and budget changes after an acknowledged write. Approval retry retains the original approved write.

## Price and budget calculation rules

| Rule | Behavior |
| --- | --- |
| Exact offer matching | The quote must be for the same catalog identity and compatible unit dimension. A sealed variant is priced in pack count. Its contents may remain unknown. A generic item sold in indivisible lots needs an explicit lot size in a compatible unit. |
| Loose goods | Multiply price centimes by the desired base quantity, divide by the quoted base quantity, then round half up to a centime. |
| Whole packs | Round the requested amount up to a whole number of sale packs, then multiply by the recorded pack price. A 100 g request against a 70 g pack priced at 3.50 MAD would cost 7.00 MAD for 140 g. This example is synthetic. The cart displays the purchase amount and requires explicit approval before applying it. |
| Date and provenance | Current reliable offers require an exact match in the selected city, a known sale basis, a named store, acceptable confidence and either local user confirmation or suitable verified provenance. The observation must be no later than now and at most 14 days old. A user-entered record never displays retailer verification. |
| Evidence selection | Use the latest reliable observation per normalized city, store and sale basis or lot size. Rank the surviving offers by confidence, matching recorded shop-type preference and date. A user-approved selection pins its exact quote. Expired or superseded selections require review or clearing the pin. |
| Known, estimated and unknown | Show current reliable line costs in the known subtotal. Show usable, unverified estimates separately. Stale quotes can be read as historical evidence. Missing, stale, mismatched or unquantifiable evidence contributes no current cost. Amounts that exceed representable totals are flagged. |
| Fixed-budget feasibility | With full coverage, a cart fits if the upper observed cost is within the limit. It is above budget if the lowest evidenced cost exceeds the limit. If the range crosses the limit, fit depends on the selected offers. With incomplete coverage, a known lower subtotal can establish over-budget status. An under-budget result requires complete coverage. |
| Plans and purchases | The selected evidence-backed cart total is snapshotted when a trip starts and has full coverage. A completed trip carries that original plan. Actual costs come from the confirmed purchase's entered payments. In-progress amounts remain identified as entries for an active trip. |
| Safety and alternatives | Quantity changes skip manually edited items. Essential items stay out of proposed edits. Variants require recorded contents, a current quote and resolved restriction answers with none reported. The small pasta, rice and couscous comparison set also requires a positive saved buying preference. Its quotes compare the same requested purchase quantity. |

## Migration behavior

- Existing local v1 keys and v2 journal snapshots are used. Legacy profiles default to fixed mode and keep their saved MAD limit. Legacy prices keep their original date, unit dimension, store, city, source and verification. Confidence is inferred from the stored provenance when absent.
- An older price with unknown sale basis stays available for review. It contributes no computed cost. Prices with a missing display unit use the stored compatible base quantity for display. Older rows without an observation ID use a deterministic key derived from their stored evidence.
- The optional selected-quote key sits on the existing cart record. Cart revisions continue to protect subsequent edits during trip cleanup. Existing cart quantities and pack metadata survive restart.
- Old trips and purchases retain their original budget and payments. Their planned cost is unknown. New mode and planned-cost fields are optional. The previous snapshot and journal recovery protocol remains in use for approvals.
- The app reports unreadable records and conflicting saved quote IDs through existing storage recovery. Their original bytes are retained.

## Test and build results

| Command | Result |
| --- | --- |
| `flutter analyze --no-pub` | Exit 0. No issues found. |
| `flutter test --no-pub --reporter expanded` | Exit 0. All **227 tests passed**, including 20 new unit, provider, persistence and widget tests. |
| `flutter build apk --debug --no-pub` | Exit 0. Gradle reported 14.5 seconds for the final assemble task. |
| `git diff --check HEAD` | Exit 0. |

The tests cover proportional and whole-pack arithmetic, unit and variant checks, dated local offer selection, unknown and stale evidence, all modes and cap feasibility, proposal preview and approval, manual edits, offline entry, journal retry and restart, planned vs actual costs, and navigation between Home, Budget and Cart.

- APK — `build/app/outputs/flutter-apk/app-debug.apk`
- Size and timestamp — 205,903,538 bytes, `2026-11-18T19:39:01.5545882Z`
- APK SHA-256 — `6723189BAFDC8C55A57B3EB1B511E08B6FC6BC1A744601BED7449AB7E8171F23`
- Existing Gradle workaround — `C:/Users/hp/.gradle/init.d/taghra-verified-engine-deb28748.init.gradle`, SHA-256 `134897D7968419DDD43A0D5FD945A63A6D4DBF91477D23BD2B819404AA381188`
- Process-local Gradle HTTP settings — 15-second connection timeout and 60-second socket timeout

## Manual testing walkthrough

1. Open **Grocery budget** from Home. Open the budget settings, choose **Fixed MAD budget**, and save a limit and shopping city. Add groceries from the catalog. Confirm that the status stays pending while any current costs are unknown.
2. Record a dated loose quote with the exact product, city and store. Try a quote dated more than 14 days ago, or a quote from another city. Compare the line's evidence details with the total. Confirm that a named user-entered quote shows its user provenance.
3. With a disposable test cart, request 100 g of tomato paste. Enter a synthetic indivisible quote of 3.50 MAD for 70 g. The cart should show 7.00 MAD for the purchasable 140 g. Review the quantity action and confirm the cart still holds 100 g until you apply it.
4. Switch to **Minimize spending**. Mark an untouched quantity optional and record comparable local offers. Open a suggested adjustment and compare the before and after quantity, quote and total. Cancel to keep the cart, then try approving a proposal. Manually edit another item and verify that no automatic quantity change occurs.
5. Start a trip with all items priced. Enter actual payments for some items and finish the trip. Reopen Budget and verify that the planned total is separate from the actual total or subtotal. Restart in airplane mode and confirm the settings, recorded quotes, approved choices and trip history are available.
6. Switch to **Estimate required budget**. Confirm that Budget shows the evidence and its coverage without comparing it to the retained fixed cap.

## Remaining limitations

- Price intelligence uses locally stored observations. Retailer labels reflect the provenance on a stored verified record. Current availability needs to be checked with the shop.
- The observed range combines independent local offers across stores. Travel and delivery costs are outside the comparison.
- The planner evaluates individual, evidence-backed adjustments. The best combined basket across stores remains unknown.
- Related variants and a limited set of staple comparisons have explicit support. Product and cross-contact information remains unverified.
- Android validation covers analysis, automated tests and a debug APK. Physical-device and iOS validation remain outstanding.
