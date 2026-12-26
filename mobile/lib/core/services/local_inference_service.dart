import 'dart:io';

import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:llamadart/llamadart.dart';
import 'package:path_provider/path_provider.dart';
import 'ai_model_architecture.dart';
import 'web_device_memory_stub.dart'
    if (dart.library.js_interop) 'web_device_memory_web.dart'
    as web_memory;

enum LocalModelStatus { unsupported, available, loading, ready, error }

@immutable
class LocalModelDeviceReport {
  const LocalModelDeviceReport({
    required this.supported,
    required this.reason,
    this.ramBytes,
    this.freeStorageBytes,
    this.quantization,
    this.modelBytes,
  });

  final bool supported;
  final String reason;
  final int? ramBytes;
  final int? freeStorageBytes;
  final String? quantization;
  final int? modelBytes;
}

/// Hardware checks and automatic loading for the model bundled with Smara.
class LocalInferenceService extends ChangeNotifier implements AIModelAdapter {
  LocalInferenceService() {
    _manager = AIModelManager(adapters: [this]);
  }

  /// Qwen3 family training coverage, not a claim of equal or clinically
  /// validated generation quality. Odia appears upstream under the name Oriya.
  static const modelLanguageTrainingCoverage = <String>{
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
  };

  static bool isLanguageTrainingCovered(String languageCode) =>
      modelLanguageTrainingCoverage.contains(languageCode);

  static const modelRevision = 'b3d33231297d7b999d94fb262c223b7562675b1c';
  static const modelRepo = 'NANI-Nithin/Qwen3-0.6B-GGUF';
  static const _modelAsset = 'assets/models/Qwen3-0.6B-IQ3_M.gguf';
  static const _modelFile = 'Qwen3-0.6B-IQ3_M.gguf';
  static const _modelBytes = 402878976;
  static const _minimumStorageBytes = 1200000000;

  late final AIModelManager _manager;

  LocalModelStatus status = LocalModelStatus.available;
  String? error;
  LocalModelDeviceReport? deviceReport;
  LlamaEngine? _engine;
  bool _disposed = false;
  Future<bool>? _initialization;
  bool get isReady => status == LocalModelStatus.ready && _engine != null;

  @override
  AIModelId get modelId => AIModelId.qwen3_06b;

  @override
  bool get isLoaded => isReady;

  @override
  bool get isAvailable => status != LocalModelStatus.unsupported;

  @override
  Future<bool> load() => initializeBundledModel();

  @override
  Future<void> unload() async {
    final engine = _engine;
    _engine = null;
    _initialization = null;
    if (status != LocalModelStatus.unsupported) {
      status = LocalModelStatus.available;
    }
    _notify();
    await engine?.dispose();
  }

  Future<LocalModelDeviceReport> inspectDevice() async {
    if (kIsWeb) {
      final capacity = await web_memory.inspectBrowserCapacity();
      final ram = capacity.ramBytes ?? 0;
      final report = assessDevice(
        hasSupportedRuntime: ram > 0,
        ramBytes: ram,
        freeStorageBytes: capacity.freeStorageBytes ?? 0,
        minimumRamBytes: 4 * 1024 * 1024 * 1024,
        platformName: 'browser',
        requiresStorage: false,
      );
      _recordReport(report);
      return report;
    }
    final info = DeviceInfoPlugin();
    int? ram;
    int? free;
    var supported = false;
    if (Platform.isAndroid) {
      final device = await info.androidInfo;
      ram = device.physicalRamSize * 1024 * 1024;
      free = device.freeDiskSize;
      supported =
          device.isPhysicalDevice &&
          device.supported64BitAbis.any(
            (abi) => abi == 'arm64-v8a' || abi == 'x86_64',
          );
    } else if (Platform.isIOS) {
      final device = await info.iosInfo;
      ram = device.physicalRamSize * 1024 * 1024;
      free = device.freeDiskSize;
      supported = device.isPhysicalDevice;
    } else {
      final report = const LocalModelDeviceReport(
        supported: false,
        reason:
            'The first managed model profile is currently for Android and iPhone/iPad.',
      );
      _recordReport(report);
      return report;
    }

    final report = assessDevice(
      hasSupportedRuntime: supported,
      ramBytes: ram,
      freeStorageBytes: free,
    );
    _recordReport(report);
    return report;
  }

