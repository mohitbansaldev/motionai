// win-48: Mohitflix method (manual chapters 22-24) and the recipe tools.
import 'package:flutter_test/flutter_test.dart';
import 'package:motionai/remote/manual.dart';
import 'package:motionai/remote/mcp_protocol.dart';
import 'package:motionai/remote/recipes.dart';

void main() {
  group('recipes (win-48)', () {
    test('chapters 22-24 are in the manual and findable', () {
      expect(Manual.section('22'), startsWith('## 22. The Mohitflix method'));
      expect(Manual.section('23'), startsWith('## 23. Visual library'));
      expect(Manual.section('24'), startsWith('## 24. Recipe packs'));
      expect(Manual.section('0'), contains('chapter 22'));
      expect(kMcpInstructions, contains('chapter 22'));
    });

    test('30 recipes parsed, 5 proven, every one has keywords', () {
      expect(Recipes.all.length, 30);
      final proven = {for (final r in Recipes.all) if (r.proven) r.id};
      expect(proven, containsAll(['quote_card', 'name_plate_round', 'sequential_map_fill', 'newspaper_markup', 'nested_hierarchy']));
      for (final r in Recipes.all) {
        expect(Recipes.keywords.containsKey(r.id), isTrue, reason: r.id);
        expect(r.spec, contains('## Assets'), reason: r.id);
        expect(r.useFor, isNotEmpty);
      }
      expect(Recipes.byId('QUOTE_CARD')!.id, 'quote_card');
      expect(Recipes.byId('nope'), isNull);
    });

    test('suggest picks the right recipe for typical lines', () {
      expect(Recipes.suggest('Attlee said in his statement that power will be transferred').first['id'], 'quote_card');
      expect(Recipes.suggest('Sindh, Punjab and Baluchistan provinces went to Pakistan').first['id'], 'sequential_map_fill');
      expect(Recipes.suggest('the Cabinet Mission plan had three levels: state, group and union').first['id'], 'nested_hierarchy');
      expect(Recipes.suggest('Congress and the Muslim League signed an agreement').map((m) => m['id']), contains('handshake_agreement'));
      expect(Recipes.suggest('zzz qqq'), isEmpty);
    });

    test('the tools are listed', () {
      for (final n in ['recipe_list', 'recipe_suggest', 'recipe_get']) {
        expect(kMcpToolNames, contains(n));
        expect(kMcpEditTools.contains(n), isFalse);
      }
    });
  });
}
