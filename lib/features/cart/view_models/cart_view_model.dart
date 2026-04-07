import 'package:flutter/foundation.dart';
import 'package:nyufaz/core/services/local_storage_service.dart';
import 'package:nyufaz/features/cart/models/booked_slot.dart';
import 'package:nyufaz/features/cart/models/cart_item_model.dart';
import 'package:nyufaz/features/cart/models/cart_package_item_model.dart';
import 'package:nyufaz/features/cart/models/cart_treatment_item_model.dart';
import 'package:nyufaz/features/products/models/product_model.dart';
import 'package:nyufaz/features/treatments/models/package_model.dart';
import 'package:nyufaz/features/treatments/models/treatment_model.dart';

/// Cart state: products, treatments, packages, coupon, totals. Notifies listeners for UI updates.
/// Persists automatically to SharedPreferences on every mutation.
class CartViewModel extends ChangeNotifier {
  CartViewModel(this._storage) {
    _load();
  }

  final LocalStorageService _storage;

  final List<CartItemModel> _items = [];
  final List<CartTreatmentItemModel> _treatmentItems = [];
  final List<CartPackageItemModel> _packageItems = [];
  final List<BookedSlot> _appointmentSessions = [];
  int _couponDiscount = 0;

  List<CartItemModel> get items => List.unmodifiable(_items);
  List<CartItemModel> get productItems => List.unmodifiable(_items);
  List<CartTreatmentItemModel> get treatmentItems =>
      List.unmodifiable(_treatmentItems);
  List<CartPackageItemModel> get packageItems =>
      List.unmodifiable(_packageItems);
  List<BookedSlot> get appointmentSessions =>
      List.unmodifiable(_appointmentSessions);
  bool get hasAppointmentBooked => _appointmentSessions.isNotEmpty;

  int get itemCount =>
      _items.fold<int>(0, (s, e) => s + e.quantity) +
      _treatmentItems.fold<int>(0, (s, e) => s + e.quantity) +
      _packageItems.fold<int>(0, (s, e) => s + e.quantity);

  int get couponDiscount {
    final v = _couponDiscount;
    if (v <= 0) return 0;
    final st = subTotal;
    return v > st ? st : v;
  }

  int get subTotal =>
      _items.fold<int>(0, (s, e) => s + e.lineTotal) +
      _treatmentItems.fold<int>(0, (s, e) => s + e.lineTotal) +
      _packageItems.fold<int>(0, (s, e) => s + e.lineTotal);
  static const int _taxPercent = 10;

  int get _taxableAmount {
    final v = subTotal - couponDiscount;
    return v < 0 ? 0 : v;
  }

  int get tax => ((_taxableAmount * _taxPercent) / 100).round();

  int get totalPayable => _taxableAmount + tax;

  // ── persistence ──────────────────────────────────────────────────────────

  void _load() {
    try {
      final data = _storage.readCart();
      if (data == null) return;
      _couponDiscount = data['couponDiscount'] as int? ?? 0;
      final rawItems = data['items'] as List?;
      if (rawItems != null) {
        _items.addAll(rawItems
            .map((e) => CartItemModel.fromJson(e as Map<String, dynamic>)));
      }
      final rawTreatments = data['treatmentItems'] as List?;
      if (rawTreatments != null) {
        _treatmentItems.addAll(rawTreatments.map(
            (e) => CartTreatmentItemModel.fromJson(e as Map<String, dynamic>)));
      }
      final rawPackages = data['packageItems'] as List?;
      if (rawPackages != null) {
        _packageItems.addAll(rawPackages.map(
            (e) => CartPackageItemModel.fromJson(e as Map<String, dynamic>)));
      }
      final rawAppointmentSessions = data['appointmentSessions'] as List?;
      if (rawAppointmentSessions != null) {
        _appointmentSessions.addAll(rawAppointmentSessions
            .map((e) => BookedSlot.fromJson(e as Map<String, dynamic>)));
      }

      // Ensure coupon never exceeds current subtotal after load.
      final clamped = couponDiscount;
      if (clamped != _couponDiscount) {
        _couponDiscount = clamped;
        _persist();
      }
    } catch (_) {
      // corrupt storage — start fresh
      _items.clear();
      _treatmentItems.clear();
      _packageItems.clear();
      _appointmentSessions.clear();
      _couponDiscount = 0;
    }
  }

