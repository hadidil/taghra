import 'dart:convert';

import 'pack_price.dart';
import 'product.dart';
import 'profile.dart';
import 'units.dart';

enum VerificationStatus { verified, userConfirmed, unverified }

enum PriceSource {
  admin('Admin record'),
  retailer('Retailer record'),
  user('User-entered'),
  receipt('Receipt record');

  const PriceSource(this.label);
  final String label;
}

enum PriceConfidence {
  low('Low'),
  medium('Medium'),
  high('High');

  const PriceConfidence(this.label);
  final String label;
}

class PriceObservation {
  PriceObservation({
    this.id,
    required this.productId,
    required this.price,
    required this.store,
    required this.city,
    required this.observedAt,
    required this.source,
    required this.verification,
    PriceConfidence? confidence,
    this.observedUnit,
    this.shoppingSource,
  }) : confidence = confidence ?? _defaultConfidence(source, verification);

  final String? id;
  final String productId;
  final PackPrice price;
  final String store;
  final String city;
  final DateTime observedAt;
  final PriceSource source;
  final VerificationStatus verification;
  final PriceConfidence confidence;
  final Unit? observedUnit;
  final ShoppingSource? shoppingSource;

  static PriceConfidence _defaultConfidence(
    PriceSource source,
    VerificationStatus status,
  ) {
    if (status == VerificationStatus.verified && source != PriceSource.user) {
      return PriceConfidence.high;
    }
    if (status == VerificationStatus.userConfirmed) {
      return PriceConfidence.medium;
    }
    return PriceConfidence.low;
  }

  String get provenance => switch (verification) {
    VerificationStatus.verified when source == PriceSource.retailer =>
      'Verified retailer record',
    VerificationStatus.verified when source != PriceSource.user =>
      'Verified ${source.label.toLowerCase()}',
    VerificationStatus.userConfirmed => 'Confirmed by you · ${source.label}',
    _ => 'Unverified · ${source.label}',
  };

  String get referenceQuantity => price.packSize.format(
    unit: observedUnit?.dimension == price.packSize.dimension
        ? observedUnit
        : null,
  );

  // Legacy quotes are identifiable by their immutable evidence fields.
  String get key => id ?? evidenceKey;

  String get evidenceKey => jsonEncode([
    productId,
    store,
    city,
    observedAt.toUtc().toIso8601String(),
    price.price.centimes,
    price.packSize.amount,
    price.packSize.dimension.name,
    price.wholePacks,
    source.name,
    verification.name,
    confidence.name,
    observedUnit?.name,
    shoppingSource?.name,
  ]);

  Object get offerIdentity => (
    normalizeText(city),
    normalizeText(store),
    price.wholePacks,
    price.wholePacks == true ? price.packSize.amount : null,
  );

  bool isFresh(DateTime now, Duration maxAge) =>
      !observedAt.isAfter(now) && now.difference(observedAt) <= maxAge;

  bool get isReliableSource =>
      confidence != PriceConfidence.low &&
      store.trim().isNotEmpty &&
      store != 'Store not given' &&
      (verification == VerificationStatus.userConfirmed ||
          (verification == VerificationStatus.verified &&
              source != PriceSource.user));

  bool get hasValidMetadata =>
      (id == null || id!.trim().isNotEmpty) &&
      normalizeText(city).isNotEmpty &&
      price.price.centimes > 0 &&
      observedAt.year > 0 &&
      (observedUnit == null ||
          observedUnit!.dimension == price.packSize.dimension);

  bool fitsProduct(Product product) =>
      product.id == productId &&
      product.accepts(price.packSize) &&
      (product.form != ProductForm.sealedPack || price.wholePacks != false);
}
