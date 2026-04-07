import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nyufaz/features/customer_info/data/saloon_customer_api_client.dart';

final saloonCustomerApiClientProvider = Provider<SaloonCustomerApiClient>((ref) {
  return SaloonCustomerApiClient();
});

