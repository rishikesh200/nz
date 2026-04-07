import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:nyufaz/core/config/effective_api_base_url.dart';
import 'package:nyufaz/features/cart/models/booked_slot.dart';
import 'package:nyufaz/features/products/models/product_model.dart';
import 'package:nyufaz/features/treatments/models/treatment_model.dart';

class SaloonBookingApiClient {
  SaloonBookingApiClient({String? baseUrl})
      : _baseUrl = (baseUrl ?? effectiveFaceAnalysisBaseUrl).replaceAll(
          RegExp(r'/$'),
          '',
        );

  final String _baseUrl;
  static const _apiPrefix = '/api/salon';

  Map<String, dynamic> _toTreatmentPayload(TreatmentModel t) => {
        'id': t.id,
        'treatment': t.name,
        'name': t.name,
        // Align with React/checkout expectations:
        // - amount/net_price: base price
        // - sale_price/discount: optional discount info
        'amount': t.unitNetPrice,
        'net_price': t.unitNetPrice,
        'price': t.unitNetPrice,
        if (t.salePrice != null) 'sale_price': t.salePrice,
        if (t.discount != null) 'discount': t.discount,
        'conditions': t.treats,
        'skin_goals': t.goals,
        'description': t.description,
        if (t.majorUsp != null) 'major_usp': t.majorUsp,
        if (t.aboutTreatment != null) 'about_treatment': t.aboutTreatment,
        if (t.suggestedForWording != null)
          'suggested_for_wording': t.suggestedForWording,
        if (t.imagePath.trim().isNotEmpty) 'image_url': t.imagePath.trim(),
      };

