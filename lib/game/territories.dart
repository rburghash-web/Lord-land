import 'dart:math' as math;

/// A point in schematic map coordinates (roughly 0..102 wide, 0..92 high).
class MapPoint {
  const MapPoint(this.x, this.y);
  final double x;
  final double y;

  MapPoint operator -(MapPoint other) => MapPoint(x - other.x, y - other.y);
  double dot(MapPoint other) => x * other.x + y * other.y;
  double distanceTo(MapPoint other) =>
      math.sqrt(math.pow(x - other.x, 2) + math.pow(y - other.y, 2));

  @override
  String toString() => '($x, $y)';
}

/// Converts an approximate longitude/latitude to schematic map coordinates.
/// The map is an original, simplified drawing for gameplay, not a survey map.
MapPoint lonLat(double lon, double lat) =>
    MapPoint((lon - 34.0) * 4.6, (32.6 - lat) * 5.4);

/// Simplified outline of Saudi Arabia, drawn from approximate border points.
final List<MapPoint> saudiOutline = <List<double>>[
  [34.95, 29.35],
  [36.2, 30.2],
  [37.0, 31.0],
  [38.8, 32.0],
  [40.5, 31.9],
  [42.2, 31.6],
  [43.8, 30.9],
  [45.0, 29.6],
  [46.6, 29.1],
  [47.9, 28.9],
  [48.8, 28.4],
  [49.6, 27.3],
  [50.2, 26.4],
  [50.8, 25.2],
  [51.6, 24.7],
  [53.0, 24.3],
  [54.8, 24.2],
  [55.2, 23.0],
  [54.0, 21.2],
  [52.0, 19.4],
  [49.5, 18.2],
  [47.5, 17.4],
  [45.0, 17.2],
  [43.2, 17.4],
  [42.7, 16.9],
  [41.8, 18.5],
  [40.8, 20.0],
  [39.2, 21.5],
  [38.5, 22.8],
  [37.3, 24.3],
  [36.0, 26.0],
  [35.0, 27.8],
  [34.9, 28.6],
].map((p) => lonLat(p[0], p[1])).toList();

/// One playable territory ("إقليم") on the Saudi map.
class TerritoryDef {
  const TerritoryDef({
    required this.id,
    required this.nameAr,
    required this.lon,
    required this.lat,
    required this.captureBonus,
  });

  final String id;
  final String nameAr;

  /// Approximate seed location. A few seeds (Riyadh/Diriyah, Jeddah/Makkah)
  /// are nudged apart on purpose so each territory stays tappable on a phone.
  final double lon;
  final double lat;

  /// One-time reward granted every time this territory is captured.
  /// The capturer chooses troops (added here immediately) or reinforcement
  /// cards (see GameEngine.cardsForBonus). Riyadh is +10 and Diriyah +3,
  /// as specified by the game's owner; the rest are balanced around them.
  final int captureBonus;

  MapPoint get seed => lonLat(lon, lat);
}

