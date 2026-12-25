import 'dart:async';

import 'package:flutter/foundation.dart';

enum AIModelId { gemma4E4b, qwen35_4b, qwen3_06b }

enum AIModelFormat { liteRtLm, gguf }

enum AIRequestCategory {
  conversation,
  generalQuestion,
  multilingual,
  reasoning,
  structuredAction,
}

@immutable
class AIModelDescriptor {
  const AIModelDescriptor({
    required this.id,
    required this.name,
    required this.format,
    required this.assetPath,
    required this.isBundled,
    this.assetBytes,
  });

  final AIModelId id;
  final String name;
  final AIModelFormat format;
  final String assetPath;
  final bool isBundled;
  final int? assetBytes;
}

class AIModelRegistry {
  const AIModelRegistry();

  static const qwen3Fallback = AIModelDescriptor(
    id: AIModelId.qwen3_06b,
    name: 'Qwen3 0.6B',
    format: AIModelFormat.gguf,
    assetPath: 'assets/models/Qwen3-0.6B-IQ3_M.gguf',
    isBundled: true,
    assetBytes: 402878976,
  );

  static const models = <AIModelDescriptor>[
    AIModelDescriptor(
      id: AIModelId.gemma4E4b,
      name: 'Gemma 4 E4B',
      format: AIModelFormat.liteRtLm,
      assetPath: 'assets/models/gemma-4-E4B-it.litertlm',
      isBundled: false,
    ),
    AIModelDescriptor(
      id: AIModelId.qwen35_4b,
      name: 'Qwen3.5 4B',
      format: AIModelFormat.gguf,
      assetPath: 'assets/models/Qwen3.5-4B-Q4_K_M.gguf',
      isBundled: false,
    ),
    qwen3Fallback,
  ];

  AIModelDescriptor operator [](AIModelId id) =>
      models.firstWhere((model) => model.id == id);
}

class AIInferenceRequest {
  const AIInferenceRequest({
    required this.userText,
    required this.languageName,
    required this.personalContext,
    this.screenContext = 'Chat',
    this.history = const [],
    this.selectedLanguageCode = 'en',
    this.detectedLanguageCode,
    this.isCodeMixed = false,
    this.category = AIRequestCategory.conversation,
  });

  final String userText;
  final String languageName;
  final String personalContext;
  final String screenContext;
  final List<(bool, String)> history;
  final String selectedLanguageCode;
  final String? detectedLanguageCode;
  final bool isCodeMixed;
  final AIRequestCategory category;
}

@immutable
class AIModelBenchmarkScore {
  const AIModelBenchmarkScore({
    required this.model,
    required this.category,
    required this.languageCode,
    required this.isCodeMixed,
    required this.score,
  });

  final AIModelId model;
  final AIRequestCategory category;
  final String languageCode;
  final bool isCodeMixed;
  final double score;
}

abstract interface class AIModelAdapter {
  AIModelId get modelId;
  bool get isLoaded;
  bool get isAvailable;
  Future<bool> load();
  Future<String> infer(AIInferenceRequest request);
  Future<void> unload();
}

/// Keeps the desired primary and fallback order separate from model code.
class ModelConfigurationService {
  const ModelConfigurationService({this.benchmarkScores = const []});

  final List<AIModelBenchmarkScore> benchmarkScores;

  AIModelId get primaryModel => AIModelId.gemma4E4b;

  List<AIModelId> get fallbackOrder => const [
    AIModelId.gemma4E4b,
    AIModelId.qwen35_4b,
    AIModelId.qwen3_06b,
  ];

  /// A route is enabled only after a matching Smriti-specific score exists.
  double? validatedScore({
    required AIModelId model,
    required AIRequestCategory category,
    required String languageCode,
    required bool isCodeMixed,
  }) {
    for (final score in benchmarkScores) {
      if (score.model == model &&
          score.category == category &&
          score.languageCode == languageCode &&
          score.isCodeMixed == isCodeMixed) {
        return score.score;
      }
    }
    return null;
  }
}

class AIModelRouter {
  const AIModelRouter({
    this.registry = const AIModelRegistry(),
    this.configuration = const ModelConfigurationService(),
  });

  final AIModelRegistry registry;
  final ModelConfigurationService configuration;

