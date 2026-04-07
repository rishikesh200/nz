import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nyufaz/core/services/local_storage_service.dart';
import 'package:nyufaz/features/cart/view_models/cart_view_model.dart';

final cartViewModelProvider =
    ChangeNotifierProvider<CartViewModel>((ref) {
  final storage = ref.watch(localStorageServiceProvider);
  return CartViewModel(storage);
});