  Future<void> saveCartTreatments({
    required String sessionId,
    required String? appSessionToken,
    required Map<TreatmentModel, int> treatments,
  }) async {
    if (sessionId.trim().isEmpty) return;
    final cartTreatments = treatments.entries
        .where((e) => e.value > 0)
        .map((e) => {
              'treatment': _toTreatmentPayload(e.key),
              'quantity': e.value,
            })
        .toList();

    final body = <String, dynamic>{
      'skin_id': sessionId.trim(),
      'session_id': sessionId.trim(),
      'cart_treatments': cartTreatments,
      if (appSessionToken != null && appSessionToken.trim().isNotEmpty)
        'app_session_token': appSessionToken.trim(),
    };
    await http
        .post(
          Uri.parse('$_baseUrl$_apiPrefix/save-cart-treatments'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode(body),
        )
        .timeout(const Duration(seconds: 20));
  }

  Future<void> saveCartProducts({
    required String sessionId,
    required String? appSessionToken,
    required Map<ProductModel, int> products,
  }) async {
    if (sessionId.trim().isEmpty) return;
    final cartProducts = products.entries
        .where((e) => e.value > 0)
        .map((e) => {'product': _toProductPayload(e.key), 'quantity': e.value})
        .toList();
    final body = <String, dynamic>{
      'skin_id': sessionId.trim(),
      'session_id': sessionId.trim(),
      'cart_products': cartProducts,
      if (appSessionToken != null && appSessionToken.trim().isNotEmpty)
        'app_session_token': appSessionToken.trim(),
    };
    await http
        .post(
          Uri.parse('$_baseUrl$_apiPrefix/save-cart-products'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode(body),
        )
        .timeout(const Duration(seconds: 20));
  }

  Future<List<DateTime>> fetchStoredAppointment({
    required String sessionId,
    required String? appSessionToken,
  }) async {
    if (sessionId.trim().isEmpty) return const [];
    final uri = Uri.parse(
      '$_baseUrl$_apiPrefix/get-stored-appointment/${Uri.encodeComponent(sessionId.trim())}',
    ).replace(queryParameters: {
      if (appSessionToken != null && appSessionToken.trim().isNotEmpty)
        'app_session_token': appSessionToken.trim(),
    });
    final response = await http
        .get(uri, headers: {'Content-Type': 'application/json'})
        .timeout(const Duration(seconds: 20));
    if (response.statusCode != 200) return const [];
    final decoded = jsonDecode(response.body);
    if (decoded is! Map) return const [];
    final appointment = decoded['appointment'];
    if (appointment is! Map) return const [];
    final arr = appointment['appointment_datetimes'];
    if (arr is List) {
      return arr
          .map((e) => DateTime.tryParse('${e ?? ''}'))
          .whereType<DateTime>()
          .toList();
    }
    final one = DateTime.tryParse('${appointment['appointment_datetime'] ?? ''}');
    return one == null ? const [] : [one];
  }

  Future<void> saveAppointment({
    required String sessionId,
    required String? appSessionToken,
    required List<BookedSlot> sessions,
    required Map<TreatmentModel, int> selectedTreatments,
  }) async {
    if (sessionId.trim().isEmpty || sessions.isEmpty) return;
    final now = DateTime.now();
    final appointmentDatetimes = sessions
        .map((slot) => _slotToDateTime(slot, now)?.toUtc().toIso8601String())
        .whereType<String>()
        .toList();
    final selected = selectedTreatments.entries
        .where((e) => e.value > 0)
        .map((e) => {'treatment': _toTreatmentPayload(e.key), 'quantity': e.value})
        .toList();
    final body = <String, dynamic>{
      'skin_id': sessionId.trim(),
      'session_id': sessionId.trim(),
      'appointment_datetimes': appointmentDatetimes,
      'selected_treatments': selected,
      if (appSessionToken != null && appSessionToken.trim().isNotEmpty)
        'app_session_token': appSessionToken.trim(),
    };
    await http
        .post(
          Uri.parse('$_baseUrl$_apiPrefix/save-appointment'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode(body),
        )
        .timeout(const Duration(seconds: 20));
  }

  Future<void> savePlacedOrderTreatments({
    required String sessionId,
    required String? appSessionToken,
    required Map<TreatmentModel, int> treatments,
  }) async {
    if (sessionId.trim().isEmpty) return;
    final payload = treatments.entries
        .where((e) => e.value > 0)
        .map((e) => {'treatment': _toTreatmentPayload(e.key), 'quantity': e.value})
        .toList();
    await http
        .post(
          Uri.parse('$_baseUrl$_apiPrefix/save-placed-order-treatments'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({
            'skin_id': sessionId.trim(),
            'session_id': sessionId.trim(),
            'placed_order_treatments': payload,
            if (appSessionToken != null && appSessionToken.trim().isNotEmpty)
              'app_session_token': appSessionToken.trim(),
          }),
        )
        .timeout(const Duration(seconds: 20));
  }

  Future<void> savePlacedOrderProducts({
    required String sessionId,
    required String? appSessionToken,
    required Map<ProductModel, int> products,
  }) async {
    if (sessionId.trim().isEmpty) return;
    final payload = products.entries
        .where((e) => e.value > 0)
        .map((e) => {'product': _toProductPayload(e.key), 'quantity': e.value})
        .toList();
    await http
        .post(
          Uri.parse('$_baseUrl$_apiPrefix/save-placed-order-products'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({
            'skin_id': sessionId.trim(),
            'session_id': sessionId.trim(),
            'placed_order_products': payload,
            if (appSessionToken != null && appSessionToken.trim().isNotEmpty)
              'app_session_token': appSessionToken.trim(),
          }),
        )
        .timeout(const Duration(seconds: 20));
  }

  DateTime? _slotToDateTime(BookedSlot slot, DateTime fallbackNow) {
    final dateParts = slot.date.split(' ');
    if (dateParts.length != 2) return null;
    final day = int.tryParse(dateParts[0]);
    final month = _monthNumber(dateParts[1]);
    if (day == null || month == null) return null;
    final start = slot.timeSlot.split('-').first.trim();
    final hm = _parseHourMinute(start);
    if (hm == null) return null;
    return DateTime(fallbackNow.year, month, day, hm.$1, hm.$2);
  }

  int? _monthNumber(String short) {
    const months = {
      'Jan': 1,
      'Feb': 2,
      'Mar': 3,
      'Apr': 4,
      'May': 5,
      'Jun': 6,
      'Jul': 7,
      'Aug': 8,
      'Sep': 9,
      'Oct': 10,
      'Nov': 11,
      'Dec': 12,
    };
    return months[short];
  }

  Map<String, dynamic> _toProductPayload(ProductModel p) => {
        'id': p.id,
        'product_name': p.name,
        'name': p.name,
        'price': p.unitNetPrice,
        'amount': p.unitNetPrice,
        if (p.salePrice != null) 'sale_price': p.salePrice,
        if (p.discount != null) 'discount': p.discount,
        'description': p.description,
        'image_url': p.imageUrl,
        if (p.majorUsp != null) 'major_usp': p.majorUsp,
        if (p.suggestedForWording != null)
          'suggested_for_wording': p.suggestedForWording,
      };

  (int, int)? _parseHourMinute(String input) {
    final parts = input.split(' ');
    if (parts.length != 2) return null;
    final hhmm = parts[0].split(':');
    if (hhmm.length != 2) return null;
    var hour = int.tryParse(hhmm[0]);
    final minute = int.tryParse(hhmm[1]);
    final period = parts[1].toLowerCase();
    if (hour == null || minute == null) return null;
    if (period == 'pm' && hour < 12) hour += 12;
    if (period == 'am' && hour == 12) hour = 0;
    return (hour, minute);
  }
}
