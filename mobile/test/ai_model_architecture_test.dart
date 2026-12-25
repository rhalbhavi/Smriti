import 'package:flutter_test/flutter_test.dart';
import 'package:smriti/core/services/ai_model_architecture.dart';

class _FakeAdapter implements AIModelAdapter {
  _FakeAdapter(this.modelId);

  @override
  final AIModelId modelId;
  final String response = 'local answer';
  bool loaded = false;
  int loadCount = 0;
  int unloadCount = 0;
  AIInferenceRequest? lastRequest;

  @override
  bool get isAvailable => true;

  @override
  bool get isLoaded => loaded;

  @override
  Future<bool> load() async {
    loadCount++;
    loaded = true;
    return true;
  }

  @override
  Future<String> infer(AIInferenceRequest request) async {
    lastRequest = request;
    return response;
  }

  @override
  Future<void> unload() async {
    unloadCount++;
    loaded = false;
  }
}

void main() {
  test(
    'routes to bundled model when preferred model assets are unavailable',
    () {
      final adapter = _FakeAdapter(AIModelId.qwen3_06b);
      final candidates = const AIModelRouter().routeCandidates(
        request: const AIInferenceRequest(
          userText: 'Hello',
          languageName: 'English',
          personalContext: '',
        ),
        adapters: [adapter],
      );

      expect(candidates, [AIModelId.qwen3_06b]);
      expect(const AIModelRegistry()[AIModelId.gemma4E4b].isBundled, isFalse);
      expect(const AIModelRegistry()[AIModelId.qwen35_4b].isBundled, isFalse);
    },
  );

  test(
    'manager keeps the same request context for the selected model',
    () async {
      final adapter = _FakeAdapter(AIModelId.qwen3_06b);
      final manager = AIModelManager(adapters: [adapter]);
      const request = AIInferenceRequest(
        userText: 'What about tomorrow?',
        languageName: 'Kannada',
        selectedLanguageCode: 'kn',
        personalContext: 'Prefers short replies.',
        history: [(true, 'Remind me to call Ravi on Friday.')],
      );

      expect(await manager.respond(request), 'local answer');
      expect(adapter.lastRequest, same(request));
      expect(adapter.loadCount, 1);
      expect(adapter.lastRequest?.history, request.history);
      expect(adapter.lastRequest?.personalContext, request.personalContext);
    },
  );

  test(
    'model manager reuses one loaded adapter for consecutive turns',
    () async {
      final adapter = _FakeAdapter(AIModelId.qwen3_06b);
      final manager = AIModelManager(adapters: [adapter]);
      const request = AIInferenceRequest(
        userText: 'Hi',
        languageName: 'English',
        personalContext: '',
      );

      await manager.respond(request);
      await manager.respond(request);

      expect(adapter.loadCount, 1);
      expect(adapter.unloadCount, 0);
    },
  );
}
