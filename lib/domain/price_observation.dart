import 'pack_price.dart';

/// verified: checked by an admin, a retailer feed or a receipt.
/// userConfirmed: entered by the person whose budget it is.
/// unverified: a report from someone else, not yet checked.
enum VerificationStatus { verified, userConfirmed, unverified }

enum PriceSource { admin, retailer, user, receipt }

class PriceObservation {
  PriceObservation({
    required this.productId,
    required this.price,
    required this.store,
    required this.city,
    required this.observedAt,
    required this.source,
    required this.verification,
  });

  final String productId;
  final PackPrice price;
  final String store;
  final String city;
  final DateTime observedAt;
  final PriceSource source;
  final VerificationStatus verification;

  bool isFresh(DateTime now, Duration maxAge) =>
      now.difference(observedAt) <= maxAge;

  bool get isReliableSource => verification != VerificationStatus.unverified;
}
