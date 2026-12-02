/// v4-anim: a timeline marker. Comp markers have no [layerId]; layer markers
/// name their layer. [time] is composition seconds for both kinds.
class Marker {
  double time;
  String label;
  int color; // ARGB
  String? layerId;

  static const int defaultColor = 0xFFFFC857;

  Marker({required this.time, this.label = '', this.color = defaultColor, this.layerId});

  Marker copy() => Marker(time: time, label: label, color: color, layerId: layerId);

  Map<String, dynamic> toJson() => {
        't': time,
        if (label.isNotEmpty) 'label': label,
        if (color != defaultColor) 'color': color,
        if (layerId != null) 'layer': layerId,
      };

  static Marker fromJson(Map<String, dynamic> j) => Marker(
        time: (j['t'] as num? ?? 0).toDouble(),
        label: j['label'] is String ? j['label'] as String : '',
        color: j['color'] is int ? j['color'] as int : defaultColor,
        layerId: j['layer'] is String ? j['layer'] as String : null,
      );
}
