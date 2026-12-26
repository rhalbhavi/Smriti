import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import '../data/supabase_runtime.dart';

class AccountService {
  static const apiBaseUrl = String.fromEnvironment('SMRITI_API_BASE_URL');
  static const _storage = FlutterSecureStorage();
  String get _resolvedApiBaseUrl => kIsWeb ? Uri.base.origin : apiBaseUrl;

  Future<List<Map<String, dynamic>>> loadOwnedCircles() async {
    final rows = await SupabaseRuntime.client?.rpc('account_deletion_circles');
    if (rows is! List) return const [];
    return rows.map((row) => Map<String, dynamic>.from(row as Map)).toList();
  }

  Future<List<Map<String, dynamic>>> loadCircleMemberships() async {
    final rows = await SupabaseRuntime.client?.rpc(
      'account_deletion_memberships',
    );
    if (rows is! List) return const [];
    return rows.map((row) => Map<String, dynamic>.from(row as Map)).toList();
  }

  Future<void> transferCircleOwnership(String circleId, String newOwnerId) async {
    await SupabaseRuntime.client?.rpc(
      'transfer_family_circle_ownership',
      params: {'circle_to_transfer': circleId, 'new_owner': newOwnerId},
    );
  }

  Future<void> deleteCurrentAccount() async {
    final client = SupabaseRuntime.client;
    final token = client?.auth.currentSession?.accessToken;
    final userId = client?.auth.currentUser?.id;
    final apiUrl = _resolvedApiBaseUrl;
    if (client == null || token == null || userId == null) {
      throw const AccountServiceException(
          'Sign in again before deleting the account.');
    }
    if (apiUrl.isEmpty) {
      throw const AccountServiceException(
          'Account deletion needs the configured Smriti API service.');
    }
    try {
      final response = await http.delete(
        Uri.parse('${apiUrl.replaceFirst(RegExp(r'/$'), '')}/v1/account'),
        headers: {'Authorization': 'Bearer $token'},
      ).timeout(const Duration(seconds: 30));
      if (response.statusCode != 200) {
        var message = 'The account could not be deleted. Please try again.';
        try {
          final detail = (jsonDecode(response.body) as Map)['detail'];
          if (detail is String && detail.isNotEmpty) message = detail;
        } catch (_) {}
        throw AccountServiceException(message);
      }
      for (final key in [
        'smriti.reminders.v2.$userId',
        'smriti.medications.v1.$userId',
        'smriti.music.v1.$userId',
        'smriti.account_data.v1.$userId',
        'smriti.profile.v1.$userId',
      ]) {
        await _storage.delete(key: key);
      }
    } on AccountServiceException {
      rethrow;
    } catch (_) {
      throw const AccountServiceException(
          'The account service could not be reached. Please try again.');
    }
  }
}

class AccountServiceException implements Exception {
  const AccountServiceException(this.message);
  final String message;
  @override
  String toString() => message;
}
