import 'package:supabase_flutter/supabase_flutter.dart';

import 'cloud_grocery_repository.dart';

const _priceColumns =
    'id,source_id,base_unit,sale_kind,quoted_quantity,price_centimes,city,'
    'store,observed_on,verification,confidence';

CloudPrice _price(Map<String, dynamic> row) => (
  id: row['id'] as String,
  sourceId: row['source_id'] as String,
  unit: row['base_unit'] as String,
  sealed: row['sale_kind'] == 'sealed',
  quotedQuantity: row['quoted_quantity'] as int?,
  centimes: row['price_centimes'] as int,
  city: row['city'] as String,
  store: row['store'] as String?,
  observedOn: DateTime.parse(row['observed_on'] as String),
  verification: row['verification'] as String,
  confidence: row['confidence'] as String,
);

DateTime? _optionalDate(Object? value) =>
    value == null ? null : DateTime.parse(value as String);

const _pageSize = 100;
const _unavailable = CloudFailure(
  'Cloud data is unavailable. Check your connection and try again.',
);

class SupabaseCatalogRepository implements CloudCatalogRepository {
  SupabaseCatalogRepository(this._client);

  final SupabaseClient _client;

  @override
  Future<List<CloudVariant>> variants({int offset = 0}) async {
    try {
      final rows = await _client
          .from('product_variants')
          .select('id,product_id,name,base_unit,sale_kind,pack_quantity')
          .order('id')
          .range(offset, offset + _pageSize - 1);
      return [
        for (final row in rows)
          (
            id: row['id'] as String,
            productId: row['product_id'] as String,
            name: row['name'] as String,
            unit: row['base_unit'] as String,
            sealed: row['sale_kind'] == 'sealed',
            packQuantity: row['pack_quantity'] as int?,
          ),
      ];
    } catch (_) {
      throw _unavailable;
    }
  }

  @override
  Future<List<CloudPrice>> publicPrices(
    String variantId, {
    int offset = 0,
  }) async {
    try {
      final rows = await _client
          .from('price_observations')
          .select(_priceColumns)
          .eq('public_evidence', true)
          .eq('variant_id', variantId)
          .order('observed_on', ascending: false)
          .order('id')
          .range(offset, offset + _pageSize - 1);
      return rows.map(_price).toList();
    } catch (_) {
      throw _unavailable;
    }
  }
}

class SupabaseHouseholdRepository implements CloudHouseholdRepository {
  SupabaseHouseholdRepository(
    this._client,
    this._publishableKey, {
    required this.accountId,
  });

  final SupabaseClient _client;
  final String _publishableKey;
  final String accountId;

  bool _matches(User? user) =>
      user != null && !user.isAnonymous && user.id == accountId;

  Future<T> _request<T>(
    Future<T> Function(PostgrestClient rest) operation, {
    String? allowConflictCode,
  }) async {
    final session = _client.auth.currentSession;
    if (session == null || !_matches(session.user)) throw _unavailable;

    // Bind the exact session to this operation. The shared Supabase client's
    // dynamically refreshed auth header could belong to a different user by
    // the time a queued HTTP request is sent.
    final rest = PostgrestClient(
      _client.rest.url,
      headers: {
        ..._client.headers,
        'apikey': _publishableKey,
        'Authorization': 'Bearer ${session.accessToken}',
      },
      retryEnabled: false,
      requestTimeout: const Duration(seconds: 15),
    );
    try {
      final result = await operation(rest);
      if (!_matches(_client.auth.currentUser)) throw _unavailable;
      return result;
    } on PostgrestException catch (error) {
      if (allowConflictCode != null && error.code == allowConflictCode) {
        throw const CloudFailure('A request of this type is already pending.');
      }
      throw _unavailable;
    } catch (_) {
      throw _unavailable;
    } finally {
      await rest.dispose();
    }
  }

  @override
  Future<List<CloudHousehold>> memberships() => _request((rest) async {
    final rows = await rest
        .from('household_members')
        .select('household_id,role,households!inner(name)')
        .eq('user_id', accountId)
        .order('household_id');
    return [
      for (final row in rows)
        (
          id: row['household_id'] as String,
          name: (row['households'] as Map)['name'] as String,
          role: row['role'] as String,
        ),
    ];
  });

  @override
  Future<CloudPreferences?> preferences(String householdId) =>
      _request((rest) async {
        final row = await rest
            .from('household_preferences')
            .select(
              'household_size,shopping_interval_days,meals_at_home_weekly,'
              'shopping_city,source_preference,restriction_status',
            )
            .eq('household_id', householdId)
            .maybeSingle();
        if (row == null) return null;
        return (
          householdSize: row['household_size'] as int?,
          shoppingIntervalDays: row['shopping_interval_days'] as int?,
          mealsAtHomeWeekly: row['meals_at_home_weekly'] as int?,
          city: row['shopping_city'] as String?,
          sourcePreference: row['source_preference'] as String?,
          restrictionStatus: row['restriction_status'] as String,
        );
      });