  List<AIModelId> routeCandidates({
    required AIInferenceRequest request,
    required Iterable<AIModelAdapter> adapters,
    AIModelId? activeModel,
  }) {
    final available = {
      for (final adapter in adapters)
        if (adapter.isAvailable && registry[adapter.modelId].isBundled)
          adapter.modelId,
    };
    if (available.isEmpty) return const [];

    // Keep the loaded model across ordinary turns. Route to another model only
    // when an evaluated model has a measurable advantage for this request.
    if (activeModel != null && available.contains(activeModel)) {
      final activeScore = configuration.validatedScore(
        model: activeModel,
        category: request.category,
        languageCode:
            request.detectedLanguageCode ?? request.selectedLanguageCode,
        isCodeMixed: request.isCodeMixed,
      );
      final bestAlternative =
          available
              .where((id) => id != activeModel)
              .map(
                (id) => (
                  id,
                  score: configuration.validatedScore(
                    model: id,
                    category: request.category,
                    languageCode:
                        request.detectedLanguageCode ??
                        request.selectedLanguageCode,
                    isCodeMixed: request.isCodeMixed,
                  ),
                ),
              )
              .where((item) => item.score != null)
              .toList()
            ..sort((a, b) => b.score!.compareTo(a.score!));
      if (bestAlternative.isEmpty ||
          activeScore != null &&
              bestAlternative.first.score! <= activeScore + 0.03) {
        return [activeModel, ..._fallbacks(available, excluding: activeModel)];
      }
    }

    final measured =
        available
            .map(
              (id) => (
                id,
                score: configuration.validatedScore(
                  model: id,
                  category: request.category,
                  languageCode:
                      request.detectedLanguageCode ??
                      request.selectedLanguageCode,
                  isCodeMixed: request.isCodeMixed,
                ),
              ),
            )
            .where((item) => item.score != null)
            .toList()
          ..sort((a, b) => b.score!.compareTo(a.score!));
    final preferred = measured.isNotEmpty
        ? measured.map((item) => item.$1)
        : configuration.fallbackOrder;
    return {
      ...preferred.where(available.contains),
      ..._fallbacks(available, excluding: null),
    }.toList();
  }

  List<AIModelId> _fallbacks(
    Set<AIModelId> available, {
    required AIModelId? excluding,
  }) => [
    for (final id in configuration.fallbackOrder)
      if (available.contains(id) && id != excluding) id,
  ];
}

@immutable
class ModelDeviceCapabilities {
  const ModelDeviceCapabilities({
    required this.platform,
    required this.ramBytes,
    required this.freeStorageBytes,
    required this.runtimeSupported,
  });

  final String platform;
  final int ramBytes;
  final int freeStorageBytes;
  final bool runtimeSupported;
}

class ModelCompatibilityService {
  const ModelCompatibilityService();

  bool supports(
    AIModelDescriptor model,
    ModelDeviceCapabilities device, {
    required int minimumRamBytes,
    int? minimumStorageBytes,
  }) =>
      model.isBundled &&
      device.runtimeSupported &&
      device.ramBytes >= minimumRamBytes &&
      (minimumStorageBytes == null ||
          device.freeStorageBytes >= minimumStorageBytes);
}

class ModelPerformanceMonitor {
  final Map<AIModelId, List<Duration>> _successes = {};
  final Map<AIModelId, int> _failures = {};

  void recordSuccess(AIModelId model, Duration elapsed) {
    (_successes[model] ??= []).add(elapsed);
  }

  void recordFailure(AIModelId model) {
    _failures.update(model, (count) => count + 1, ifAbsent: () => 1);
  }

  Duration? averageLatency(AIModelId model) {
    final values = _successes[model];
    if (values == null || values.isEmpty) return null;
    return Duration(
      microseconds:
          values.fold<int>(0, (total, value) => total + value.inMicroseconds) ~/
          values.length,
    );
  }

  int failures(AIModelId model) => _failures[model] ?? 0;
}

@immutable
class AIModelBenchmarkCase {
  const AIModelBenchmarkCase({
    required this.id,
    required this.request,
    required this.scoreResponse,
  });

  final String id;
  final AIInferenceRequest request;
  final double Function(String response) scoreResponse;
}

@immutable
class AIModelBenchmarkReport {
  const AIModelBenchmarkReport({
    required this.model,
    required this.scores,
    required this.averageLatency,
    required this.caseLatencies,
    required this.failures,
  });

  final AIModelId model;
  final List<AIModelBenchmarkScore> scores;
  final Duration? averageLatency;
  final Map<String, Duration> caseLatencies;
  final int failures;
}

/// Runs the same request cases against any adapter and returns comparable
/// per-language/category scores. It does not invent scores when cases fail.
class AIModelBenchmarkRunner {
  const AIModelBenchmarkRunner();

