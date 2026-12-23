import 'package:flutter/foundation.dart';

import '../models/everyday_records.dart';

enum MissedCallAccessStatus {
  unsupportedPlatform,
  permissionRequired,
  available,
}

@immutable
class MissedCallFetchResult {
  const MissedCallFetchResult({
    required this.status,
    this.latestMissedCall,
  });

  final MissedCallAccessStatus status;
  final MissedCallRecord? latestMissedCall;
}

abstract class MissedCallService {
  Future<MissedCallFetchResult> loadLatestMissedCall({
    required List<ContactRecord> contacts,
  });
}

/// Platform-aware missed call reader.
///
/// - On Web and iOS, system call-log APIs are restricted/unavailable, so this
///   reports [MissedCallAccessStatus.unsupportedPlatform].
/// - On Android, call-log access requires runtime `READ_CALL_LOG` permission
///   and compliance with platform policies; until a permissioned native bridge
///   is connected, it reports [MissedCallAccessStatus.permissionRequired].
/// - Never fabricates missed-call records or contact relationships.
///
/// TODO(future-relationship-id): Automatic relationship identification for
/// callers without an explicitly confirmed contact relationship is a FUTURE
/// FEATURE and is documented separately in
/// `mobile/docs/future_relationship_identification.md`.
class PlatformMissedCallService implements MissedCallService {
  const PlatformMissedCallService();

  @override
  Future<MissedCallFetchResult> loadLatestMissedCall({
    required List<ContactRecord> contacts,
  }) async {
    if (kIsWeb || defaultTargetPlatform == TargetPlatform.iOS) {
      return const MissedCallFetchResult(
        status: MissedCallAccessStatus.unsupportedPlatform,
      );
    }
    if (defaultTargetPlatform == TargetPlatform.android) {
      // TODO(android-call-log): Wire permission-gated READ_CALL_LOG bridge
      // compliant with Google Play Call Log policy and resolve relationships
      // exclusively via findConfirmedRelationship(contacts: contacts, ...).
      return const MissedCallFetchResult(
        status: MissedCallAccessStatus.permissionRequired,
      );
    }
    return const MissedCallFetchResult(
      status: MissedCallAccessStatus.unsupportedPlatform,
    );
  }
}
