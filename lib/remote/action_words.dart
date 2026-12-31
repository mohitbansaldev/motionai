import '../core/model/project.dart';

/// win-60: what Claude is doing right now, in words for the person at the
/// screen ("Adding 4 layers in “T5 Cover opens”"), from the call itself.
/// "say" on a call goes first: Claude's own short sentence.
class ActionWords {
  static String of(String tool, Map<String, dynamic> a, [Project? p]) {
    final say = '${a['say'] ?? ''}'.trim();
    if (say.isNotEmpty) return say.length > 140 ? '${say.substring(0, 139)}…' : say;
    String at(Object? t) {
      final s = t is num ? t.round() : null;
      return s == null ? '' : '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';
    }

    String comp(Object? id) {
      if (id == null || p == null) return '';
      final c = p.compById('$id');
      return c == null || c.id == p.main.id ? '' : ' in “${c.name}”';
    }

    switch (tool) {
      case 'run_commands':
        return _commands(a['commands'], comp);
      case 'batch':
        final calls = a['calls'];
        final names = calls is List ? [for (final c in calls) if (c is Map) of('${c['name']}', c['arguments'] is Map ? Map<String, dynamic>.from(c['arguments'] as Map) : const {}, p)] : const <String>[];
        return names.isEmpty ? 'Several steps' : '${names.first}${names.length > 1 ? ', then ${names.length - 1} more step${names.length == 2 ? '' : 's'}' : ''}';
      case 'preview_shot':
        return 'Looking at the pictures ${at(a['from'] ?? 0)}–${a['to'] == null ? 'end' : at(a['to'])}${comp(a['comp'])}';
      case 'render_frame':
        return 'Looking at one frame ${at(a['time'])}${comp(a['comp'])}';
      case 'check_scene':
        return 'Checking the scene for mistakes${comp(a['comp'])}';
      case 'audio_levels':
        return 'Measuring how loud the sound is';
      case 'get_state' || 'get_layer' || 'get_layers' || 'list_media':
        return 'Reading the project${comp(a['comp'])}';
      case 'get_manual' || 'get_command_spec' || 'recipe_get' || 'recipe_list' || 'recipe_suggest' || 'list_effects' || 'list_components' || 'list_templates':
        return 'Reading how things are done here';
      case 'get_taste':
        return 'Reading what you liked and did not like';
      case 'library_search' || 'library_suggest':
        final q = '${a['query'] ?? a['brief'] ?? ''}'.trim();
        return 'Searching the library${q.isEmpty ? '' : ' for “${q.length > 40 ? '${q.substring(0, 40)}…' : q}”'}';
      case 'library_insert' || 'import_media' || 'fetch_media' || 'library_import_folder':
        return 'Bringing in pictures or sounds';
      case 'apply_template':
        return 'Putting in a template';
      case 'save_templates':
        return 'Saving templates';
      case 'flow_panel_open' || 'flow_panel_eval' || 'flow_panel_click':
        return 'Working in Google Flow';
      case 'flow_generate':
        return 'Asking Google Flow for new pictures';
      case 'flow_pull':
        return 'Taking the new pictures from Google Flow';
      case 'preview_video':
        return 'Making a short preview video';
      case 'export_video':
        return 'Exporting the video';
      case 'save_project':
        return 'Saving the project';
      case 'open_project':
        return 'Opening a project';
      case 'undo':
        return 'Taking back the last step';
      case 'seek':
        return 'Going to ${at(a['time'])}';
      case 'voice_markers':
        return 'Finding the lines of the voice-over';
    }
    final t = tool.replaceAll('_', ' ');
    return t.isEmpty ? '' : '${t[0].toUpperCase()}${t.substring(1)}';
  }

  static String _commands(Object? raw, String Function(Object? id) comp) {
    final count = <String, int>{};
    Object? where;
    void see(Object? x) {
      if (x is List) return x.forEach(see);
      if (x is! Map) return;
      where ??= x['in_comp'];
      if (x['op'] == 'batch') return see(x['commands']);
      final op = '${x['op']}';
      final k = switch (op) {
        'add_layer' when x['type'] == 'audio' => 'sound',
        'add_layer' when x['type'] == 'text' => 'text',
        'add_layer' || 'add_component' || 'add_comp' || 'duplicate_layer' => 'layer',
        'add_sfx' || 'auto_sound_design' => 'sound',
        'set_keyframe' || 'apply_ease' || 'set_ease' || 'camera_move' || 'camera_shot' || 'animate_in' || 'animate_out' || 'set_camera' => 'move',
        'add_effect' || 'set_effect_param' || 'glow_behind' || 'edge_light' || 'my_look' || 'apply_look' => 'light',
        'remove_layer' || 'remove_effect' => 'remove',
        'replace_media' => 'media',
        'transition' => 'transition',
        _ => 'change',
      };
      count[k] = (count[k] ?? 0) + 1;
    }

    see(raw);
    if (count.isEmpty) return 'Editing';
    final parts = [
      for (final (k, one, many) in const [
        ('layer', 'adding a layer', 'adding # layers'), ('text', 'adding text', 'adding # texts'), ('sound', 'adding a sound', 'adding # sounds'),
        ('transition', 'making a transition', 'making # transitions'), ('media', 'changing a picture', 'changing # pictures'),
        ('move', 'setting a movement', 'setting movements'), ('light', 'setting light and colour', 'setting light and colour'),
        ('remove', 'taking something out', 'taking out # things'), ('change', 'fine-tuning', 'fine-tuning'),
      ])
        if (count[k] != null) (count[k] == 1 ? one : many).replaceFirst('#', '${count[k]}'),
    ];
    final s = parts.take(3).join(', ');
    return '${s[0].toUpperCase()}${s.substring(1)}${comp(where)}';
  }
}