  void _persist() {
    _storage.writeCart({
      'couponDiscount': _couponDiscount,
      'items': _items.map((e) => e.toJson()).toList(),
      'treatmentItems': _treatmentItems.map((e) => e.toJson()).toList(),
      'packageItems': _packageItems.map((e) => e.toJson()).toList(),
      'appointmentSessions': _appointmentSessions.map((e) => e.toJson()).toList(),
    });
  }

  // ── products ─────────────────────────────────────────────────────────────

  void addProduct(ProductModel product, {int quantity = 1}) {
    final i = _items.indexWhere((e) => e.product.id == product.id);
    if (i >= 0) {
      _items[i] = _items[i].copyWith(quantity: _items[i].quantity + quantity);
    } else {
      _items.add(CartItemModel(product: product, quantity: quantity));
    }
    _persist();
    notifyListeners();
  }

  void updateQuantity(String productId, int quantity) {
    if (quantity <= 0) {
      removeProduct(productId);
      return;
    }
    final i = _items.indexWhere((e) => e.product.id == productId);
    if (i >= 0) {
      _items[i] = _items[i].copyWith(quantity: quantity);
      _persist();
      notifyListeners();
    }
  }

  void removeProduct(String productId) {
    _items.removeWhere((e) => e.product.id == productId);
    _persist();
    notifyListeners();
  }

  // ── treatments ────────────────────────────────────────────────────────────

  void _invalidateAppointmentSessions() {
    if (_appointmentSessions.isEmpty) return;
    _appointmentSessions.clear();
  }

  void setAppointmentSessions(List<BookedSlot> sessions) {
    _appointmentSessions
      ..clear()
      ..addAll(sessions);
    _persist();
    notifyListeners();
  }

  void clearAppointmentSessions() {
    if (_appointmentSessions.isEmpty) return;
    _appointmentSessions.clear();
    _persist();
    notifyListeners();
  }

  void addTreatment(TreatmentModel treatment, {BookedSlot? slot}) {
    final i =
        _treatmentItems.indexWhere((e) => e.treatment.id == treatment.id);
    if (i >= 0) {
      // Update slot if re-booked
      _treatmentItems[i] = _treatmentItems[i].copyWith(bookedSlot: slot);
    } else {
      _treatmentItems.add(
          CartTreatmentItemModel(treatment: treatment, quantity: 1, bookedSlot: slot));
    }
    _invalidateAppointmentSessions();
    _persist();
    notifyListeners();
  }

  void updateTreatmentQuantity(String treatmentId, int quantity) {
    if (quantity <= 0) {
      removeTreatment(treatmentId);
      return;
    }
    final i =
        _treatmentItems.indexWhere((e) => e.treatment.id == treatmentId);
    if (i >= 0) {
      _treatmentItems[i] = _treatmentItems[i].copyWith(quantity: quantity);
      _invalidateAppointmentSessions();
      _persist();
      notifyListeners();
    }
  }

  void removeTreatment(String treatmentId) {
    _treatmentItems.removeWhere((e) => e.treatment.id == treatmentId);
    _invalidateAppointmentSessions();
    _persist();
    notifyListeners();
  }

  // ── packages ─────────────────────────────────────────────────────────────

  void addPackage(PackageModel package, {BookedSlot? slot}) {
    final i = _packageItems.indexWhere((e) => e.package.id == package.id);
    if (i >= 0) {
      // Update slot if re-booked
      _packageItems[i] = _packageItems[i].copyWith(bookedSlot: slot);
    } else {
      _packageItems
          .add(CartPackageItemModel(package: package, quantity: 1, bookedSlot: slot));
    }
    _persist();
    notifyListeners();
  }

  void updatePackageQuantity(String packageId, int quantity) {
    if (quantity <= 0) {
      removePackage(packageId);
      return;
    }
    final i = _packageItems.indexWhere((e) => e.package.id == packageId);
    if (i >= 0) {
      _packageItems[i] = _packageItems[i].copyWith(quantity: quantity);
      _persist();
      notifyListeners();
    }
  }

  void removePackage(String packageId) {
    _packageItems.removeWhere((e) => e.package.id == packageId);
    _persist();
    notifyListeners();
  }

  // ── coupon ────────────────────────────────────────────────────────────────

  void applyCoupon(int discountRupees) {
    _couponDiscount = discountRupees.clamp(0, subTotal);
    _persist();
    notifyListeners();
  }

  // ── utility ───────────────────────────────────────────────────────────────

  /// Clears all cart data (call after a successful checkout).
  void clearCart() {
    _items.clear();
    _treatmentItems.clear();
    _packageItems.clear();
    _appointmentSessions.clear();
    _couponDiscount = 0;
    _storage.clearCart();
    notifyListeners();
  }

}
