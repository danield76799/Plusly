/// Fuzzy zoeken: vindt ook woorden met typfouten en zonder accenten/umlauts.
/// Aangepast overgenomen uit A11Chats (AGPL-3.0).
library;

const _plain = {
  'ä': 'a', 'á': 'a', 'à': 'a', 'â': 'a', 'ã': 'a', 'å': 'a', 'ą': 'a',
  'ç': 'c', 'ć': 'c', 'č': 'c',
  'é': 'e', 'è': 'e', 'ê': 'e', 'ë': 'e', 'ę': 'e',
  'í': 'i', 'ì': 'i', 'î': 'i', 'ï': 'i', 'ı': 'i',
  'ñ': 'n', 'ń': 'n', 'ł': 'l', 'ğ': 'g',
  'ö': 'o', 'ó': 'o', 'ò': 'o', 'ô': 'o', 'õ': 'o', 'ø': 'o',
  'ß': 'ss', 'ś': 's', 'š': 's', 'ş': 's',
  'ü': 'u', 'ú': 'u', 'ù': 'u', 'û': 'u',
  'ý': 'y', 'ÿ': 'y', 'ź': 'z', 'ż': 'z', 'ž': 'z',
};
final _special = RegExp('[${_plain.keys.join()}]');
final _gap = RegExp(r'[^\p{L}\p{N}]+', unicode: true);

/// Normaliseert [s] naar kleine letters zonder diacritische tekens.
String foldSearchText(String s) =>
    s.toLowerCase().replaceAllMapped(_special, (m) => _plain[m[0]]!);

/// Voorbereide fuzzy-zoekopdracht. Alle zoekwoorden moeten voorkomen in
/// willekeurige volgorde, met beperkte tolerantie voor typfouten.
class FuzzyQuery {
  FuzzyQuery(String query)
    : words = [
        for (final w in foldSearchText(query).split(RegExp(r'\s+')))
          if (w.isNotEmpty) w,
      ];

  final List<String> words;

  /// Cache van reeds berekende afstanden per zoekwoord.
  final _known = <String, Map<String, int>>{};

  bool get isEmpty => words.isEmpty;

  /// Geeft null als [text] niet past, 0 bij een letterlijke match, of het
  /// totale aantal afwijkende tekens.
  int? score(String text) => scoreFolded(foldSearchText(text));

  /// Zelfde als [score] voor tekst die al door [foldSearchText] is gehaald.
  int? scoreFolded(String t) {
    if (words.isEmpty) return 0;
    List<String>? parts;
    var sum = 0;
    for (final w in words) {
      if (t.contains(w)) continue;
      final allowed = w.length < 4 || w.contains(RegExp(r'[0-9]'))
          ? 0
          : w.length < 8
          ? 1
          : 2;
      if (allowed == 0) return null;
      parts ??= t.split(_gap);
      final known = _known[w] ??= {};
      var best = allowed + 1;
      for (final p in parts) {
        if (p.length < w.length - allowed) continue;
        final d = known[p] ??= _distance(w, p, allowed) ?? allowed + 1;
        if (d < best) best = d;
        if (best == 1) break;
      }
      if (best > allowed) return null;
      sum += best;
    }
    return sum;
  }

  bool matches(String text) => score(text) != null;
}

/// Damerau-Levenshtein prefix-afstand (verwisselde buurletters tellen als 1 fout).
int? _distance(String a, String b, int max) {
  if (max < 1 || b.length < a.length - max) return null;
  if (b.length > a.length + max) b = b.substring(0, a.length + max);
  var before = <int>[];
  var last = [for (var j = 0; j <= b.length; j++) j];
  for (var i = 1; i <= a.length; i++) {
    final row = List.filled(b.length + 1, i);
    var least = i;
    for (var j = 1; j <= b.length; j++) {
      final same = a.codeUnitAt(i - 1) == b.codeUnitAt(j - 1);
      var v = last[j - 1] + (same ? 0 : 1);
      if (last[j] + 1 < v) v = last[j] + 1;
      if (row[j - 1] + 1 < v) v = row[j - 1] + 1;
      if (i > 1 &&
          j > 1 &&
          a.codeUnitAt(i - 1) == b.codeUnitAt(j - 2) &&
          a.codeUnitAt(i - 2) == b.codeUnitAt(j - 1)) {
        if (before[j - 2] + 1 < v) v = before[j - 2] + 1;
      }
      row[j] = v;
      if (v < least) least = v;
    }
    if (least > max) return null;
    before = last;
    last = row;
  }
  var best = last[b.length];
  for (var j = a.length - max; j < b.length; j++) {
    if (j >= 0 && last[j] < best) best = last[j];
  }
  return best <= max ? best : null;
}
