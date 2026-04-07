import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nyufaz/features/appointment/data/saloon_booking_api_client.dart';

final saloonBookingApiClientProvider = Provider<SaloonBookingApiClient>((ref) {
  return SaloonBookingApiClient();
});
