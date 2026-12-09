import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/api_client.dart';
import '../models/address.dart';

final addressRepositoryProvider = Provider<AddressRepository>(
  (ref) => AddressRepository(ref.watch(dioProvider)),
);

/// The signed-in user's private addresses (`/api/addresses`) and the courier's
/// pincode check (`/api/shiprocket/pincode`). All calls need a login.
class AddressRepository {
  AddressRepository(this._dio);
  final Dio _dio;

  static Address _one(Map<String, dynamic>? data) => Address.fromJson(data!['address'] as Map<String, dynamic>);

  /// My addresses, the default one first.
  Future<List<Address>> list() => guard(() async {
    final res = await _dio.get<Map<String, dynamic>>('/addresses');
    return [
      for (final a in (res.data?['addresses'] as List<dynamic>? ?? const []))
        Address.fromJson(a as Map<String, dynamic>),
    ];
  });

  /// Adds an address. The server makes the first one the default by itself.
  Future<Address> create({
    required String name,
    required String phone,
    required String addressLine,
    required String city,
    required String state,
    required String pincode,
    String? label,
    bool isDefault = true,
  }) => guard(() async {
    final res = await _dio.post<Map<String, dynamic>>(
      '/addresses',
      data: {
        'name': name,
        'phone': phone,
        'address_line': addressLine,
        'city': city,
        'state': state,
        'pincode': pincode,
        'label': ?label,
        'is_default': isDefault,
      },
    );
    return _one(res.data);
  });

  /// Changes the given fields of one of my addresses (others stay as they are).
  Future<Address> update(
    String id, {
    String? name,
    String? phone,
    String? addressLine,
    String? city,
    String? state,
    String? pincode,
    String? label,
    bool? isDefault,
  }) => guard(() async {
    final res = await _dio.patch<Map<String, dynamic>>(
      '/addresses/$id',
      data: {
        'name': ?name,
        'phone': ?phone,
        'address_line': ?addressLine,
        'city': ?city,
        'state': ?state,
        'pincode': ?pincode,
        'label': ?label,
        'is_default': ?isDefault,
      },
    );
    return _one(res.data);
  });

  Future<void> delete(String id) => guard(() => _dio.delete<void>('/addresses/$id'));

  /// Asks the courier about a 6-digit pincode: its city and state, and
  /// whether parcels can be collected there.
  Future<PincodeInfo> checkPincode(String pincode) => guard(() async {
    final res = await _dio.get<Map<String, dynamic>>(
      '/shiprocket/pincode',
      queryParameters: {'pincode': pincode},
    );
    return PincodeInfo.fromJson(res.data!);
  });
}
