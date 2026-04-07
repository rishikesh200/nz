import 'package:nyufaz/features/cart/models/cart_item_model.dart';
import 'package:nyufaz/features/cart/models/cart_package_item_model.dart';
import 'package:nyufaz/features/cart/models/cart_treatment_item_model.dart';

/// Snapshot of a placed order — persisted locally for demo history.
class OrderModel {
  const OrderModel({
    required this.id,
    required this.createdAt,
    required this.productItems,
    required this.treatmentItems,
    required this.packageItems,
    required this.couponDiscount,
    required this.subTotal,
    required this.tax,
    required this.totalPayable,
    this.customerName = '',
    this.customerGender = '',
    this.customerSkinType = '',
    this.customerAge = '',
    this.stylistId = '',
  });

  final String id;
  final DateTime createdAt;
  final List<CartItemModel> productItems;
  final List<CartTreatmentItemModel> treatmentItems;
  final List<CartPackageItemModel> packageItems;
  final int couponDiscount;
  final int subTotal;
  final int tax;
  final int totalPayable;
  final String customerName;
  final String customerGender;
  final String customerSkinType;
  final String customerAge;
  final String stylistId;

  int get totalItems =>
      productItems.fold<int>(0, (s, e) => s + e.quantity) +
      treatmentItems.fold<int>(0, (s, e) => s + e.quantity) +
      packageItems.fold<int>(0, (s, e) => s + e.quantity);

  Map<String, dynamic> toJson() => {
        'id': id,
        'createdAt': createdAt.toIso8601String(),
        'productItems': productItems.map((e) => e.toJson()).toList(),
        'treatmentItems': treatmentItems.map((e) => e.toJson()).toList(),
        'packageItems': packageItems.map((e) => e.toJson()).toList(),
        'couponDiscount': couponDiscount,
        'subTotal': subTotal,
        'tax': tax,
        'totalPayable': totalPayable,
        'customerName': customerName,
        'customerGender': customerGender,
        'customerSkinType': customerSkinType,
        'customerAge': customerAge,
        'stylistId': stylistId,
      };

  factory OrderModel.fromJson(Map<String, dynamic> json) => OrderModel(
        id: json['id'] as String,
        createdAt: DateTime.parse(json['createdAt'] as String),
        productItems: (json['productItems'] as List)
            .map((e) => CartItemModel.fromJson(e as Map<String, dynamic>))
            .toList(),
        treatmentItems: (json['treatmentItems'] as List)
            .map((e) =>
                CartTreatmentItemModel.fromJson(e as Map<String, dynamic>))
            .toList(),
        packageItems: (json['packageItems'] as List)
            .map((e) =>
                CartPackageItemModel.fromJson(e as Map<String, dynamic>))
            .toList(),
        couponDiscount: json['couponDiscount'] as int,
        subTotal: json['subTotal'] as int,
        tax: json['tax'] as int,
        totalPayable: json['totalPayable'] as int,
        customerName: json['customerName'] as String? ?? '',
        customerGender: json['customerGender'] as String? ?? '',
        customerSkinType: json['customerSkinType'] as String? ?? '',
        customerAge: json['customerAge'] as String? ?? '',
        stylistId: json['stylistId'] as String? ?? '',
      );
}