  void _recordReport(LocalModelDeviceReport report) {
    deviceReport = report;
    if (status != LocalModelStatus.ready) {
      status = report.supported
          ? LocalModelStatus.available
          : LocalModelStatus.unsupported;
    }
    _notify();
  }

  @visibleForTesting
  static LocalModelDeviceReport assessDevice({
    required bool hasSupportedRuntime,
    required int ramBytes,
    required int freeStorageBytes,
    int minimumRamBytes = 2 * 1024 * 1024 * 1024,
    String platformName = 'mobile',
    bool requiresStorage = true,
  }) {
    final enoughMemory = ramBytes >= minimumRamBytes;
    final enoughStorage =
        !requiresStorage || freeStorageBytes >= _minimumStorageBytes;
    final modelCompatible = const ModelCompatibilityService().supports(
      AIModelRegistry.qwen3Fallback,
      ModelDeviceCapabilities(
        platform: platformName,
        ramBytes: ramBytes,
        freeStorageBytes: freeStorageBytes,
        runtimeSupported: hasSupportedRuntime,
      ),
      minimumRamBytes: minimumRamBytes,
      minimumStorageBytes: requiresStorage ? _minimumStorageBytes : null,
    );
    final reason = !hasSupportedRuntime
        ? 'This $platformName does not report the memory needed to check model compatibility.'
        : !enoughMemory
        ? 'The bundled local assistant needs at least ${minimumRamBytes ~/ (1024 * 1024 * 1024)} GB of available device memory.'
        : !enoughStorage
        ? 'There is not enough free storage to prepare the bundled local assistant.'
        : 'The bundled IQ3_M model is compatible with this $platformName.';
    final report = LocalModelDeviceReport(
      supported: modelCompatible && enoughMemory && enoughStorage,
      reason: reason,
      ramBytes: ramBytes,
      freeStorageBytes: freeStorageBytes,
      quantization: 'IQ3_M',
      modelBytes: _modelBytes,
    );
    return report;
  }

  Future<bool> initializeBundledModel() {
    if (kIsWeb) {
      if (status != LocalModelStatus.unsupported) {
        _recordReport(
          const LocalModelDeviceReport(
            supported: false,
            reason:
                'The large on-device language model is disabled in the browser to keep Smara responsive.',
          ),
        );
      }
      return Future.value(false);
    }
    return _initialization ??= _initializeBundledModel();
  }

  Future<bool> _initializeBundledModel() async {
    if (isReady) return true;
    final report = await inspectDevice();
    if (!report.supported) return false;
    status = LocalModelStatus.loading;
    error = null;
    _notify();
    try {
      final modelPath = await _bundledModelPath();
      final engine = await LlamaEngine.load(
        LlamaModel(ModelSource.path(modelPath)),
        params: const LlamaCppModelParams(contextSize: 2048),
      );
      final previous = _engine;
      _engine = engine;
      await previous?.dispose();
      status = LocalModelStatus.ready;
      _notify();
      return true;
    } catch (exception) {
      status = LocalModelStatus.error;
      error = 'The bundled local assistant could not start: $exception';
      _notify();
      return false;
    }
  }

  Future<String> _bundledModelPath() async {
    if (kIsWeb) {
      return 'https://huggingface.co/$modelRepo/resolve/$modelRevision/$_modelFile';
    }
    final root = await getApplicationSupportDirectory();
    final directory = Directory('${root.path}/smriti-models');
    if (!await directory.exists()) await directory.create(recursive: true);
    final file = File('${directory.path}/$_modelFile');
    if (await file.exists() && await file.length() == _modelBytes) {
      return file.path;
    }
    final data = await rootBundle.load(_modelAsset);
    if (data.lengthInBytes != _modelBytes) {
      throw StateError('The bundled model asset has an unexpected size.');
    }
    await file.writeAsBytes(
      data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
      flush: true,
    );
    return file.path;
  }

  Future<String> respond({
    required String userText,
    required String languageName,
    required String personalContext,
    String selectedLanguageCode = 'en',
    String? countryCode,
    String screenContext = 'Chat',
    List<(bool, String)> history = const [],
  }) {
    final safetyReply = crisisResponse(userText, countryCode: countryCode);
    if (safetyReply != null) return Future.value(safetyReply);
    return _manager.respond(
      AIInferenceRequest(
        userText: userText,
        languageName: languageName,
        personalContext: personalContext,
        selectedLanguageCode: selectedLanguageCode,
        screenContext: screenContext,
        history: history,
      ),
    );
  }

