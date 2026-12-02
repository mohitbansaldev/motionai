// v4-ui: tiny fuzzy matcher shared by the command palette and the shortcut
// cheat sheet. Pure Dart (no Flutter imports) so it is easy to test.

/// Scores how well [query] matches [text]. Returns null when it does not
/// match at all; higher is better. Every space-separated term of [query]
/// must match: as a substring (best, earlier and on a word start is better)
/// or as letters in order ("dupl" and "dplc" both find "Duplicate layer").
int? mFuzzyScore(String query, String text) {
  final q = query.trim().toLowerCase();
  if (q.isEmpty) return 0;
  final t = text.toLowerCase();
  int total = 0;
  for (final term in q.split(RegExp(r'\s+'))) {
    if (term.isEmpty) continue;
    final s = _termScore(term, t);
    if (s == null) return null;
    total += s;
  }
  return total;
}

bool _wordStart(String t, int i) {
  if (i <= 0) return true;
  final p = t[i - 1];
  return p == ' ' || p == '_' || p == '-' || p == ':' || p == '/' || p == '(' || p == '.';
}

int? _termScore(String term, String t) {
  final at = t.indexOf(term);
  if (at >= 0) {
    // Prefer a hit on a word start anywhere in the text.
    int best = at;
    int from = at;
    while (from >= 0 && !_wordStart(t, from)) {
      from = t.indexOf(term, from + 1);
    }
    final onWord = from >= 0;
    if (onWord) best = from;
    final lengthPenalty = t.length > 80 ? 20 : t.length ~/ 4;
    return 1000 + (onWord ? 200 : 0) + (best == 0 ? 100 : 0) - (best > 60 ? 60 : best) - lengthPenalty;
  }
  // Letters in order.
  int ti = 0, score = 100, last = -2;
  for (int qi = 0; qi < term.length; qi++) {
    final ch = term[qi];
    final found = t.indexOf(ch, ti);
    if (found < 0) return null;
    if (found == last + 1) score += 8;
    if (_wordStart(t, found)) score += 12;
    final gap = found - ti;
    score -= gap > 10 ? 10 : gap;
    last = found;
    ti = found + 1;
  }
  return score;
}

/// Ranks [items] for [query]: best first, ties keep their original order.
/// With an empty query every item is returned in order.
List<T> mFuzzyRank<T>(String query, List<T> items, String Function(T item) textOf, {int limit = 0}) {
  if (query.trim().isEmpty) {
    return limit > 0 && items.length > limit ? items.sublist(0, limit) : List<T>.of(items);
  }
  final scored = <(int, int, T)>[];
  for (int i = 0; i < items.length; i++) {
    final s = mFuzzyScore(query, textOf(items[i]));
    if (s != null) scored.add((s, i, items[i]));
  }
  scored.sort((a, b) {
    final d = b.$1.compareTo(a.$1);
    return d != 0 ? d : a.$2.compareTo(b.$2);
  });
  final out = [for (final e in scored) e.$3];
  return limit > 0 && out.length > limit ? out.sublist(0, limit) : out;
}
