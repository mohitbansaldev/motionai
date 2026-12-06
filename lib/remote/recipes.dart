// win-48: Mohitflix recipe packs (manual chapter 24) for the MCP tools
// recipe_list, recipe_suggest and recipe_get.
//
// The spec text of every recipe is embedded in the manual (chapter 24), so the
// list, the suggestions and the spec work without any folder. The reference
// frames (ref/strip.jpg, ref/key.jpg), recipe.json and proof.jpg live on the PC
// in Documents/MotionAI_Flow/styles/recipes/<id>/ and are added by recipe_get
// when present.
//
// PURE DART: no Flutter imports.

import 'manual_text.dart';

class RecipeInfo {
  final String id;
  final String number; // e.g. "24.4"
  final String useFor;
  final bool proven;
  final String spec;
  const RecipeInfo(this.id, this.number, this.useFor, this.proven, this.spec);

  Map<String, dynamic> toJson() => {'id': id, 'use_for': useFor, 'status': proven ? 'proven' : 'spec + reference frames'};
}

class Recipes {
  /// Folder of the packs, relative to Documents.
  static const String folder = 'MotionAI_Flow/styles/recipes';

  static final List<RecipeInfo> all = parse(kManual);

  /// Recipes of manual chapter 24: headings "### 24.N <id>" whose body has "**Use for:**".
  static List<RecipeInfo> parse(String text) {
    final out = <RecipeInfo>[];
    final ch = text.indexOf('\n## 24.');
    if (ch < 0) return out;
    var end = text.indexOf('\n## ', ch + 5);
    if (end < 0) end = text.length;
    final body = text.substring(ch, end);
    final heads = RegExp(r'^### (24\.\d+) ([a-z0-9_]+)\s*$', multiLine: true).allMatches(body).toList();
    for (var i = 0; i < heads.length; i++) {
      final h = heads[i];
      final stop = i + 1 < heads.length ? heads[i + 1].start : body.length;
      final spec = body.substring(h.start, stop).trim();
      final use = RegExp(r'\*\*Use for:\*\*\s*(.+)').firstMatch(spec)?.group(1)?.trim();
      if (use == null) continue;
      out.add(RecipeInfo(h.group(2)!, h.group(1)!, use, spec.contains('Proven recipe'), spec));
    }
    return out;
  }

  static RecipeInfo? byId(String id) {
    final q = id.trim().toLowerCase();
    for (final r in all) {
      if (r.id == q) return r;
    }
    return null;
  }

  /// Words (English + Hinglish) that point at each recipe. Matched as substrings of the lower-cased line.
  static const Map<String, List<String>> keywords = {
    'quote_card': ['said', 'says', 'statement', 'quote', 'announced', 'speech', 'kaha', 'bola', 'broadcast', 'declared', 'words'],
    'name_plate_round': ['who was', 'named', 'prime minister', 'viceroy', 'leader', 'president', 'minister', 'introduc', 'naam'],
    'emblem_head': ['party', 'congress', 'league', 'side', 'community', 'blame', 'hindu', 'muslim', 'sikh', 'dal'],
    'slot_counter_throne': ['seats', 'won', 'result', 'jeet', 'majority', 'seat'],
    'growth_bars': ['grew', 'increase', 'crore', 'lakh', 'rise', 'badh', 'growth', 'more than', 'doubled'],
    'icon_criteria_row': ['condition', 'only those', 'educated', 'tax', 'land owner', 'criteria', 'types of', 'shart'],
    'party_vote_row': ['election', 'vote', 'voting', 'ballot', 'chunav', 'polls'],
    'nested_hierarchy': ['plan', 'level', 'group', 'union', 'structure', 'system', 'grouping', 'cabinet mission', 'central'],
    'handshake_agreement': ['agree', 'agreement', 'deal', 'treaty', 'samjhauta', 'decision', 'pact', 'accepted'],
    'tv_wall_keyword': ['news', 'report', 'media', 'khabar', 'headlines', 'everyone was talking'],
    'sequential_map_fill': ['province', 'states', 'sindh', 'punjab', 'baluchistan', 'bengal', 'assam', 'regions', 'districts', 'pradesh'],
    'neon_border_draw': ['border', 'radcliffe', 'boundary', 'line was drawn', 'seema', 'demarcat'],
    'flag_in_shape_split': ['country', 'two countries', 'born', 'new nation', 'independence', 'pakistan', 'split', 'desh'],
    'map_on_desk': ['map', 'drawn on', 'paper', 'desk', 'drafted', 'naksha'],
    'source_stack': ['sources', 'historians', 'records', 'many books', 'according to many', 'documents'],
    'newspaper_markup': ['newspaper', 'article', 'according to', 'reported', 'akhbar', 'page', 'source'],
    'burn_through': ['violence', 'riot', 'killed', 'fire', 'burn', 'massacre', 'dange', 'maare', 'blood'],
    'text_window_title': ['august', '1947', 'freedom', 'azadi', 'title', 'date', 'day'],
    'decode_caption': ['riots', 'killing', 'assault', 'horror', 'attack', 'murder'],
    'crown_power': ['power', 'ruler', 'governor-general', 'governor general', 'head of', 'throne', 'kursi', 'took charge', 'satta'],
    'bulb_ideology': ['idea', 'ideology', 'secular', 'belief', 'vichar', 'vision', 'dream'],
    'dot_grid_share': ['percent', '%', 'share', 'out of 100', 'minority', 'majority', 'population'],
    'timeline_bar': ['year', 'period', 'era', 'decade', 'century', 'saal', 'in 19', 'in 18'],
    'person_pins_on_map': ['across', 'everywhere', 'candidates', 'many places', 'all over', 'har jagah'],
    'ship_route_title': ['came', 'arrived', 'ships', 'sea', 'trade', 'east india company', 'aaye'],
    'right_or_wrong_question': ['right or wrong', 'question', 'why', 'kyun', 'sahi', 'galat', 'kya yeh'],
    'portrait_collage_names': ['leaders', 'gandhi', 'nehru', 'patel', 'bose', 'jinnah', 'together', 'neta'],
    'photo_card_on_map': ['building', 'house', 'city', 'street', 'mohalla', 'ghar', 'shahar'],
    'backlit_door_reveal': ['born', 'birth', 'childhood', 'early life', 'family', 'janm', 'paida'],
    'split_province': ['divided', 'partition of', 'two parts', 'east and west', 'east bengal', 'west bengal', 'bant', 'tukde'],
  };

  /// The best [n] recipes for a script line: keyword hits, then words shared with "Use for".
  static List<Map<String, dynamic>> suggest(String line, {int n = 3}) {
    final q = ' ${line.toLowerCase()} ';
    final words = {for (final w in q.split(RegExp(r'[^a-z0-9%]+'))) if (w.length > 3) w};
    final scored = <MapEntry<RecipeInfo, double>>[];
    for (final r in all) {
      var s = 0.0;
      for (final k in keywords[r.id] ?? const <String>[]) {
        if (q.contains(k)) s += 2;
      }
      final use = r.useFor.toLowerCase();
      for (final w in words) {
        if (use.contains(w)) s += 0.5;
      }
      if (s <= 0) continue;
      if (r.proven) s += 0.25;
      scored.add(MapEntry(r, s));
    }
    scored.sort((a, b) => b.value.compareTo(a.value));
    return [
      for (final e in scored.take(n.clamp(1, 10)))
        {...e.key.toJson(), 'score': double.parse(e.value.toStringAsFixed(2))},
    ];
  }
}
