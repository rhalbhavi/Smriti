import 'package:flutter_test/flutter_test.dart';
import 'package:smriti/core/services/local_inference_service.dart';

void main() {
  test('selects the compact model on lower-memory supported phones', () {
    final report = LocalInferenceService.assessDevice(
      hasSupportedRuntime: true,
      ramBytes: 2 * 1024 * 1024 * 1024,
      freeStorageBytes: 2 * 1024 * 1024 * 1024,
    );
    expect(report.supported, isTrue);
    expect(report.quantization, 'IQ3_M');
    expect(report.modelBytes, lessThan(500000000));
  });

  test(
    'uses the single bundled quantization across supported phone memory',
    () {
      final report = LocalInferenceService.assessDevice(
        hasSupportedRuntime: true,
        ramBytes: 4 * 1024 * 1024 * 1024,
        freeStorageBytes: 2 * 1024 * 1024 * 1024,
      );
      expect(report.quantization, 'IQ3_M');
      expect(report.modelBytes, 402878976);
    },
  );

  test('requires more reported memory for browser inference', () {
    expect(
      LocalInferenceService.assessDevice(
        hasSupportedRuntime: true,
        ramBytes: 4 * 1024 * 1024 * 1024,
        freeStorageBytes: 2 * 1024 * 1024 * 1024,
        minimumRamBytes: 4 * 1024 * 1024 * 1024,
        platformName: 'browser',
      ).supported,
      isTrue,
    );
    expect(
      LocalInferenceService.assessDevice(
        hasSupportedRuntime: true,
        ramBytes: 2 * 1024 * 1024 * 1024,
        freeStorageBytes: 2 * 1024 * 1024 * 1024,
        minimumRamBytes: 4 * 1024 * 1024 * 1024,
        platformName: 'browser',
      ).supported,
      isFalse,
    );
  });

  test('does not treat browser cache quota as required model storage', () {
    final report = LocalInferenceService.assessDevice(
      hasSupportedRuntime: true,
      ramBytes: 8 * 1024 * 1024 * 1024,
      freeStorageBytes: 200 * 1024 * 1024,
      minimumRamBytes: 4 * 1024 * 1024 * 1024,
      platformName: 'browser',
      requiresStorage: false,
    );
    expect(report.supported, isTrue);
  });

  test('refuses unsupported runtime, low memory, and low free storage', () {
    expect(
      LocalInferenceService.assessDevice(
        hasSupportedRuntime: false,
        ramBytes: 8 * 1024 * 1024 * 1024,
        freeStorageBytes: 2 * 1024 * 1024 * 1024,
      ).supported,
      isFalse,
    );
    expect(
      LocalInferenceService.assessDevice(
        hasSupportedRuntime: true,
        ramBytes: 1536 * 1024 * 1024,
        freeStorageBytes: 2 * 1024 * 1024 * 1024,
      ).supported,
      isFalse,
    );
    expect(
      LocalInferenceService.assessDevice(
        hasSupportedRuntime: true,
        ramBytes: 4 * 1024 * 1024 * 1024,
        freeStorageBytes: 800 * 1024 * 1024,
      ).supported,
      isFalse,
    );
  });

  test('declares only upstream-listed Smriti language coverage', () {
    for (final language in const [
      'en',
      'hi',
      'bn',
      'te',
      'mr',
      'ta',
      'ur',
      'gu',
      'kn',
      'ml',
      'pa',
      'or',
      'as',
    ]) {
      expect(LocalInferenceService.isLanguageTrainingCovered(language), isTrue);
    }
    expect(LocalInferenceService.isLanguageTrainingCovered('es'), isFalse);
    expect(LocalInferenceService.isLanguageTrainingCovered('fr'), isFalse);
  });
}
