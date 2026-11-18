# TAGHRA Milestone 2: Independent Manual Grocery Shopping

Completed and verified on 2026-11-17. Repository: `C:\dev\taghra`.

Branch: `milestone-2-manual-grocery`, based on Milestone 1 commit `1a60dddac83b366cc3776dcbde411290f6751724`. No commit, merge, push, dependency upgrade, schema change, cache deletion or clean operation was performed for this milestone.

## 1. Scope and implemented behavior

The root `Taghra_Flutter_Dart_Implementation_Guide_With_AI_Prompts.pdf` and `docs/TAGHRA_PROJECT_AUDIT.md` were read before implementation. This report supplements the original audit, whose feature statuses describe the earlier repository state.

| Area | Result | Main evidence |
| --- | --- | --- |
| Product identity | Existing seed IDs and multilingual aliases retained; explicit default units, dimensions and generic/loose/sealed forms; custom products have stable local IDs. | `lib/domain/product.dart`, `lib/data/seed_products.dart`, `lib/data/product_catalog.dart` |
| Manual catalog entry | Home and cart open a searchable catalog; products can be added directly with an explicit quantity, compatible unit, priority, notes and category. | `lib/features/cart/manual_item_sheet.dart`, `lib/features/cart/cart_provider.dart` |
| Free-text entry | Create a named custom product with a chosen purchase form and unit. It remains available in the catalog after removal from the cart. | `lib/features/cart/manual_item_sheet.dart`, `lib/data/product_catalog.dart` |
| Pack variants | Create a separate sealed variant from a generic product. Whole pack count is distinct from optional user-entered contents. Unknown contents remain unknown. Different variants retain separate IDs. | `lib/domain/product.dart`, `lib/features/cart/manual_item_sheet.dart` |
| Editing and removal | Exact quantity/unit editor, notes, priorities and per-cart categories; existing removal/undo retained. Every approved manual quantity is marked edited and receives a new revision. | `lib/domain/cart_item.dart`, `lib/features/cart/cart_provider.dart`, `lib/features/cart/cart_screen.dart` |
| Preference independence | Current selection is separate from saved product preferences. Manual additions, edits and duplicate merges do not write preferences. Existing preferences remain editable through their own screen. | `lib/features/shop/current_selection.dart`, `lib/features/shop/product_selection_screen.dart`, `lib/features/shop/product_preferences_screen.dart` |
| Hidden categories | Add count and bulk insertion use selections in the chosen categories only. Hidden selections remain in the draft and cannot silently add other products. | `lib/features/shop/current_selection.dart`, `lib/features/shop/product_selection_screen.dart` |
| Duplicate handling | Repeated IDs in one bulk request are ignored after the first. A manual duplicate requires explicit compatible merge or editing. Merge preserves the existing notes, priority, category and display unit. Incompatible dimensions fail explicitly. | `lib/features/cart/cart_provider.dart` |
| Exact conversion | Decimal parsing uses integer/BigInt arithmetic; kg/g and L/ml conversions preserve every base unit. Fractional countable items/packs and sub-gram/sub-ml inputs are rejected. Unit selectors preserve already-entered compatible amounts. | `lib/domain/units.dart`, manual/pantry/price entry sheets |
| Pack cost | Loose quotes remain proportional; an explicitly indivisible quote rounds cost up to whole sale packs. Unit-price comparisons remain proportional. Money remains integer centimes. | `lib/domain/pack_price.dart`, `lib/domain/budget.dart` |
| Pack approval | A quote for 70 g at 3.50 MAD makes a requested 100 g cost 7.00 MAD. The cart offers an explicit change to 140 g; a new trip waits for review. The quote never changes cart/pantry quantities automatically. | `lib/features/cart/cart_screen.dart`, `lib/features/shopping/shopping_entry_card.dart`, `lib/features/shopping/shopping_providers.dart` |
| Saved-data navigation | Home and grocery shortcuts link directly to the saved cart, catalog, pantry, shopping history, active trip, household profile and saved preferences. Push navigation preserves the back stack. | `lib/features/shop/grocery_home_screen.dart`, `lib/features/shop/grocery_shortcuts.dart`, `lib/app/router.dart` |
| End-to-end custom products | Cart, price/pantry entry, shopping trip, review and history resolve custom identities through the combined catalog. Trip/purchase snapshots retain notes and cart category assignment. | Catalog lookups throughout cart/pantry/shopping screens; `lib/data/shopping_persistence.dart` |

No AI, scanning, recipes or advanced budget optimizer was implemented. Existing deterministic quantity suggestions and pantry behavior remain available. Manual quantities remain protected against subsequent profile recalculation.

## 2. Architecture and persistence

The seed catalog remains static. `ProductCatalog` combines it with the acknowledged custom product map. New custom IDs use the existing Milestone 1 random ID helper with a `custom:` prefix. Display names and aliases never determine equality or merging.

