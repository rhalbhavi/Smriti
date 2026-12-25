# Gallery AI implementation status

This report describes the Gallery code currently in this repository after the media-indexing update. It separates working functionality from planned functionality; no unimplemented inference or quality pipeline is described as operational.

## Implemented

- `photo_manager` 3.12.0 is already declared. On Android and iOS the Gallery asks for read access through `PhotoManager.requestPermissionExtend`, uses the permission-scoped asset API, reads paginated assets, and opens device videos through a native media controller. It does not copy original device files during device indexing. Limited access and the Settings / limited-library controls are exposed by the existing screen and indexer.
- Thumbnail work is now bounded to batches of eight per page. Each indexed item exposes its native asset identifier, capture timestamp, dimensions, and video duration to the Gallery layer.
- Gallery access and face grouping remain separate opt-ins. Face grouping is gated in the screen and can be disabled with local face-group data clearing. Names and relationship labels are user-entered, and current Gallery media is not sent to a face inference endpoint.
- The existing local face adapter uses `face_detection_tflite` 7.0.3 and LiteRT. Its source package is Apache-2.0. The project currently asks the adapter for MediaPipe back-face detection and landmark models plus `intel0095_float32.tflite`.
- The adapter's embedding model is **not MobileFaceNet**. It is Intel OpenVINO `face-reidentification-retail-0095`, converted for TFLite: 128×128 input and 256-value output. The package documents Apache-2.0 model weights and source, with attribution/NOTICE requirements. Its training data is not identified by Intel. The package and model assets are separate; the current app configuration permits the optional model to be downloaded after face grouping is enabled. The current screen warns about a one-time download, but does not give a model-size or Wi-Fi-only control.
- Face association currently uses a conservative nearest stored exemplar score with a fixed threshold and ambiguity margin. It is **not DBSCAN**, is not calibrated against labelled photos, and has no measured accuracy. Do not interpret its groups as verified identities; names only come from user confirmation.
- Face records are stored in per-account `flutter_secure_storage` keys and are not synced by the Gallery repository. Full face-data deletion is available when grouping is disabled.
- The existing local conversational architecture and local Gallery UI are unchanged. This implementation does not replace the conversation models.

## Dependencies and platform notes

- No package was added for this update. `photo_manager` is Apache-2.0 and exposes Android/iOS media APIs, limited-library access and change notifications. Its current package documentation lists Android, iOS and macOS support; this app currently uses the device library only on Android/iOS. Web and desktop remain explicit file-selection flows.
- The app uses the permission API provided by `photo_manager`; it does not add `permission_handler` because that would duplicate the current Photos permission path.
- Android declares image, video, and Android selected-media read permissions. iOS has `NSPhotoLibraryUsageDescription`. Native build and OS-version compatibility still need validation on actual Android and iOS devices.
- No MobileFaceNet checkpoint, visual-embedding model, or gallery-specific downloadable model has been added. The MobileFaceNet architecture alone does not establish a safe redistributable checkpoint; any checkpoint needs separate weight-license and preprocessing verification.

## Not implemented or verified

- Durable structured media index, automatic deletion/revocation reconciliation, media-library change listener, local SQLite schema, and processing checkpoints.
- Image quality scoring, pHash duplicate groups, visual embeddings, semantic/natural-language visual search, generated intelligent albums, and incremental Best Moments ranking.
- DBSCAN clustering, validated thresholds, user-directed cluster split/merge, contact-photo suggestions, and incremental cluster reclustering.
- AI tool registry integration for Gallery actions, video keyframe analysis, browser worker inference, and power/thermal-aware scheduling.
- Model bundle sizes, device latency, throughput, memory, battery, privacy-network audit, face-clustering evaluation, and actual-device platform tests.

No performance, accuracy, or cross-platform AI capability is claimed for these missing items. The existing Gallery continues to support its ordinary media and manual album features when inference is unavailable.

## Sources checked

- [`photo_manager` package and platform/permission documentation](https://pub.dev/packages/photo_manager)
- [`face_detection_tflite` package, runtime and model licensing notes](https://pub.dev/packages/face_detection_tflite)
- [Intel Open Model Zoo](https://github.com/openvinotoolkit/open_model_zoo)

