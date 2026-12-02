import '../model/anim_modifiers.dart';
import '../model/anim_prop.dart';
import '../model/project.dart';

/// v4-anim: resolves `link` modifiers (a property following another layer's
/// property). A link stores the source as layer id + property name; the
/// source object is looked up here, where the composition is known.
class AnimLinks {
  /// Transform properties of [owner] (a layer id, or "camera"); null when missing.
  static Map<String, AnimProp>? propsOf(Composition comp, String owner) =>
      owner == 'camera' ? comp.camera.props : comp.layerById(owner)?.props;

  /// Every animatable property of [comp] (camera, layers, effects, masks).
  static Iterable<AnimProp> allProps(Composition comp) sync* {
    yield* comp.camera.props.values;
    for (final l in comp.layers) {
      yield* l.props.values;
      for (final e in l.effects) {
        yield* e.params.values;
      }
      for (final m in l.masks) {
        yield* m.props.values;
      }
    }
  }

  /// Points every link in [comp] at its source (null when the source is gone:
  /// the property then keeps its own value).
  static void bind(Composition comp) {
    for (final p in allProps(comp)) {
      final ms = p.modifiers;
      if (ms == null) continue;
      for (final m in ms) {
        if (m.type != 'link') continue;
        m.source = propsOf(comp, m.linkLayer)?[m.linkProp];
      }
    }
  }

  /// [bind], skipped while no link exists anywhere (the usual case).
  static void bindIfNeeded(Composition comp) {
    if (PropModifiers.linksInUse) bind(comp);
  }

  /// [bindIfNeeded] for the main comp and every nested comp.
  static void bindProject(Project p) {
    if (!PropModifiers.linksInUse) return;
    bind(p.main);
    for (final c in p.comps.values) {
      bind(c);
    }
  }

  /// True when linking [target] to [source] would close a loop
  /// (source → … → target through existing links).
  static bool wouldCycle(Composition comp, AnimProp target, AnimProp source) {
    AnimProp? cur = source;
    for (int i = 0; i < 64 && cur != null; i++) {
      if (identical(cur, target)) return true;
      final link = cur.modifier('link');
      if (link == null) return false;
      cur = propsOf(comp, link.linkLayer)?[link.linkProp];
    }
    return cur != null;
  }
}