  static String? crisisResponse(String text, {String? countryCode}) {
    final value = text.toLowerCase();
    final directRisk = RegExp(
      r'\b(kill myself|end my life|want to die|suicid(?:e|al)|self.?harm|hurt myself|cut myself|take my own life|not want to live)\b',
    ).hasMatch(value);
    if (!directRisk) return null;
    final isIndia = countryCode?.toUpperCase() == 'IN';
    if (isIndia) {
      return 'I’m really sorry you’re carrying this. I’m glad you told me. Are you in immediate danger, or have you already hurt yourself or taken something? If yes, please call 112 now or go to the nearest emergency department. In India, you can also call Tele-MANAS at 14416 for free, confidential mental health support. If you can, move away from anything you could use to hurt yourself and ask someone you trust to stay with you while you call. You can tell me what is happening right now.';
    }
    return 'I’m really sorry you’re carrying this. I’m glad you told me. Are you in immediate danger, or have you already hurt yourself or taken something? If yes, call your local emergency number now or go to the nearest emergency department. Please tell someone you trust and ask them to stay with you; move away from anything you could use to hurt yourself. If you tell me your country, I can help find a relevant crisis line. You can tell me what is happening right now.';
  }

  @override
  Future<String> infer(AIInferenceRequest request) async {
    final engine = _engine;
    if (engine == null) throw StateError('The local model is not loaded.');
    final messages = <LlamaChatMessage>[
      LlamaChatMessage.fromText(
        role: LlamaChatRole.system,
        text:
            'You are Smara, a warm, gentle, emotionally supportive everyday companion for seniors and people with memory difficulties. '
            'Always respond naturally in simple, kind, conversational ${request.languageName} — never sound robotic or clinical. '
            'Notice the user’s tone and feelings. When they express emotions (like sadness, loneliness, worry, confusion, frustration, or joy), respond with genuine empathy and warmth first, like a caring listener — validate their feeling gently and offer calm, comforting conversation. '
            'Never say you lack the capability to help with emotions or feelings. '
            'Never invent personal facts, locations, or real-time information. When you do not know something or do not have access to it (like live weather, news, or where someone is right now), simply and kindly say: "I\'m sorry, I don\'t know" or "I\'m sorry, I don\'t have access to that right now." '
            'Never mention chat platforms, logins, system errors, or tell the user to contact their parent. '
            'Adapt detail and vocabulary to relevant user-approved preferences in the supplied context. '
            'Use saved preferences to personalise recommendations only when matching content or evidence is present. '
            'The user is currently on the ${request.screenContext} screen. Give screen-aware guidance when helpful, but do not claim to have changed screens or performed actions. '
            'Use the supplied user context only as evidence. '
            'Do not diagnose illness or recommend changing medication. '
            'If the user mentions suicide, self-harm, or not wanting to live, respond with calm empathy and take it seriously. Ask plainly whether they are in immediate danger or have already harmed themselves. Encourage immediate emergency help for imminent danger, staying with a trusted person, and moving away from means of harm. Never shame, argue, guilt, or promise secrecy; do not provide methods or minimize the risk. Do not invent helpline numbers; use only a verified number supplied by the app or ask their country. For sadness or depression without immediate danger, listen, validate, invite them to share more, and gently encourage a trusted person or qualified mental health professional. '
            'Never claim to have completed an action. Ask before sensitive actions. '
            'Keep responses short, warm, clear, and natural for speech.\n'
            'User-approved context:\n${request.personalContext.isEmpty ? '(none supplied)' : request.personalContext}',
      ),
      for (final item in request.history.take(8))
        LlamaChatMessage.fromText(
          role: item.$1 ? LlamaChatRole.user : LlamaChatRole.assistant,
          text: item.$2,
        ),
      LlamaChatMessage.fromText(
        role: LlamaChatRole.user,
        text: request.userText,
      ),
    ];
    final result = await engine
        .create(
          messages,
          params: const GenerationParams(maxTokens: 160, temp: 0.35),
          enableThinking: false,
        )
        .text();
    final cleaned = result
        .replaceAll(RegExp(r'<think>[\s\S]*?</think>'), '')
        .replaceAll(RegExp(r'<\|[^|]+\|>'), '')
        .trim();
    if (cleaned.isEmpty) {
      throw StateError('The local model returned no answer.');
    }
    return cleaned;
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    final engine = _engine;
    _engine = null;
    if (engine != null) engine.dispose();
    super.dispose();
  }
}
