// v4-maps2: 3D data objects (pie / bar / column charts) and big map-space
// texts that stand / lie on a geo layer at a [lon, lat]. Pure Dart (no Flutter).

int _hex(dynamic v, int def) {
  if (v is int) return v;
  if (v is String) {
    var s = v.trim().replaceFirst('#', '');
    if (s.length == 6) s = 'FF$s';
    if (s.length == 8) {
      final n = int.tryParse(s, radix: 16);
      if (n != null) return n;
    }
  }
  return def;
}

double _d(dynamic v, double def) => v is num ? v.toDouble() : (v is String ? double.tryParse(v) ?? def : def);

String _hexOut(int c) => '#${c.toRadixString(16).padLeft(8, '0').toUpperCase()}';

/// Reads lon / lat from `lon` + `lat`, or an `at` / `point` [lon, lat] pair.
List<double> _lonLat(Map<String, dynamic> m, String what) {
  double lon, lat;
  final p = m['at'] ?? m['point'];
  if (p is List && p.length >= 2 && p[0] is num && p[1] is num) {
    lon = (p[0] as num).toDouble();
    lat = (p[1] as num).toDouble();
  } else {
    lon = _d(m['lon'] ?? m['lng'], double.nan);
    lat = _d(m['lat'], double.nan);
  }
  if (lon.isNaN || lat.isNaN) throw FormatException('$what needs lon and lat');
  return [lon, lat];
}

/// A small 3D chart standing on the map at [lon], [lat].
///
/// `pie`: a tilted disc with side walls whose slices sweep in with the reveal;
/// `bar`: box bars that rise; `column`: round pillars that rise.
class GeoChart {
  static const kinds = ['pie', 'bar', 'column'];

  /// Muted documentary palette used when `colors` is missing or too short.
  static const palette = [0xFFE2B65D, 0xFFC8452E, 0xFF3FA7A0, 0xFFF1E3C4, 0xFF5C7C9B, 0xFF8E5572];

  double lon, lat;
  String kind;
  List<double> values;
  List<int> colors;
  List<String> labels;
  double size; // px: pie diameter / width of the whole bar group
  double? height; // px: pie thickness / rise of the tallest bar (null = from size)
  double from, to; // reveal window on geo_progress (0..1)

  GeoChart(this.lon, this.lat,
      {this.kind = 'pie', List<double>? values, List<int>? colors, List<String>? labels, this.size = 180, this.height, this.from = 0.2, this.to = 0.6})
      : values = values ?? [],
        colors = colors ?? [],
        labels = labels ?? [];

  GeoChart copy() => GeoChart(lon, lat,
      kind: kind, values: List.of(values), colors: List.of(colors), labels: List.of(labels), size: size, height: height, from: from, to: to);

  /// Colour of value [i] (own colour, else the palette).
  int colorAt(int i) => i < colors.length ? colors[i] : palette[i % palette.length];

  Map<String, dynamic> toJson() => {
        'lon': lon,
        'lat': lat,
        'kind': kind,
        'values': values,
        if (colors.isNotEmpty) 'colors': [for (final c in colors) _hexOut(c)],
        if (labels.isNotEmpty) 'labels': labels,
        'size': size,
        if (height != null) 'height': height,
        'from': from,
        'to': to,
      };

  static GeoChart fromJson(dynamic j) {
    if (j is! Map) throw const FormatException('A chart is {lon, lat, kind: pie|bar|column, values: [...], colors?, labels?, size?, height?}');
    final m = Map<String, dynamic>.from(j);
    final ll = _lonLat(m, 'A chart');
    final kind = '${m['kind'] ?? m['type'] ?? 'pie'}'.toLowerCase();
    if (!kinds.contains(kind)) throw FormatException('Unknown chart kind "$kind" (use ${kinds.join(', ')})');
    final raw = m['values'];
    if (raw is! List || raw.isEmpty) throw const FormatException('A chart needs "values": [numbers]');
    final values = <double>[];
    for (final x in raw) {
      if (x is! num || x < 0) throw const FormatException('Chart values are numbers >= 0');
      values.add(x.toDouble());
    }
    if (values.length > 12) throw const FormatException('A chart takes at most 12 values');
    if (!values.any((x) => x > 0)) throw const FormatException('A chart needs at least one value above 0');
    final rc = m['colors'], rl = m['labels'];
    final h = m['height'];
    return GeoChart(ll[0], ll[1],
        kind: kind,
        values: values,
        colors: [if (rc is List) for (final c in rc) _hex(c, palette[0])],
        labels: [if (rl is List) for (final l in rl) '${l ?? ''}'],
        size: _d(m['size'], 180).clamp(20, 2000).toDouble(),
        height: h == null ? null : _d(h, 0).clamp(0, 2000).toDouble(),
        from: _d(m['from'], 0.2).clamp(0, 1).toDouble(),
        to: _d(m['to'], 0.6).clamp(0, 1).toDouble());
  }

  int get signature => Object.hash(lon, lat, kind, Object.hashAll(values), Object.hashAll(colors), Object.hashAll(labels), size, height, from, to);
}

/// Big text lying on the map at [lon], [lat] ("SEA ROUTE", "ARABIAN SEA").
class GeoText {
  double lon, lat;
  String text;
  double size; // px
  int? color; // null = the style's label colour
  double rotate; // degrees, clockwise
  double spacing; // letter spacing in em
  double? refZoom; // geo_zoom at which [size] is exact: the text then scales with the map
  double from, to; // reveal window on geo_progress (0..1)

  GeoText(this.lon, this.lat, this.text, {this.size = 72, this.color, this.rotate = 0, this.spacing = 0.14, this.refZoom, this.from = 0.1, this.to = 0.35});

  GeoText copy() => GeoText(lon, lat, text, size: size, color: color, rotate: rotate, spacing: spacing, refZoom: refZoom, from: from, to: to);

  Map<String, dynamic> toJson() => {
        'lon': lon,
        'lat': lat,
        'text': text,
        'size': size,
        if (color != null) 'color': _hexOut(color!),
        'rotate': rotate,
        'spacing': spacing,
        if (refZoom != null) 'ref_zoom': refZoom,
        'from': from,
        'to': to,
      };

  static GeoText fromJson(dynamic j) {
    if (j is! Map) throw const FormatException('A map text is {lon, lat, text, size?, color?, rotate?, spacing?}');
    final m = Map<String, dynamic>.from(j);
    final ll = _lonLat(m, 'A map text');
    final text = '${m['text'] ?? ''}';
    if (text.trim().isEmpty) throw const FormatException('A map text needs "text"');
    final rz = m['ref_zoom'] ?? m['refZoom'];
    return GeoText(ll[0], ll[1], text,
        size: _d(m['size'], 72).clamp(4, 2000).toDouble(),
        color: m['color'] == null ? null : _hex(m['color'], 0xFFFFFFFF),
        rotate: _d(m['rotate'] ?? m['rotation'], 0),
        spacing: _d(m['spacing'], 0.14).clamp(-0.2, 3).toDouble(),
        refZoom: rz == null ? null : _d(rz, 1).clamp(0.05, 4000).toDouble(),
        from: _d(m['from'], 0.1).clamp(0, 1).toDouble(),
        to: _d(m['to'], 0.35).clamp(0, 1).toDouble());
  }

  int get signature => Object.hash(lon, lat, text, size, color, rotate, spacing, refZoom, from, to);
}
