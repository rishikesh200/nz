import 'package:nyufaz/features/cart/models/booked_slot.dart';
import 'package:nyufaz/features/treatments/models/package_model.dart';

/// Cart line item: package + optional booked slot. Quantity is always 1.
class CartPackageItemModel {
  const CartPackageItemModel({
    required this.package,
    this.quantity = 1,
    this.bookedSlot,
  });

  final PackageModel package;
  final int quantity;
  final BookedSlot? bookedSlot;

  int get lineTotal => package.price * quantity;

  CartPackageItemModel copyWith({int? quantity, BookedSlot? bookedSlot}) {
    return CartPackageItemModel(
      package: package,
      quantity: quantity ?? this.quantity,
      bookedSlot: bookedSlot ?? this.bookedSlot,
    );
  }

  Map<String, dynamic> toJson() => {
        'package': package.toJson(),
        'quantity': quantity,
        'bookedSlot': bookedSlot?.toJson(),
      };

  factory CartPackageItemModel.fromJson(Map<String, dynamic> json) =>
      CartPackageItemModel(
        package: PackageModel.fromJson(json['package'] as Map<String, dynamic>),
        quantity: json['quantity'] as int,
        bookedSlot: json['bookedSlot'] != null
            ? BookedSlot.fromJson(json['bookedSlot'] as Map<String, dynamic>)
            : null,
      );
}
