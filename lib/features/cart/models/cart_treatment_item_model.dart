import 'package:nyufaz/features/cart/models/booked_slot.dart';
import 'package:nyufaz/features/treatments/models/treatment_model.dart';

/// Cart line item: treatment + optional booked slot. Quantity is always 1.
class CartTreatmentItemModel {
  const CartTreatmentItemModel({
    required this.treatment,
    this.quantity = 1,
    this.bookedSlot,
  });

  final TreatmentModel treatment;
  final int quantity;
  final BookedSlot? bookedSlot;

  int get lineTotal => treatment.unitSalePrice * quantity;

  CartTreatmentItemModel copyWith({int? quantity, BookedSlot? bookedSlot}) {
    return CartTreatmentItemModel(
      treatment: treatment,
      quantity: quantity ?? this.quantity,
      bookedSlot: bookedSlot ?? this.bookedSlot,
    );
  }

  Map<String, dynamic> toJson() => {
        'treatment': treatment.toJson(),
        'quantity': quantity,
        'bookedSlot': bookedSlot?.toJson(),
      };

  factory CartTreatmentItemModel.fromJson(Map<String, dynamic> json) =>
      CartTreatmentItemModel(
        treatment:
            TreatmentModel.fromJson(json['treatment'] as Map<String, dynamic>),
        quantity: json['quantity'] as int,
        bookedSlot: json['bookedSlot'] != null
            ? BookedSlot.fromJson(json['bookedSlot'] as Map<String, dynamic>)
            : null,
      );
}
