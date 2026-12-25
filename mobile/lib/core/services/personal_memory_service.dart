import '../models/personal_memory.dart';

enum PersonalMemoryIntentKind {
  none,
  review,
  remember,
  forget,
  decline,
  disable,
  enable,
}

class PersonalMemoryIntent {
  const PersonalMemoryIntent(
    this.kind, {
    this.content = '',
    this.topic = 'other',
  });

  final PersonalMemoryIntentKind kind;
  final String content;
  final String topic;
}

/// Explicit, user-directed memory operations. Ordinary conversation is never
/// silently promoted into long-term memory.
class PersonalMemoryService {
  const PersonalMemoryService();

  PersonalMemoryIntent parse(String input) {
    final text = input.trim();
    final lower = text.toLowerCase();
    if (RegExp(
      r'\b(what do you remember about me|what have you remembered|show my saved memories)\b',
    ).hasMatch(lower)) {
      return const PersonalMemoryIntent(PersonalMemoryIntentKind.review);
    }
    if (RegExp(
      r'\b(don.t remember anything|stop remembering|turn off memory|disable memory)\b',
    ).hasMatch(lower)) {
      return const PersonalMemoryIntent(PersonalMemoryIntentKind.disable);
    }
    if (RegExp(
      r'\b(start remembering|turn on memory|enable memory)\b',
    ).hasMatch(lower)) {
      return const PersonalMemoryIntent(PersonalMemoryIntentKind.enable);
    }
    if (RegExp(
      r'\b(don.t remember that|do not remember that|don.t save that|don.t keep that)\b',
    ).hasMatch(lower)) {
      return const PersonalMemoryIntent(PersonalMemoryIntentKind.decline);
    }
    final forget = RegExp(
      r'^(?:please\s+)?(?:forget|remove|delete)\s+(?:what i told you about\s+)?(.+)$',
      caseSensitive: false,
    ).firstMatch(text);
    if (forget != null) {
      final target = forget.group(1)!.trim().replaceAll(RegExp(r'[.!?]+$'), '');
      return PersonalMemoryIntent(
        PersonalMemoryIntentKind.forget,
        content: target,
        topic: _topic(target),
      );
    }

    String? content;
    final remember = RegExp(
      r'^(?:please\s+)?remember\s+(?:that\s+)?(.+)$',
      caseSensitive: false,
    ).firstMatch(text);
    if (remember != null) {
      content = remember.group(1)!.trim().replaceAll(RegExp(r'[.!?]+$'), '');
    } else if (!_isHypothetical(lower) &&
        RegExp(
          r'\b(i (?:really )?(?:enjoy|prefer|love)|i (?:do not|don.t|dont) like .+ anymore|i no longer like .+|my favourite|my favorite)\b',
        ).hasMatch(lower)) {
      content = text.replaceAll(RegExp(r'[.!?]+$'), '');
    } else if (RegExp(r"\bthat.s my .+ not my .+\b").hasMatch(lower)) {
      content = text.replaceAll(RegExp(r'[.!?]+$'), '');
    }
    if (content == null || content.trim().isEmpty) {
      return const PersonalMemoryIntent(PersonalMemoryIntentKind.none);
    }
    if (RegExp(
      r'\b(if|what if|suppose|imagine|hypothetically|would i)\b',
    ).hasMatch(content.toLowerCase())) {
      return const PersonalMemoryIntent(PersonalMemoryIntentKind.none);
    }
    return PersonalMemoryIntent(
      PersonalMemoryIntentKind.remember,
      content: content,
      topic: _topic(content),
    );
  }

  List<PersonalMemory> retrieve(
    String query,
    List<PersonalMemory> memories, {
    int limit = 5,
  }) {
    final words = _terms(query);
    if (words.isEmpty) return const [];
    final ranked =
        memories
            .map((memory) {
              final memoryWords = _terms('${memory.topic} ${memory.content}');
              final score = words.intersection(memoryWords).length;
              return (memory: memory, score: score);
            })
            .where((item) => item.score > 0)
            .toList()
          ..sort((a, b) => b.score.compareTo(a.score));
    return ranked.take(limit).map((item) => item.memory).toList();
  }