/// The 36 balanced play territories.
const List<TerritoryDef> territoryDefs = [
  TerritoryDef(
    id: 'haql',
    nameAr: 'حقل',
    lon: 35.2,
    lat: 29.0,
    captureBonus: 2,
  ),
  TerritoryDef(
    id: 'tabuk',
    nameAr: 'تبوك',
    lon: 36.6,
    lat: 28.4,
    captureBonus: 4,
  ),
  TerritoryDef(
    id: 'qurayyat',
    nameAr: 'القريات',
    lon: 37.35,
    lat: 31.33,
    captureBonus: 3,
  ),
  TerritoryDef(
    id: 'sakaka',
    nameAr: 'سكاكا',
    lon: 40.21,
    lat: 29.97,
    captureBonus: 3,
  ),
  TerritoryDef(
    id: 'arar',
    nameAr: 'عرعر',
    lon: 41.04,
    lat: 30.98,
    captureBonus: 3,
  ),
  TerritoryDef(
    id: 'rafha',
    nameAr: 'رفحاء',
    lon: 43.5,
    lat: 29.62,
    captureBonus: 3,
  ),
  TerritoryDef(
    id: 'hafar',
    nameAr: 'حفر الباطن',
    lon: 45.97,
    lat: 28.43,
    captureBonus: 4,
  ),
  TerritoryDef(
    id: 'khafji',
    nameAr: 'الخفجي',
    lon: 48.3,
    lat: 28.2,
    captureBonus: 3,
  ),
  TerritoryDef(
    id: 'jubail',
    nameAr: 'الجبيل',
    lon: 49.65,
    lat: 27.01,
    captureBonus: 4,
  ),
  TerritoryDef(
    id: 'dammam',
    nameAr: 'الدمام',
    lon: 49.9,
    lat: 26.2,
    captureBonus: 6,
  ),
  TerritoryDef(
    id: 'ahsa',
    nameAr: 'الأحساء',
    lon: 49.59,
    lat: 25.38,
    captureBonus: 5,
  ),
  TerritoryDef(
    id: 'salwa',
    nameAr: 'سلوى',
    lon: 51.0,
    lat: 24.6,
    captureBonus: 2,
  ),
  TerritoryDef(
    id: 'yabrin',
    nameAr: 'يبرين',
    lon: 48.9,
    lat: 23.3,
    captureBonus: 2,
  ),
  TerritoryDef(
    id: 'empty_quarter',
    nameAr: 'الربع الخالي',
    lon: 50.6,
    lat: 20.6,
    captureBonus: 2,
  ),
  TerritoryDef(
    id: 'sharurah',
    nameAr: 'شرورة',
    lon: 47.12,
    lat: 17.48,
    captureBonus: 3,
  ),
  TerritoryDef(
    id: 'wadi_dawasir',
    nameAr: 'وادي الدواسر',
    lon: 44.78,
    lat: 20.46,
    captureBonus: 3,
  ),
  TerritoryDef(
    id: 'najran',
    nameAr: 'نجران',
    lon: 44.23,
    lat: 17.57,
    captureBonus: 4,
  ),
  TerritoryDef(
    id: 'jazan',
    nameAr: 'جازان',
    lon: 42.7,
    lat: 17.1,
    captureBonus: 4,
  ),
  TerritoryDef(
    id: 'abha',
    nameAr: 'أبها',
    lon: 42.51,
    lat: 18.22,
    captureBonus: 5,
  ),
  TerritoryDef(
    id: 'baha',
    nameAr: 'الباحة',
    lon: 41.47,
    lat: 20.01,
    captureBonus: 3,
  ),
  TerritoryDef(
    id: 'bisha',
    nameAr: 'بيشة',
    lon: 42.6,
    lat: 20.0,
    captureBonus: 3,
  ),
  TerritoryDef(
    id: 'taif',
    nameAr: 'الطائف',
    lon: 40.42,
    lat: 21.27,
    captureBonus: 5,
  ),
  TerritoryDef(
    id: 'makkah',
    nameAr: 'مكة',
    lon: 40.3,
    lat: 21.0,
    captureBonus: 8,
  ),
  TerritoryDef(
    id: 'jeddah',
    nameAr: 'جدة',
    lon: 38.7,
    lat: 21.9,
    captureBonus: 7,
  ),
  TerritoryDef(
    id: 'madinah',
    nameAr: 'المدينة',
    lon: 39.61,
    lat: 24.47,
    captureBonus: 7,
  ),
  TerritoryDef(
    id: 'yanbu',
    nameAr: 'ينبع',
    lon: 38.06,
    lat: 24.09,
    captureBonus: 4,
  ),
  TerritoryDef(
    id: 'ula',
    nameAr: 'العلا',
    lon: 37.92,
    lat: 26.61,
    captureBonus: 3,
  ),
  TerritoryDef(
    id: 'hail',
    nameAr: 'حائل',
    lon: 41.69,
    lat: 27.51,
    captureBonus: 4,
  ),
  TerritoryDef(
    id: 'buraydah',
    nameAr: 'بريدة',
    lon: 43.97,
    lat: 26.33,
    captureBonus: 5,
  ),
  TerritoryDef(
    id: 'majmaah',
    nameAr: 'المجمعة',
    lon: 45.35,
    lat: 25.9,
    captureBonus: 3,
  ),
  TerritoryDef(
    id: 'dawadmi',
    nameAr: 'الدوادمي',
    lon: 44.39,
    lat: 24.51,
    captureBonus: 3,
  ),
  TerritoryDef(
    id: 'diriyah',
    nameAr: 'الدرعية',
    lon: 46.05,
    lat: 25.05,
    captureBonus: 3,
  ),
  TerritoryDef(
    id: 'riyadh',
    nameAr: 'الرياض',
    lon: 46.85,
    lat: 24.55,
    captureBonus: 10,
  ),
  TerritoryDef(
    id: 'kharj',
    nameAr: 'الخرج',
    lon: 47.55,
    lat: 23.95,
    captureBonus: 4,
  ),
  TerritoryDef(
    id: 'aflaj',
    nameAr: 'الأفلاج',
    lon: 46.72,
    lat: 22.28,
    captureBonus: 3,
  ),
  TerritoryDef(
    id: 'afif',
    nameAr: 'عفيف',
    lon: 42.92,
    lat: 23.91,
    captureBonus: 2,
  ),
];

/// Geometry derived from the seeds: each territory's polygon is the part of
/// the Saudi outline closer to its seed than to any other seed (a Voronoi
/// cell clipped to the outline). Adjacency = sharing a border segment.
class TerritoryGeometry {
  TerritoryGeometry._(this.polygons, this.adjacency, this.labelAnchors);

