import 'package:flutter_test/flutter_test.dart';
import 'package:taghra/core/money.dart';
import 'package:taghra/domain/budget.dart';
import 'package:taghra/domain/cart_item.dart';
import 'package:taghra/domain/pack_price.dart';
import 'package:taghra/domain/price_observation.dart';
import 'package:taghra/domain/units.dart';

final now = DateTime(2026, 11, 3);
final recent = now.subtract(const Duration(days: 3));
final old = now.subtract(const Duration(days: 30));

PriceObservation obs(
  String id,
  String price,
  Quantity pack, {
  String city = 'Casablanca',
  DateTime? at,
  VerificationStatus verification = VerificationStatus.verified,
}) => PriceObservation(
  productId: id,
  price: PackPrice(price: Money.parse(price), packSize: pack),
  store: 'Test store',
  city: city,
  observedAt: at ?? recent,
  source: PriceSource.admin,
  verification: verification,
);

CartItem cartItem(String id, Quantity q) =>
    CartItem(productId: id, quantity: q);

BudgetSummary run(
  List<CartItem> items,
  List<PriceObservation> observations, {
  String budget = '100',
  String? city = 'Casablanca',
}) => calculateBudget(
  items: items,
  observations: observations,
  budget: Money.parse(budget),
  now: now,
  city: city,
);