  @override
  Future<List<CloudCart>> carts(String householdId, {int offset = 0}) => _list(
    'carts',
    'id,name,budget_mode,budget_centimes',
    householdId,
    offset,
    (row) => (
      id: row['id'] as String,
      name: row['name'] as String,
      budgetMode: row['budget_mode'] as String,
      budgetCentimes: row['budget_centimes'] as int?,
    ),
  );

  @override
  Future<List<CloudCartItem>> cartItems(
    String householdId,
    String cartId, {
    int offset = 0,
  }) => _list(
    'cart_items',
    'id,variant_id,base_unit,quantity_min,quantity_max,manual_quantity,essential',
    householdId,
    offset,
    (row) => (
      id: row['id'] as String,
      variantId: row['variant_id'] as String,
      unit: row['base_unit'] as String,
      minimum: row['quantity_min'] as int,
      maximum: row['quantity_max'] as int,
      manualQuantity: row['manual_quantity'] as bool,
      essential: row['essential'] as bool,
    ),
    filter: ('cart_id', cartId),
  );

  @override
  Future<List<CloudPantryItem>> pantry(String householdId, {int offset = 0}) =>
      _list(
        'pantry_inventory',
        'id,variant_id,base_unit,quantity,confirmed_at,expires_on',
        householdId,
        offset,
        (row) => (
          id: row['id'] as String,
          variantId: row['variant_id'] as String,
          unit: row['base_unit'] as String,
          quantity: row['quantity'] as int?,
          confirmedAt: _optionalDate(row['confirmed_at']),
          expiresOn: _optionalDate(row['expires_on']),
        ),
      );

  @override
  Future<List<CloudTrip>> trips(String householdId, {int offset = 0}) => _list(
    'shopping_trips',
    'id,started_at,completed_at',
    householdId,
    offset,
    (row) => (
      id: row['id'] as String,
      startedAt: DateTime.parse(row['started_at'] as String),
      completedAt: _optionalDate(row['completed_at']),
    ),
  );

  @override
  Future<List<CloudPurchase>> purchases(String householdId, {int offset = 0}) =>
      _list(
        'purchases',
        'id,trip_id,purchase_date',
        householdId,
        offset,
        (row) => (
          id: row['id'] as String,
          tripId: row['trip_id'] as String,
          date: DateTime.parse(row['purchase_date'] as String),
        ),
      );

  @override
  Future<List<CloudPurchaseItem>> purchaseItems(
    String householdId,
    String purchaseId, {
    int offset = 0,
  }) => _list(
    'purchase_items',
    'variant_id,base_unit,quantity,actual_centimes',
    householdId,
    offset,
    (row) => (
      variantId: row['variant_id'] as String,
      unit: row['base_unit'] as String,
      quantity: row['quantity'] as int,
      actualCentimes: row['actual_centimes'] as int?,
    ),
    filter: ('purchase_id', purchaseId),
  );

  @override
  Future<List<CloudPrice>> prices(
    String householdId,
    String variantId, {
    int offset = 0,
  }) => _list(
    'price_observations',
    _priceColumns,
    householdId,
    offset,
    _price,
    filter: ('variant_id', variantId),
  );

  Future<List<T>> _list<T>(
    String table,
    String columns,
    String householdId,
    int offset,
    T Function(Map<String, dynamic>) decode, {
    (String, String)? filter,
  }) => _request((rest) async {
    var query = rest
        .from(table)
        .select(columns)
        .eq('household_id', householdId);
    if (filter != null) query = query.eq(filter.$1, filter.$2);
    final rows = await query.order('id').range(offset, offset + _pageSize - 1);
    return rows.map(decode).toList();
  });

  @override
  Future<List<CloudPrivacyRequest>> privacyRequests() => _request((rest) async {
    final rows = await rest
        .from('privacy_requests')
        .select('request_kind,status,created_at')
        .order('created_at', ascending: false)
        .limit(_pageSize);
    return [
      for (final row in rows)
        (
          kind: PrivacyRequestKind.values.byName(row['request_kind'] as String),
          status: row['status'] == 'in_progress'
              ? PrivacyRequestStatus.inProgress
              : PrivacyRequestStatus.values.byName(row['status'] as String),
          requestedAt: DateTime.parse(row['created_at'] as String),
        ),
    ];
  });

  @override
  Future<void> queuePrivacyRequest(PrivacyRequestKind kind) =>
      _request((rest) async {
        await rest.from('privacy_requests').insert({'request_kind': kind.name});
      }, allowConflictCode: '23505');
}