  factory TerritoryGeometry.build() {
    final polygons = <String, List<MapPoint>>{};
    for (final def in territoryDefs) {
      var polygon = List<MapPoint>.of(saudiOutline);
      for (final other in territoryDefs) {
        if (other.id == def.id) continue;
        polygon = _clipCloserTo(polygon, def.seed, other.seed);
        if (polygon.isEmpty) break;
      }
      polygons[def.id] = polygon;
    }

    final adjacency = <String, Set<String>>{
      for (final def in territoryDefs) def.id: <String>{},
    };
    for (var i = 0; i < territoryDefs.length; i++) {
      for (var j = i + 1; j < territoryDefs.length; j++) {
        final a = territoryDefs[i].id;
        final b = territoryDefs[j].id;
        if (_sharedVertexCount(polygons[a]!, polygons[b]!) >= 2) {
          adjacency[a]!.add(b);
          adjacency[b]!.add(a);
        }
      }
    }
    final labelAnchors = <String, MapPoint>{};
    for (final def in territoryDefs) {
      final centroid = _centroid(polygons[def.id]!);
      labelAnchors[def.id] = _pointInPolygon(centroid, polygons[def.id]!)
          ? centroid
          : def.seed;
    }
    return TerritoryGeometry._(polygons, adjacency, labelAnchors);
  }

  final Map<String, List<MapPoint>> polygons;
  final Map<String, Set<String>> adjacency;

  /// Where to draw each territory's name and troop badge (inside the cell,
  /// unlike coastal seeds which sit on the border).
  final Map<String, MapPoint> labelAnchors;

  static final TerritoryGeometry instance = TerritoryGeometry.build();

  bool areAdjacent(String a, String b) => adjacency[a]?.contains(b) ?? false;

  /// Returns the territory whose polygon contains [point], if any.
  String? territoryAt(MapPoint point) {
    for (final def in territoryDefs) {
      if (_pointInPolygon(point, polygons[def.id]!)) return def.id;
    }
    return null;
  }
}

/// Keeps the part of [polygon] that is at least as close to [keep] as to
/// [other] (Sutherland–Hodgman clipping against the perpendicular bisector).
List<MapPoint> _clipCloserTo(
  List<MapPoint> polygon,
  MapPoint keep,
  MapPoint other,
) {
  if (polygon.isEmpty) return polygon;
  final mid = MapPoint((keep.x + other.x) / 2, (keep.y + other.y) / 2);
  final direction = other - keep;
  double side(MapPoint p) => (p - mid).dot(direction);

  final result = <MapPoint>[];
  for (var i = 0; i < polygon.length; i++) {
    final current = polygon[i];
    final previous = polygon[(i + polygon.length - 1) % polygon.length];
    final currentSide = side(current);
    final previousSide = side(previous);
    final currentIn = currentSide <= 0.0001;
    final previousIn = previousSide <= 0.0001;
    if (currentIn != previousIn) {
      final t = previousSide / (previousSide - currentSide);
      result.add(
        MapPoint(
          previous.x + (current.x - previous.x) * t,
          previous.y + (current.y - previous.y) * t,
        ),
      );
    }
    if (currentIn) result.add(current);
  }
  return result;
}

int _sharedVertexCount(List<MapPoint> a, List<MapPoint> b) {
  String key(MapPoint p) => '${(p.x * 100).round()}:${(p.y * 100).round()}';
  final keysA = a.map(key).toSet();
  return b.map(key).where(keysA.contains).toSet().length;
}

MapPoint _centroid(List<MapPoint> polygon) {
  var area = 0.0;
  var cx = 0.0;
  var cy = 0.0;
  for (var i = 0; i < polygon.length; i++) {
    final a = polygon[i];
    final b = polygon[(i + 1) % polygon.length];
    final cross = a.x * b.y - b.x * a.y;
    area += cross;
    cx += (a.x + b.x) * cross;
    cy += (a.y + b.y) * cross;
  }
  if (area.abs() < 0.0001) return polygon.first;
  return MapPoint(cx / (3 * area), cy / (3 * area));
}

bool _pointInPolygon(MapPoint point, List<MapPoint> polygon) {
  var inside = false;
  for (var i = 0, j = polygon.length - 1; i < polygon.length; j = i++) {
    final xi = polygon[i].x, yi = polygon[i].y;
    final xj = polygon[j].x, yj = polygon[j].y;
    final intersects =
        (yi > point.y) != (yj > point.y) &&
        point.x < (xj - xi) * (point.y - yi) / (yj - yi) + xi;
    if (intersects) inside = !inside;
  }
  return inside;
}
