typedef CloudHousehold = ({String id, String name, String role});

typedef CloudVariant = ({
  String id,
  String productId,
  String name,
  String unit,
  bool sealed,
  int? packQuantity,
});

typedef CloudPreferences = ({
  int? householdSize,
  int? shoppingIntervalDays,
  int? mealsAtHomeWeekly,
  String? city,
  String? sourcePreference,
  String restrictionStatus,
});

typedef CloudCart = ({
  String id,
  String name,
  String budgetMode,
  int? budgetCentimes,
});

typedef CloudCartItem = ({
  String id,
  String variantId,
  String unit,
  int minimum,
  int maximum,
  bool manualQuantity,
  bool essential,
});

typedef CloudPantryItem = ({
  String id,
  String variantId,
  String unit,
  int? quantity,
  DateTime? confirmedAt,
  DateTime? expiresOn,
});

typedef CloudTrip = ({String id, DateTime startedAt, DateTime? completedAt});
typedef CloudPurchase = ({String id, String tripId, DateTime date});
typedef CloudPurchaseItem = ({
  String variantId,
  String unit,
  int quantity,
  int? actualCentimes,
});

typedef CloudPrice = ({
  String id,
  String sourceId,
  String unit,
  bool sealed,
  int? quotedQuantity,
  int centimes,
  String city,
  String? store,
  DateTime observedOn,
  String verification,
  String confidence,
});

enum PrivacyRequestKind { export, delete }

enum PrivacyRequestStatus { queued, inProgress, completed, declined }

typedef CloudPrivacyRequest = ({
  PrivacyRequestKind kind,
  PrivacyRequestStatus status,
  DateTime requestedAt,
});

class CloudFailure implements Exception {
  const CloudFailure(this.message);

  final String message;
}

abstract interface class CloudCatalogRepository {
  Future<List<CloudVariant>> variants({int offset = 0});
  Future<List<CloudPrice>> publicPrices(String variantId, {int offset = 0});
}

/// Bound to one account for the lifetime of a device workspace.
abstract interface class CloudHouseholdRepository {
  Future<List<CloudHousehold>> memberships();
  Future<CloudPreferences?> preferences(String householdId);
  Future<List<CloudCart>> carts(String householdId, {int offset = 0});
  Future<List<CloudCartItem>> cartItems(
    String householdId,
    String cartId, {
    int offset = 0,
  });
  Future<List<CloudPantryItem>> pantry(String householdId, {int offset = 0});
  Future<List<CloudTrip>> trips(String householdId, {int offset = 0});
  Future<List<CloudPurchase>> purchases(String householdId, {int offset = 0});
  Future<List<CloudPurchaseItem>> purchaseItems(
    String householdId,
    String purchaseId, {
    int offset = 0,
  });
  Future<List<CloudPrice>> prices(
    String householdId,
    String variantId, {
    int offset = 0,
  });
  Future<List<CloudPrivacyRequest>> privacyRequests();
  Future<void> queuePrivacyRequest(PrivacyRequestKind kind);
}
