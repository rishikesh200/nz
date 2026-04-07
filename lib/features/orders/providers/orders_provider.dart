import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nyufaz/core/services/local_storage_service.dart';
import 'package:nyufaz/features/orders/models/order_model.dart';

class OrdersNotifier extends StateNotifier<List<OrderModel>> {
  OrdersNotifier(this._storage) : super([]) {
    _load();
  }

  final LocalStorageService _storage;

  void _load() {
    try {
      final raw = _storage.readOrders();
      state = raw.map((e) => OrderModel.fromJson(e)).toList();
    } catch (_) {
      state = [];
    }
  }

  void _persist() {
    _storage.writeOrders(state.map((e) => e.toJson()).toList());
  }

  void addOrder(OrderModel order) {
    state = [order, ...state];
    _persist();
  }

  void clearAll() {
    state = [];
    _persist();
  }
}

final ordersProvider =
    StateNotifierProvider<OrdersNotifier, List<OrderModel>>((ref) {
  final storage = ref.watch(localStorageServiceProvider);
  return OrdersNotifier(storage);
});