  List<PersonalMemory> matchesForDeletion(
    String query,
    List<PersonalMemory> memories,
  ) {
    if (RegExp(
      r'^(?:everything|all my memories|all memories)$',
      caseSensitive: false,
    ).hasMatch(query.trim())) {
      return List.of(memories);
    }
    return retrieve(query, memories, limit: memories.length);
  }

  PersonalMemory? duplicateOrContradiction(
    PersonalMemory candidate,
    List<PersonalMemory> memories,
  ) {
    final candidateWords = _terms(candidate.content);
    if (candidateWords.isEmpty) return null;
    for (final memory in memories) {
      if (memory.topic != candidate.topic) continue;
      final rejectedRelation = RegExp(
        r'not my\s+(\w+)',
        caseSensitive: false,
      ).firstMatch(candidate.content)?.group(1);
      if (rejectedRelation != null &&
          memory.content.toLowerCase().contains(
            rejectedRelation.toLowerCase(),
          )) {
        return memory;
      }
      final words = _terms(memory.content);
      final shared = candidateWords.intersection(words).length;
      final denominator = candidateWords.union(words).length;
      if (denominator > 0 &&
          (shared / denominator >= .55 ||
              memory.content.toLowerCase() ==
                  candidate.content.toLowerCase())) {
        return memory;
      }
    }
    return null;
  }

  String contentAfterCorrection(
    PersonalMemory candidate,
    PersonalMemory existing,
  ) {
    final relation = RegExp(
      r"that(?:'s| is) my\s+(\w+).*?not my\s+(\w+)",
      caseSensitive: false,
    ).firstMatch(candidate.content);
    if (relation == null) return candidate.content;
    final accepted = relation.group(1)!;
    final rejected = relation.group(2)!;
    return existing.content.replaceAll(
      RegExp('\\b${RegExp.escape(rejected)}\\b', caseSensitive: false),
      accepted,
    );
  }

  String formatReview(List<PersonalMemory> memories) {
    if (memories.isEmpty) {
      return 'I do not have any saved personal memories yet.';
    }
    final lines = memories.take(12).map((item) => '• ${item.content}');
    return 'Here are the details you asked me to remember:\n${lines.join('\n')}';
  }

  Set<String> _terms(String value) => value
      .toLowerCase()
      .split(RegExp(r'[^\p{L}\p{N}]+', unicode: true))
      .where((word) => word.length > 2 && !_stopWords.contains(word))
      .toSet();

  String _topic(String value) {
    final folded = value.toLowerCase();
    if (RegExp(
      r'\b(explain|explanation|simple|simpler|detailed|brief|short answer|speak|speech|voice|slow|fast|language)\b',
    ).hasMatch(folded)) {
      return 'communication';
    }
    if (RegExp(
      r'\b(like|love|enjoy|prefer|favorite|favourite|music|artist|song|genre)\b',
    ).hasMatch(folded)) {
      return 'preference';
    }
    if (RegExp(
      r'\b(nephew|niece|grandson|granddaughter|daughter|son|wife|husband|friend|sister|brother|mother|father)\b',
    ).hasMatch(folded)) {
      return 'relationship';
    }
    if (RegExp(
      r'\b(every morning|every day|routine|usually|always)\b',
    ).hasMatch(folded)) {
      return 'routine';
    }
    if (RegExp(
      r'\b(gardening|hobby|interest|enjoy|collect|paint|read)\b',
    ).hasMatch(folded)) {
      return 'interest';
    }
    return 'personal';
  }

  bool _isHypothetical(String text) => RegExp(
    r'\b(if|what if|suppose|imagine|hypothetically|would i)\b',
  ).hasMatch(text);

  static const _stopWords = {
    'about',
    'that',
    'this',
    'what',
    'when',
    'where',
    'which',
    'with',
    'from',
    'have',
    'told',
    'tell',
    'remember',
    'forget',
    'remove',
    'delete',
    'please',
    'you',
    'your',
    'was',
    'were',
    'the',
    'and',
    'but',
    'not',
    'for',
    'its',
    'my',
    'our',
    'his',
    'her',
    'they',
    'them',
    'then',
    'than',
    'anymore',
  };
}