void main() {
  final chicken = cartItem('chicken', Quantity.of(900, Unit.g));
  final eggs = cartItem('eggs', Quantity.of(12, Unit.each));
  final tomatoes = cartItem('tomatoes', Quantity.of(1, Unit.kg));

  // chicken 900 g at 40/kg = 36.00, eggs 12 at 18/12-pack = 18.00,
  // tomatoes 1 kg at 6/kg = 6.00. Total 60.00.
  final chickenPrice = obs('chicken', '40', Quantity.of(1, Unit.kg));
  final eggsPrice = obs('eggs', '18', Quantity.of(12, Unit.each));
  final tomatoPrice = obs('tomatoes', '6', Quantity.of(1, Unit.kg));

  group('status', () {
    test('no observations: pending, no invented numbers', () {
      final s = run([chicken, eggs, tomatoes], []);
      expect(s.status, BudgetStatus.pending);
      expect(s.confirmedTotal, Money.zero);
      expect(s.estimateTotal, Money.zero);
      expect(s.remaining, isNull);
      for (final l in s.lines) {
        expect(l.grade, PriceGrade.none);
        expect(l.cost, isNull);
        expect(l.reason, NoPriceReason.noObservation);
      }
    });

    test('empty cart is pending', () {
      expect(run([], [chickenPrice]).status, BudgetStatus.pending);
    });

    test('all items confirmed and under budget', () {
      final s = run(
        [chicken, eggs, tomatoes],
        [chickenPrice, eggsPrice, tomatoPrice],
      );
      expect(s.status, BudgetStatus.withinBudget);
      expect(s.confirmedTotal, Money.parse('60'));
      expect(s.remaining, Money.parse('40'));
      expect(s.lineFor('chicken')!.cost, Money.parse('36'));
    });

    test('exactly on budget counts as within', () {
      final s = run(
        [chicken, eggs, tomatoes],
        [chickenPrice, eggsPrice, tomatoPrice],
        budget: '60',
      );
      expect(s.status, BudgetStatus.withinBudget);
      expect(s.remaining, Money.zero);
    });

    test('over budget is reported even when other items are unpriced', () {
      final s = run([chicken, eggs], [chickenPrice], budget: '30');
      expect(s.status, BudgetStatus.overBudget);
      expect(s.confirmedTotal, Money.parse('36'));
      expect(s.remaining, Money.centimes(-600));
      expect(s.lineFor('eggs')!.grade, PriceGrade.none);
    });

    test('an unpriced item blocks "within budget"', () {
      final s = run([chicken, eggs], [chickenPrice]);
      expect(s.status, BudgetStatus.pending);
      expect(s.confirmedTotal, Money.parse('36'));
      expect(s.remaining, isNull);
    });
  });

  group('price quality', () {
    test('stale prices are shown but never confirmed', () {
      final s = run(
        [chicken],
        [obs('chicken', '40', Quantity.of(1, Unit.kg), at: old)],
      );
      expect(s.lineFor('chicken')!.grade, PriceGrade.stale);
      expect(s.estimateTotal, Money.parse('36'));
      expect(s.confirmedTotal, Money.zero);
      expect(s.status, BudgetStatus.pending);
    });

    test('exactly 14 days old is fresh, 15 days is stale', () {
      final fresh = obs(
        'chicken',
        '40',
        Quantity.of(1, Unit.kg),
        at: now.subtract(const Duration(days: 14)),
      );
      final tooOld = obs(
        'chicken',
        '40',
        Quantity.of(1, Unit.kg),
        at: now.subtract(const Duration(days: 15)),
      );
      expect(
        run([chicken], [fresh]).lineFor('chicken')!.grade,
        PriceGrade.confirmed,
      );
      expect(
        run([chicken], [tooOld]).lineFor('chicken')!.grade,
        PriceGrade.stale,
      );
    });

    test('unverified reports are not confirmed', () {
      final s = run(
        [chicken],
        [
          obs(
            'chicken',
            '40',
            Quantity.of(1, Unit.kg),
            verification: VerificationStatus.unverified,
          ),
        ],
      );
      expect(s.lineFor('chicken')!.grade, PriceGrade.reported);
      expect(s.estimateTotal, Money.parse('36'));
      expect(s.confirmedTotal, Money.zero);
      expect(s.status, BudgetStatus.pending);
    });

    test('prices you confirmed yourself count', () {
      final s = run(
        [chicken],
        [
          obs(
            'chicken',
            '40',
            Quantity.of(1, Unit.kg),
            verification: VerificationStatus.userConfirmed,
          ),
        ],
      );
      expect(s.lineFor('chicken')!.grade, PriceGrade.confirmed);
      expect(s.status, BudgetStatus.withinBudget);
    });

    test('verified price beats a newer unverified one', () {
      final s = run(
        [chicken],
        [
          obs(
            'chicken',
            '40',
            Quantity.of(1, Unit.kg),
            at: now.subtract(const Duration(days: 5)),
          ),
          obs(
            'chicken',
            '20',
            Quantity.of(1, Unit.kg),
            at: now.subtract(const Duration(days: 1)),
            verification: VerificationStatus.unverified,
          ),
        ],
      );
      expect(s.lineFor('chicken')!.cost, Money.parse('36'));
    });

    test('most recent wins within the same grade', () {
      final s = run(
        [chicken],
        [
          obs(
            'chicken',
            '50',
            Quantity.of(1, Unit.kg),
            at: now.subtract(const Duration(days: 10)),
          ),
          obs(
            'chicken',
            '40',
            Quantity.of(1, Unit.kg),
            at: now.subtract(const Duration(days: 2)),
          ),
        ],
      );
      expect(s.lineFor('chicken')!.cost, Money.parse('36'));
    });
  });

  group('city and units', () {
    test('prices from another city are not used', () {
      final s = run(
        [chicken],
        [obs('chicken', '40', Quantity.of(1, Unit.kg), city: 'Rabat')],
      );
      final line = s.lineFor('chicken')!;
      expect(line.grade, PriceGrade.none);
      expect(line.reason, NoPriceReason.otherCityOnly);
    });

    test('city matching ignores case and accents', () {
      final s = run(
        [chicken],
        [obs('chicken', '40', Quantity.of(1, Unit.kg), city: 'Fès')],
        city: 'fes',
      );
      expect(s.lineFor('chicken')!.grade, PriceGrade.confirmed);
    });

    test('without a city nothing can be confirmed', () {
      final s = run([chicken], [chickenPrice], city: null);
      expect(s.lineFor('chicken')!.grade, PriceGrade.reported);
      expect(s.status, BudgetStatus.pending);
    });

    test('a price in an incompatible unit is not used', () {
      final bread = cartItem('bread', Quantity.of(7, Unit.loaf));
      final s = run([bread], [obs('bread', '12', Quantity.of(1, Unit.kg))]);
      final line = s.lineFor('bread')!;
      expect(line.grade, PriceGrade.none);
      expect(line.reason, NoPriceReason.incompatibleUnit);
    });

    test('small packs are priced proportionally', () {
      final paste = cartItem('tomato_paste', Quantity.of(140, Unit.g));
      final s = run(
        [paste],
        [obs('tomato_paste', '3.5', Quantity.of(70, Unit.g))],
        budget: '10',
      );
      expect(s.lineFor('tomato_paste')!.cost, Money.parse('7'));
      expect(s.status, BudgetStatus.withinBudget);
    });
  });
}
