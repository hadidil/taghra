# TAGHRA Milestone 3 — Household personalization, pantry integration and smart essentials

Branch `milestone-3-household-planning`. Milestone 2 checkpoint `481f257` contains 38 verified implementation, test and report files. The PDF, project audit and pre-existing account and local environment work were kept in the working tree. The account changes in the router and category screen were excluded from the checkpoint. Milestone 3 changes are available in the working tree.

## 1. Implementation summary

- **Household** — The existing profile keeps size, city, budget, meals at home, shop type, restriction status and notes. It now supports a local member roster, adult/child/unspecified roles, a usual shopping interval, an optional shopping source and targeted product consumption answers. An explicit size takes precedence. If size is unknown, only a roster marked complete supplies its count. Skipped answers remain unknown.
- **Quantities** — The cart explains provisional ranges, their inputs and their confidence. The existing weekly reference ranges scale by household size, meals at home, shop timing and relevant product frequency. Essential items favor the upper end and optional items favor the lower end. Saving profile answers refreshes ranges. Applying a different shopping quantity requires the corresponding cart action. Manual and previously approved amounts stay protected.
- **Pantry** — Only fresh, compatible quantities for the exact product contribute to deductions. The cart distinguishes unknown, low, out, stale, expired and incompatible records. The review compares the current amount with the proposed amount. Full coverage offers an explicit removal confirmation. A deduction updates the shopping list only. A separately confirmed pantry edit or purchase transfer updates inventory.
- **Essentials** — The check uses cart pairings, recorded stock, explicit preferences and restrictions, household habits and repeated confirmed purchases. It keeps avoided products and plausible restriction matches out of automatic suggestions. Fresh recorded stock that covers the reference range is grouped under **Already stocked**. The shopper chooses what to add.
- **Restrictions** — Household and member answers distinguish unknown, none reported and restrictions reported. Structured allergy or dietary entries can target an allergen or a catalog product. Cart and shopping warnings identify possible matches or unverified substitute information. Free-text legacy notes remain available for personal reference. Manual shopping works with an incomplete profile.

## 2. Architecture changes

| Component | Behavior |
| --- | --- |
| Household profile and persistence | Riverpod uses the existing local profile and city providers. The profile form saves both values in one acknowledged journal transaction and publishes them after the write succeeds. |
| Quantity and pantry planning | Pure Dart functions use integer base quantities. Quantity rules keep their existing reference units. A pantry approval rechecks the exact cart entry, stock record, time and target before writing. Accepted cart changes receive a new revision for active-trip reconciliation. |
| Essentials planning | The deterministic review joins the catalog, cart, profile, saved preferences, pantry and confirmed purchase history. Two distinct, compatible, non-substituted purchases in 90 days qualify as a repeat signal. A purchase record provides evidence of buying only. |
| Approval and freshness | The existing save coordinator handles approved cart writes and retry. The cart and essentials screens refresh time-sensitive information once a minute while mounted. Approvals use the current clock even between refreshes. |
| UI and navigation | The existing Flutter screens and go_router destinations expose the features through the household profile, cart, pantry, essentials and shopping trip. |

### Essentials decisions

| Choice | Lifecycle |
| --- | --- |
| **Have it** | Records a qualitative answer for up to 14 days. A newer pantry confirmation takes precedence. **Record pantry stock** opens the stock editor for an optionally confirmed amount. |
| **Add to cart** | Explicitly adds one entry through the cart save coordinator. While the item is in the cart, it is excluded from the check. |
| **Not needed** | Applies to the current related entries. It reopens when those entries change, a later trip is confirmed, or the window expires. The window is 3½ days for a top-up or twice-weekly shop and 7 days otherwise. Editing a quantity keeps the entry in the same check. |
| **Remind later** | Defers the item for 24 hours. After that it can reappear in an applicable in-app check. |

## 3. Exact files modified

| Area | Paths |
| --- | --- |
| Time refresh | `lib/app/planning_refresh.dart`, `lib/core/planning_clock.dart` |
| Storage and reference rules | `lib/data/essential_review_persistence.dart`, `lib/data/journaled_store.dart`, `lib/data/pantry_persistence.dart`, `lib/data/persistence.dart`, `lib/data/profile_persistence.dart`, `lib/data/quantity_rules.dart` |
| Domain | `lib/domain/cart_item.dart`, `lib/domain/essential.dart`, `lib/domain/essential_review.dart`, `lib/domain/pantry.dart`, `lib/domain/pantry_proposal.dart`, `lib/domain/profile.dart`, `lib/domain/quantity_engine.dart`, `lib/domain/restrictions.dart` |
| Profile and city | `lib/features/budget/budget_providers.dart`, `lib/features/profile/profile_providers.dart`, `lib/features/profile/profile_screen.dart`, `lib/features/profile/restriction_editor.dart`, `lib/features/profile/restriction_warnings.dart` |
| Cart and pantry | `lib/features/cart/cart_provider.dart`, `lib/features/cart/cart_screen.dart`, `lib/features/cart/manual_item_sheet.dart`, `lib/features/pantry/pantry_hint.dart` |
| Essentials | `lib/features/essentials/essentials_check_screen.dart`, `lib/features/essentials/essentials_entry_card.dart`, `lib/features/essentials/essentials_providers.dart` |
| Shopping | `lib/features/shopping/shopping_screen.dart`, `lib/features/shopping/trip_line_sheet.dart` |
| Tests | `test/cart_estimates_test.dart`, `test/essentials_test.dart`, `test/household_planning_test.dart`, `test/household_planning_widget_test.dart`, `test/persistence_test.dart`, `test/quantity_engine_test.dart`, `test/reliable_persistence_test.dart` |
| Documentation | `docs/TAGHRA_MILESTONE_3.md` |