`Product.defaultUnit` defines its dimension and compatible units. A sealed product uses `Unit.pack`; an optional `packContents` quantity is metadata supplied by the user. It does not create an implicit conversion between pack stock and generic mass/volume stock. Custom product dimensions, form, pack contents and generic parent cannot be changed under an existing ID: changing those requires a new variant. An explicit custom name edit retains the ID and updates its catalog display name wherever that product is referenced.

`Cart.saveManual` validates the input and prepares a single exclusive `SaveCoordinator` job. A custom product and its cart reference are written in one `JournaledStore.writeBatch` operation. Neither the new cart state nor custom catalog state is published before acknowledgement. On failure the exact operation remains queued, the save banner shows the error/retry state, and the coordinator prevents competing edits. Retry reuses the same ID and prepared values. Startup recovery replays both the product and its cart reference together, avoiding orphan references.

Ordinary existing provider changes continue using the same acknowledged coordinator. Its implementation, journal replay protocol, purchase completion algorithm, stable completion IDs, pantry opt-in behavior and revision reconciliation were preserved. The only journal module change is registering the two new collection keys for legacy-key import.

The separate selection draft uses `taghra.manualSelection.v1`. Product preferences continue using their original key and are never inferred from the manual cart selection. Selected categories remain the existing explicitly chosen browsing filter.

## 3. Data migration and corruption handling

| Data | Behavior |
| --- | --- |
| Original v1 keys | Remain intact. The existing M1 journal imports them when no v2 snapshot exists; no legacy keys are removed. |
| Existing v2 snapshots/journals | Keep their version, generation protocol and all existing values. New records join the same logical document. No reset or destructive migration is required. |
| Existing seed products | Retain exact IDs/names/aliases. Unit/form metadata lives in the catalog, not a rewrite of old cart quantities. |
| Older cart fields | Missing notes default to empty; category override and display unit default to null; revisions and explicit quantities are retained. |
| Incompatible legacy units | For example, an old rice item stored as `1 each` remains `1 each`. It is visibly flagged; new trip creation and pricing wait for explicit correction. Editing starts with an empty compatible amount rather than assuming a conversion. Existing active trips remain resumable. |
| Custom products | Stored under `taghra.customProducts.v1`. Cart, preferences, pantry, prices and trips recognize validated custom IDs during reload. |
| Price observations | New records store the explicit `wholePacks` sale basis. Old observations missing it are retained with an unknown basis and cannot support a confirmed budget claim until reviewed/re-entered. |
| Notes/category on trips | New snapshots store them; older snapshots default safely. Invalid new category values flag the affected trip collection instead of hiding a line behind an unknown category. |
| Malformed custom records, selection drafts or cart records | Original bytes remain in storage; corruption is reported through the M1 mechanism and writes to affected keys are blocked. Readable entries can be shown, but partial decoding never authorizes overwriting the original collection. |
| Duplicate persisted identities | Duplicate custom IDs and duplicate cart IDs are flagged for recovery. They are not silently combined into a fabricated quantity or overwritten. |

## 4. Exact files changed in this milestone

Paths below are relative to `C:\dev\taghra`. These were identified against a hash snapshot taken at the start of Milestone 2, rather than treating the entire pre-existing Git diff as new work. There are 30 modified implementation/test files, seven new implementation/test files, and this new report.

### New files

- `lib/data/product_catalog.dart` — custom serialization, combined catalog and identity lookup.
- `lib/features/cart/manual_item_sheet.dart` — catalog picker and manual/custom editor.
- `lib/features/shop/current_selection.dart` — independent persisted current-cart selection.
- `lib/features/shop/grocery_home_screen.dart` — useful grocery home and saved-data links.
- `lib/features/shop/grocery_shortcuts.dart` — shared navigation menu.
- `lib/features/shop/product_preferences_screen.dart` — explicit saved preference editing.
- `test/manual_shopping_test.dart` — 30 unit/provider/widget tests.
- `docs/TAGHRA_MILESTONE_2.md` — this report.

### Modified existing files