  Future<AIModelBenchmarkReport> run({
    required AIModelAdapter adapter,
    required List<AIModelBenchmarkCase> cases,
  }) async {
    if (!adapter.isLoaded && !await adapter.load()) {
      throw StateError('Could not load ${adapter.modelId} for benchmarking.');
    }
    final observations = <({AIModelBenchmarkCase test, double score})>[];
    final latencies = <String, Duration>{};
    var failures = 0;
    for (final test in cases) {
      final started = DateTime.now();
      try {
        final response = await adapter.infer(test.request);
        latencies[test.id] = DateTime.now().difference(started);
        observations.add((test: test, score: test.scoreResponse(response)));
      } catch (_) {
        failures++;
      }
    }
    final groups = <(AIRequestCategory, String, bool), List<double>>{};
    for (final observation in observations) {
      final request = observation.test.request;
      final language =
          request.detectedLanguageCode ?? request.selectedLanguageCode;
      (groups[(request.category, language, request.isCodeMixed)] ??= []).add(
        observation.score,
      );
    }
    final scores = [
      for (final group in groups.entries)
        AIModelBenchmarkScore(
          model: adapter.modelId,
          category: group.key.$1,
          languageCode: group.key.$2,
          isCodeMixed: group.key.$3,
          score: group.value.reduce((a, b) => a + b) / group.value.length,
        ),
    ];
    final values = latencies.values;
    final average = values.isEmpty
        ? null
        : Duration(
            microseconds:
                values.fold<int>(
                  0,
                  (total, value) => total + value.inMicroseconds,
                ) ~/
                values.length,
          );
    return AIModelBenchmarkReport(
      model: adapter.modelId,
      scores: scores,
      averageLatency: average,
      caseLatencies: latencies,
      failures: failures,
    );
  }
}

class ModelLoadingService {
  ModelLoadingService(Iterable<AIModelAdapter> adapters)
    : _adapters = {for (final adapter in adapters) adapter.modelId: adapter};

  final Map<AIModelId, AIModelAdapter> _adapters;
  AIModelId? _activeModel;
  Future<void> _switchQueue = Future<void>.value();

  AIModelId? get activeModel => _activeModel;
  Iterable<AIModelAdapter> get adapters => _adapters.values;

  Future<AIModelAdapter?> activate(AIModelId id) async {
    final result = Completer<AIModelAdapter?>();
    _switchQueue = _switchQueue.then((_) async {
      try {
        final next = _adapters[id];
        if (next == null || !next.isAvailable) {
          result.complete(null);
          return;
        }
        if (_activeModel == id && next.isLoaded) {
          result.complete(next);
          return;
        }
        final previous = _activeModel == null ? null : _adapters[_activeModel];
        if (previous != null && previous.modelId != id) {
          await previous.unload();
          _activeModel = null;
        }
        if (!next.isLoaded && !await next.load()) {
          result.complete(null);
          return;
        }
        _activeModel = id;
        result.complete(next);
      } catch (error, stack) {
        result.completeError(error, stack);
      }
    });
    return result.future;
  }
}

class AIModelManager {
  AIModelManager({
    required Iterable<AIModelAdapter> adapters,
    this.router = const AIModelRouter(),
    this.performance = ModelPerformanceMonitor.new,
  }) : loading = ModelLoadingService(adapters);

  final AIModelRouter router;
  final ModelLoadingService loading;
  final ModelPerformanceMonitor Function() performance;
  final Map<AIModelId, ModelPerformanceMonitor> _monitors = {};
  Future<void> _inferenceQueue = Future<void>.value();

  Future<String> respond(AIInferenceRequest request) {
    final result = Completer<String>();
    _inferenceQueue = _inferenceQueue.then((_) async {
      try {
        final candidates = router.routeCandidates(
          request: request,
          adapters: loading.adapters,
          activeModel: loading.activeModel,
        );
        Object? lastError;
        for (final id in candidates) {
          try {
            final adapter = await loading.activate(id);
            if (adapter == null) continue;
            final started = DateTime.now();
            final reply = await adapter.infer(request);
            _monitorFor(
              id,
            ).recordSuccess(id, DateTime.now().difference(started));
            result.complete(reply);
            return;
          } catch (error) {
            lastError = error;
            _monitorFor(id).recordFailure(id);
          }
        }
        throw StateError('No compatible local model could answer: $lastError');
      } catch (error, stack) {
        result.completeError(error, stack);
      }
    });
    return result.future;
  }

  ModelPerformanceMonitor _monitorFor(AIModelId id) =>
      _monitors.putIfAbsent(id, performance);
}
