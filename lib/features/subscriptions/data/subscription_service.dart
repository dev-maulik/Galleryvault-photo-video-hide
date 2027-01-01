import 'dart:async';
import 'dart:io';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/services/preferences_service.dart';

class SubscriptionState {
  const SubscriptionState({
    this.isAvailable = false,
    this.isPro = false,
    this.activePlan,
    this.products = const [],
    this.productsById = const {},
    this.isLoading = false,
    this.purchasePending = false,
    this.statusMessage,
    this.error,
  });

  final bool isAvailable;
  final bool isPro;
  final String? activePlan;
  final List<ProductDetails> products;
  final Map<String, ProductDetails> productsById;
  final bool isLoading;
  final bool purchasePending;
  final String? statusMessage;
  final String? error;

  SubscriptionState copyWith({
    bool? isAvailable,
    bool? isPro,
    String? activePlan,
    List<ProductDetails>? products,
    Map<String, ProductDetails>? productsById,
    bool? isLoading,
    bool? purchasePending,
    String? statusMessage,
    bool clearStatus = false,
    String? error,
    bool clearError = false,
  }) {
    return SubscriptionState(
      isAvailable: isAvailable ?? this.isAvailable,
      isPro: isPro ?? this.isPro,
      activePlan: activePlan ?? this.activePlan,
      products: products ?? this.products,
      productsById: productsById ?? this.productsById,
      isLoading: isLoading ?? this.isLoading,
      purchasePending: purchasePending ?? this.purchasePending,
      statusMessage:
          clearStatus ? null : (statusMessage ?? this.statusMessage),
      error: clearError ? null : (error ?? this.error),
    );
  }
}

/// Cross-platform App Store (StoreKit) & Google Play Billing subscription
/// and lifetime IAP entitlement manager.
class SubscriptionNotifier extends Notifier<SubscriptionState> {
  static const _proUnlockedKey = 'hiddenbox_pro_unlocked';
  static const _proPlanKey = 'hiddenbox_pro_plan';

  static const Set<String> productIds = AppConstants.allIapProductIds;

  final InAppPurchase _iap = InAppPurchase.instance;
  StreamSubscription<List<PurchaseDetails>>? _sub;

  static String productIdForPlan(String planName) {
    switch (planName) {
      case 'Monthly':
        return AppConstants.iapMonthlyId;
      case 'Lifetime':
        return AppConstants.iapLifetimeId;
      case 'Annual':
        return AppConstants.iapAnnualId;
      default:
        return AppConstants.iapMonthlyId;
    }
  }

  static String planNameForProductId(String productId) {
    if (productId == AppConstants.iapLifetimeId) return 'Lifetime';
    if (productId == AppConstants.iapAnnualId) return 'Annual';
    return 'Monthly';
  }

  @override
  SubscriptionState build() {
    ref.onDispose(() => _sub?.cancel());
    final prefs = ref.watch(sharedPreferencesProvider);
    final savedPro = prefs.getBool(_proUnlockedKey) ?? false;
    final savedPlan = prefs.getString(_proPlanKey);
    Future<void>.microtask(initialize);
    return SubscriptionState(
      isPro: savedPro,
      activePlan: savedPlan,
      isLoading: true,
    );
  }

  Future<void> initialize() async {
    try {
      final available = await _iap.isAvailable();
      if (!available) {
        state = state.copyWith(
          isAvailable: false,
          isLoading: false,
          statusMessage: Platform.isIOS
              ? 'App Store is unavailable on this device/simulator.'
              : 'Google Play Billing is unavailable on this device.',
        );
        return;
      }

      _sub ??= _iap.purchaseStream.listen(
        _handlePurchases,
        onError: (Object err) {
          state = state.copyWith(
            purchasePending: false,
            error: err.toString(),
          );
        },
      );

      final response = await _iap.queryProductDetails(productIds);
      final map = <String, ProductDetails>{
        for (final p in response.productDetails) p.id: p,
      };

      state = state.copyWith(
        isAvailable: true,
        products: response.productDetails,
        productsById: map,
        isLoading: false,
        statusMessage: response.notFoundIDs.isNotEmpty
            ? 'Configure ${response.notFoundIDs.join(", ")} in ${Platform.isIOS ? "App Store Connect" : "Google Play Console"} for live pricing.'
            : null,
      );
      await _iap.restorePurchases();
    } catch (e) {
      state = state.copyWith(
        isAvailable: false,
        isLoading: false,
        error: 'Store unavailable: $e',
      );
    }
  }

  Future<bool> buyPlan(String planName) async {
    final productId = productIdForPlan(planName);
    var product = state.productsById[productId];
    if (product == null) {
      await initialize();
      product = state.productsById[productId];
    }
    if (product == null) {
      final detail = state.error ?? state.statusMessage;
      state = state.copyWith(
        error: detail ??
            'Product "$productId" not returned by ${Platform.isIOS ? "App Store Connect (check Paid Apps Agreement & allow ~30m propagation)" : "Google Play Console"}.',
      );
      return false;
    }
    return buy(product);
  }

  Future<bool> buy(ProductDetails product) async {
    state = state.copyWith(
      purchasePending: true,
      clearError: true,
      clearStatus: true,
    );
    final param = PurchaseParam(productDetails: product);
    return _iap.buyNonConsumable(purchaseParam: param);
  }

  Future<void> restorePurchases() async {
    if (!state.isAvailable) {
      state = state.copyWith(
        error: Platform.isIOS
            ? 'App Store is unavailable to restore purchases.'
            : 'Google Play Billing is unavailable to restore purchases.',
      );
      return;
    }
    state = state.copyWith(
      purchasePending: true,
      clearError: true,
      clearStatus: true,
    );
    await _iap.restorePurchases();
    if (state.purchasePending) {
      state = state.copyWith(purchasePending: false);
    }
  }

  Future<void> _handlePurchases(List<PurchaseDetails> purchases) async {
    for (final purchase in purchases) {
      switch (purchase.status) {
        case PurchaseStatus.pending:
          state = state.copyWith(purchasePending: true);
        case PurchaseStatus.purchased:
        case PurchaseStatus.restored:
          if (productIds.contains(purchase.productID)) {
            final plan = planNameForProductId(purchase.productID);
            final prefs = ref.read(sharedPreferencesProvider);
            await prefs.setBool(_proUnlockedKey, true);
            await prefs.setString(_proPlanKey, plan);
            state = state.copyWith(
              isPro: true,
              activePlan: plan,
              purchasePending: false,
              statusMessage: 'HiddenBox Pro ($plan) unlocked!',
              clearError: true,
            );
          }
          if (purchase.pendingCompletePurchase) {
            await _iap.completePurchase(purchase);
          }
        case PurchaseStatus.error:
          if (purchase.pendingCompletePurchase) {
            await _iap.completePurchase(purchase);
          }
          state = state.copyWith(
            purchasePending: false,
            error: purchase.error?.message ?? 'Purchase failed.',
          );
        case PurchaseStatus.canceled:
          state = state.copyWith(
            purchasePending: false,
            statusMessage: 'Purchase cancelled.',
          );
      }
    }
  }
}

final subscriptionProvider =
    NotifierProvider<SubscriptionNotifier, SubscriptionState>(
  SubscriptionNotifier.new,
);