| Area | Exact paths |
| --- | --- |
| Routing | `lib/app/router.dart` |
| Storage/catalog | `lib/data/journaled_store.dart`, `lib/data/pantry_persistence.dart`, `lib/data/persistence.dart`, `lib/data/seed_products.dart`, `lib/data/shopping_persistence.dart` |
| Domain | `lib/domain/budget.dart`, `lib/domain/cart_item.dart`, `lib/domain/category.dart`, `lib/domain/pack_price.dart`, `lib/domain/product.dart`, `lib/domain/shopping.dart`, `lib/domain/units.dart` |
| Price integration | `lib/features/budget/budget_providers.dart`, `lib/features/budget/price_entry_sheet.dart` |
| Cart | `lib/features/cart/cart_provider.dart`, `lib/features/cart/cart_screen.dart` |
| Existing essentials integration | `lib/features/essentials/essentials_check_screen.dart` — catalog lookup only; suggestion rules unchanged. |
| Pantry | `lib/features/pantry/pantry_item_sheet.dart`, `lib/features/pantry/pantry_screen.dart` |
| Shopping entry/selection | `lib/features/shop/category_grid_screen.dart`, `lib/features/shop/product_selection_screen.dart` |
| Trips/history | `lib/features/shopping/purchase_history_screen.dart`, `lib/features/shopping/shopping_entry_card.dart`, `lib/features/shopping/shopping_providers.dart`, `lib/features/shopping/shopping_screen.dart`, `lib/features/shopping/trip_line_sheet.dart`, `lib/features/shopping/trip_review_screen.dart` |
| Existing test expectations | `test/cart_estimates_test.dart`, `test/cart_test.dart` — new rice additions now default to 1 kg instead of 1 each. |

Pre-existing account/authentication files, environment files, `.gitignore`, the Android manifest, `lib/main.dart`, package manifests/lockfile and Supabase migration remain byte-for-byte unchanged from this milestone's starting state. Pre-existing routing/category account integration remains present. Existing staged entries were preserved; no Milestone 2 files were staged or committed.

## 5. Automated verification

Final validation ran against the final application/test changes:

| Command | Actual result |
| --- | --- |
| `flutter analyze --no-pub` | Exit 0; no issues found. |
| `flutter test --no-pub --concurrency=1 --reporter expanded` | Exit 0; **185 tests passed**: 155 existing tests plus 30 added tests. |
| `flutter build apk --debug --no-pub` | Exit 0; debug APK built successfully; final assemble task reported 17.5 seconds. |
| `git diff --check -- lib test` | Passed. |

The new tests cover explicit seed units and multilingual aliases; exact conversions and invalid/overflowing inputs; indivisible pack counts and costs; approval before pack quantity changes; free-text creation; durable identity/notes/category/display unit; preference independence; compatible duplicate merge; separate variants; editing/removal; interrupted catalog/cart transaction recovery and repeated retry; optional pantry transfers and idempotent custom purchase completion; newer cart revisions; v1/v2 migration; malformed and duplicate persisted records; legacy sale-basis uncertainty; hidden category selection; unit changes in actual forms; and navigation to saved cart/pantry/history/trip/profile with an unfinished draft preserved.

All 20 existing Milestone 1 reliability tests remain unchanged and pass, including journal failure/replay, single-flight retry/completion, opt-in pantry changes, corrupted collections and revision protection.

## 6. Android artifact and environment

- APK: `C:\dev\taghra\build\app\outputs\flutter-apk\app-debug.apk`
- Fresh output timestamp: `2026-11-17T22:52:56.4491035Z` (UTC; after the final build was started).
- Size: `205793343` bytes.
- SHA-256: `E15E9A03C01E6F790AA449DD4C28725C80CBE30CF276CB7DE09DC46E5D7DFB68`.
- Existing Gradle init workaround retained: `C:\Users\hp\.gradle\init.d\taghra-verified-engine-deb28748.init.gradle`.
- Its verified SHA-256 remains `134897D7968419DDD43A0D5FD945A63A6D4DBF91477D23BD2B819404AA381188`.
- Build used only process-local HTTP timeout options: connection `15000` ms, socket `60000` ms. No Gradle configuration or tool version was changed.
- No warning appeared in the final incremental build output. The previously documented SDK XML compatibility warning was not separately fixed or disproved by this incremental build.

## 7. Remaining limitations

1. Storage remains device-local, with the existing single saved cart and active trip. Named multiple-cart management and cross-device household synchronization are outside this milestone.
2. Pack sizes and conversion factors are never inferred. Pack stock remains separate from generic stock; there is no automatic package-to-mass pantry aggregation. A new variant is required to change an existing custom identity's units/form/contents.
3. Inputs support whole grams/millilitres and whole countable units. Smaller base-unit fractions are rejected explicitly; no rounding silently changes entered quantities.
4. Legacy inconsistent quantities and unknown price sale bases need explicit user review. The corruption mechanism preserves and blocks malformed collections; it does not automatically repair or discard the records. This remains the deliberate M1 recovery boundary.
5. Recovery after an acknowledged-save retry is visible in the global save state. An editor that showed the initial failure may remain open after Retry; it can be dismissed after the saved indication. The queued operation retains its original ID and cannot silently create another item.
6. Validation includes automated widget/provider/domain tests and an APK build. Installation and manual testing on physical Android hardware were not performed.

Milestone 2 is complete. Further milestone implementation and automatic committing are intentionally stopped pending the user's next instruction.
