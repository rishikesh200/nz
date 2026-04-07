import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nyufaz/core/services/local_storage_service.dart';

/// In-memory list of customers backed by local storage.
/// Add via [CustomersNotifier.addFromSession] when an order is placed.
class CustomersNotifier extends StateNotifier<List<Map<String, dynamic>>> {
  CustomersNotifier(this._storage) : super([]) {
    _load();
  }

  final LocalStorageService _storage;

  void _load() {
    try {
      state = _storage.readCustomers();
    } catch (_) {
      state = [];
    }
  }

  Future<void> _persist() async {
    await _storage.writeCustomers(state);
  }

  /// Add or update customer from session (merge by phone).
  Future<void> addFromSession({
    required String name,
    required String phone,
    required String email,
  }) async {
    if (name.isEmpty && phone.isEmpty && email.isEmpty) return;
    final now = DateTime.now().toIso8601String();
    final i = state.indexWhere((c) =>
        (c['phone'] as String? ?? '').trim().isNotEmpty &&
        (c['phone'] as String).trim() == phone.trim());
    if (i >= 0) {
      state = [
        ...state.sublist(0, i),
        {
          ...state[i],
          'name': name,
          'phone': phone,
          'email': email,
          'lastOrderAt': now,
        },
        ...state.sublist(i + 1),
      ];
    } else {
      state = [
        {
          'name': name,
          'phone': phone,
          'email': email,
          'lastOrderAt': now,
        },
        ...state,
      ];
    }
    await _persist();
  }
}

final customersProvider =
    StateNotifierProvider<CustomersNotifier, List<Map<String, dynamic>>>((ref) {
  final storage = ref.watch(localStorageServiceProvider);
  return CustomersNotifier(storage);
});