## 4. Migration and backward compatibility

- The existing journal and snapshot versions continue to read original v1 keys and v2 snapshots. Existing quantities, product identities, edits, trip revisions, pantry records and questionnaire answers remain readable. Optional profile fields default to unknown or an empty list.
- `taghra.profile.v1` adds optional shopping, member, restriction and frequency fields. `taghra.city.v1` continues to store the existing optional price city. The member roster and restriction data live on the device.
- The cart adds an optional `planningId` used to scope an essentials decision to the lifetime of an entry. Legacy entries fall back to their product ID within a check. Cart revisions continue tracking purchase reconciliation independently of that ID.
- `taghra.essentialReview.v1` stores timestamped decisions with expiration and scope. Original `taghra.essentialDecisions.v1` records remain intact. Their unknown age and scope make them ineligible for suppressing a new check.
- Profile, review and pantry decoders use the existing corruption reporting and recovery mechanism. Conflicting stock entries for the same product remain in the original storage and are excluded from planning.

## 5. Automated test results

| Command | Result |
| --- | --- |
| `flutter analyze --no-pub` | Exit 0. No issues found. |
| `flutter test --no-pub --reporter expanded` | Exit 0. **207 passed**, including the 185 baseline tests and 22 added tests. |
| `git diff --check HEAD` | Exit 0. |

The added tests cover offline profile and cart use, household and product frequency scaling, priority, manual and approved amount preservation, exact stock deductions, fully stocked removal confirmation, stale/unknown/expired/incompatible evidence, explicit exclusions, all essentials actions, purchase evidence, restriction warnings, legacy decoding, journal retry and restart persistence.

## 6. Android build result

`flutter build apk --debug --no-pub` exited 0. Gradle reported 22.1 seconds for the final assemble task.

- Artifact: `build/app/outputs/flutter-apk/app-debug.apk`
- Fresh output timestamp: `2026-11-18T19:10:53.4450362Z`
- Size: 205,853,777 bytes
- SHA-256: `5E0330E230DCD9A378F52285E493CCC3F59482961B9BBFD121299DE01AA104B9`
- Existing Gradle workaround: `C:/Users/hp/.gradle/init.d/taghra-verified-engine-deb28748.init.gradle`. Verified SHA-256 `134897D7968419DDD43A0D5FD945A63A6D4DBF91477D23BD2B819404AA381188`.
- The build process used the existing 15-second connection and 60-second socket timeout settings through process-local `GRADLE_OPTS`.

## 7. User-facing manual test instructions

1. Open **Household profile** from Home or the grocery menu. Add two members, choose an adult and a child, and mark **Everyone is listed**. Leave the explicit size unknown to use the complete roster. Choose meals at home and shopping frequency. Expand **Product consumption** and try a different chicken frequency. Save and reopen the profile to check the answers.
2. Add chicken and eggs through **Browse groceries**, then edit the eggs to 13. Change the household size or chicken frequency. Check that the cart displays a refreshed provisional range, keeps the current chicken and egg amounts, and offers **Use estimated …** for the untouched chicken entry when its recommended amount differs.
3. Set up a two-person weekly shop with most meals at home and chicken consumption unknown. Add an untouched chicken entry and confirm 0.4 kg of chicken in **Pantry**. Check that the cart shows a 500–800 g after-stock range and keeps the original quantity until **Review deduction → Apply deduction**. Check that pantry stock stays at 0.4 kg. For full coverage, use a fresh untouched chicken entry and confirm 1.2 kg or more. Try **Keep current** before approving removal. A **Have** record with its amount blank should show uncertainty. A past best-before date should prevent a deduction.
4. Add pasta from **Browse groceries**, then open **Smart Essentials Check**. Verify that garlic and tomato paste appear when relevant and unstocked. Set one item to **Avoid** in **Saved preferences** to confirm it disappears. Try **Have it**, **Not needed**, **Remind later** and **Add to cart** on eligible entries. After **Not needed**, removing and re-adding the related pasta starts a new check. **Review later** shows when a deferred item becomes eligible again.
5. In **Household profile**, edit one member, select **Restrictions reported**, and add an egg allergy entry. Add eggs manually and read the possible-match warning in the cart. Open the shopping trip and enter a substitute to see the unverified-label warning for the replacement.
6. Relaunch the app in airplane mode. Confirm that household answers, cart edits, pantry records and essentials answers are readable, then make a manual cart edit and reopen the app to verify that it persisted.

## 8. Remaining limitations

- Reference quantities cover selected seed products. Frequency scales those heuristics as a relative factor. Member roles describe the household, and the calculation gives each counted member the same weight.
- Generic allergen associations flag possible matches. Taghra has no verified product ingredient or cross-contact data. Use the exact label or seller information for safety decisions.
- The stock confirmation window is 14 days. Pack and generic stock remain separate identities, including cases where the user supplied pack contents. An exact pack-to-generic stock transfer requires a separate workflow.
- Availability, shopping source preferences, and consumption are local user inputs. Source preference is stored in the profile. Price matching uses the existing city behavior.
- **Remind later** is an in-app deferral. It does not create a device notification. Household planning data is device-local.
- Validation covered automated tests and an Android debug build. Physical Android and iOS device journeys were outside this validation.
