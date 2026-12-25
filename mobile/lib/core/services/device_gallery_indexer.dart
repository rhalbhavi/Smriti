
import 'package:flutter/foundation.dart';
import 'package:photo_manager/photo_manager.dart';
import 'package:video_player/video_player.dart';

import 'device_video_controller.dart';

@immutable
class DeviceGalleryItem {
  const DeviceGalleryItem({
    required this.assetId,
    required this.title,
    required this.mediaType,
    required this.createdAt,
    required this.thumbnail,
    required this.width,
    required this.height,
    required this.duration,
  });

  final String assetId;
  final String title;
  final String mediaType;
  final DateTime createdAt;
  final Uint8List thumbnail;
  final int width;
  final int height;
  final Duration duration;
}

/// Reads authorized device media without copying original files.
///
/// Automatic device-library access is supported on Android and iOS. Browsers
/// and desktop platforms do not expose a shared API for scanning local media.
class DeviceGalleryIndexer {
  static bool get supportsDeviceLibrary =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  Future<PermissionState> requestAccess() async {
    if (!supportsDeviceLibrary) {
      return PermissionState.denied;
    }
    return PhotoManager.requestPermissionExtend(
      requestOption: const PermissionRequestOption(
        androidPermission: AndroidPermission(
          type: RequestType.common,
          mediaLocation: false,
        ),
      ),
    );
  }

  Future<bool> hasAccess() async {
    if (!supportsDeviceLibrary) {
      return false;
    }
    final state = await PhotoManager.getPermissionState(
      requestOption: const PermissionRequestOption(
        androidPermission: AndroidPermission(
          type: RequestType.common,
          mediaLocation: false,
        ),
      ),
    );
    return state.hasAccess;
  }

  Future<List<DeviceGalleryItem>> loadPage({
    required int page,
    int pageSize = 60,
  }) async {
    if (!await hasAccess()) return const [];
    final assets = await PhotoManager.getAssetListPaged(
      page: page,
      pageCount: pageSize,
      type: RequestType.common,
    );
    // Keep image decoding bounded: a large page should not create an
    // unbounded number of native thumbnail requests at once.
    final items = <DeviceGalleryItem>[];
    for (var start = 0; start < assets.length; start += 8) {
      final batch = assets.skip(start).take(8);
      final results = await Future.wait(batch.map(_readAsset));
      items.addAll(results.whereType<DeviceGalleryItem>());
    }
    return items;
  }

  Future<DeviceGalleryItem?> _readAsset(AssetEntity asset) async {
    final data = await asset.thumbnailDataWithSize(
      const ThumbnailSize(512, 512),
      quality: 78,
    );
    if (data == null) return null;
    return DeviceGalleryItem(
      assetId: asset.id,
      title: asset.title ?? (asset.type == AssetType.video ? 'Video' : 'Photo'),
      mediaType: asset.type == AssetType.video ? 'video' : 'image',
      createdAt: asset.createDateTime,
      thumbnail: data,
      width: asset.width,
      height: asset.height,
      duration: Duration(seconds: asset.duration),
    );
  }

  Future<int> assetCount() async {
    if (!await hasAccess()) return 0;
    return PhotoManager.getAssetCount(type: RequestType.common);
  }

  Future<VideoPlayerController?> videoController(String assetId) async {
    final asset = await AssetEntity.fromId(assetId);
    final file = await asset?.file;
    if (file == null) return null;
    return deviceVideoController(file.path);
  }

  Future<void> openSettings() => PhotoManager.openSetting();
  Future<void> manageLimitedAccess() => PhotoManager.presentLimited();
}
