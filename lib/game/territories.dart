import 'dart:math' as math;

/// A point in schematic map coordinates (roughly 0..124 wide, 0..116 high).
class MapPoint {
  const MapPoint(this.x, this.y);
  final double x;
  final double y;

  MapPoint operator -(MapPoint other) => MapPoint(x - other.x, y - other.y);
  double distanceTo(MapPoint other) =>
      math.sqrt(math.pow(x - other.x, 2) + math.pow(y - other.y, 2));

  @override
  String toString() => '($x, $y)';
}

/// A major island group ("أرخبيل") on the v2 map: e.g. Tabuk island with
/// its own sub-territories, Riyadh island with its own, and so on.
class IslandGroup {
  const IslandGroup({required this.id, required this.nameAr});
  final String id;
  final String nameAr;
}

const List<IslandGroup> islandGroups = [
  IslandGroup(id: 'tabuk', nameAr: 'جزر تبوك'),
  IslandGroup(id: 'north', nameAr: 'جزر الشمال'),
  IslandGroup(id: 'hail_qassim', nameAr: 'جزر حائل والقصيم'),
  IslandGroup(id: 'madinah', nameAr: 'جزر المدينة'),
  IslandGroup(id: 'makkah', nameAr: 'جزر مكة'),
  IslandGroup(id: 'riyadh', nameAr: 'جزر الرياض'),
  IslandGroup(id: 'eastern', nameAr: 'جزر الشرقية'),
  IslandGroup(id: 'south', nameAr: 'جزر الجنوب'),
];

/// One playable territory ("إقليم") drawn as its own island.
class TerritoryDef {
  const TerritoryDef({
    required this.id,
    required this.nameAr,
    required this.groupId,
    required this.x,
    required this.y,
    required this.radius,
    required this.captureBonus,
  });

  final String id;
  final String nameAr;
  final String groupId;

  /// Island centre in schematic map coordinates. The layout keeps the
  /// rough geography of Saudi Arabia (Tabuk north-west, Riyadh centre,
  /// Eastern Province east, Jazan south-west) while separating every
  /// territory into its own island with water between them.
  final double x;
  final double y;

  /// Island radius in map units.
  final double radius;

  /// One-time reward granted every time this territory is captured.
  /// Riyadh is +10 and Diriyah +3, as specified by the game's owner;
  /// the rest are balanced around them.
  final int captureBonus;

  MapPoint get seed => MapPoint(x, y);
}

/// The 54 island territories of the v2 map, grouped into 8 archipelagos.
const List<TerritoryDef> territoryDefs = [
  // --- جزر تبوك ---
  TerritoryDef(
    id: 'haql',
    nameAr: 'حقل',
    groupId: 'tabuk',
    x: 9,
    y: 11,
    radius: 4.6,
    captureBonus: 2,
  ),
  TerritoryDef(
    id: 'tabuk',
    nameAr: 'تبوك',
    groupId: 'tabuk',
    x: 21,
    y: 15,
    radius: 5.4,
    captureBonus: 5,
  ),
  TerritoryDef(
    id: 'duba',
    nameAr: 'ضباء',
    groupId: 'tabuk',
    x: 11,
    y: 24,
    radius: 4.6,
    captureBonus: 3,
  ),
  TerritoryDef(
    id: 'tayma',
    nameAr: 'تيماء',
    groupId: 'tabuk',
    x: 27,
    y: 27,
    radius: 4.8,
    captureBonus: 3,
  ),
  TerritoryDef(
    id: 'wajh',
    nameAr: 'الوجه',
    groupId: 'tabuk',
    x: 13,
    y: 37,
    radius: 4.6,
    captureBonus: 3,
  ),
  TerritoryDef(
    id: 'umluj',
    nameAr: 'أملج',
    groupId: 'tabuk',
    x: 25,
    y: 41,
    radius: 4.6,
    captureBonus: 3,
  ),
  // --- جزر الشمال ---
  TerritoryDef(
    id: 'qurayyat',
    nameAr: 'القريات',
    groupId: 'north',
    x: 40,
    y: 10,
    radius: 4.8,
    captureBonus: 3,
  ),
  TerritoryDef(
    id: 'turayf',
    nameAr: 'طريف',
    groupId: 'north',
    x: 52,
    y: 9,
    radius: 4.6,
    captureBonus: 3,
  ),
  TerritoryDef(
    id: 'arar',
    nameAr: 'عرعر',
    groupId: 'north',
    x: 64,
    y: 13,
    radius: 4.8,
    captureBonus: 4,
  ),
  TerritoryDef(
    id: 'sakaka',
    nameAr: 'سكاكا',
    groupId: 'north',
    x: 47,
    y: 21,
    radius: 4.8,
    captureBonus: 4,
  ),
  TerritoryDef(
    id: 'domat',
    nameAr: 'دومة الجندل',
    groupId: 'north',
    x: 58,
    y: 23,
    radius: 4.6,
    captureBonus: 3,
  ),
  TerritoryDef(
    id: 'rafha',
    nameAr: 'رفحاء',
    groupId: 'north',
    x: 72,
    y: 24,
    radius: 4.8,
    captureBonus: 3,
  ),
  // --- جزر حائل والقصيم ---
  TerritoryDef(
    id: 'hail',
    nameAr: 'حائل',
    groupId: 'hail_qassim',
    x: 43,
    y: 36,
    radius: 5.2,
    captureBonus: 5,
  ),
  TerritoryDef(
    id: 'baqaa',
    nameAr: 'بقعاء',
    groupId: 'hail_qassim',
    x: 55,
    y: 34,
    radius: 4.6,
    captureBonus: 3,
  ),
  TerritoryDef(
    id: 'zulfi',
    nameAr: 'الزلفي',
    groupId: 'hail_qassim',
    x: 74,
    y: 42,
    radius: 4.6,
    captureBonus: 3,
  ),
  TerritoryDef(
    id: 'buraydah',
    nameAr: 'بريدة',
    groupId: 'hail_qassim',
    x: 62,
    y: 45,
    radius: 5.2,
    captureBonus: 5,
  ),
  TerritoryDef(
    id: 'unaizah',
    nameAr: 'عنيزة',
    groupId: 'hail_qassim',
    x: 52,
    y: 47,
    radius: 4.8,
    captureBonus: 4,
  ),
  TerritoryDef(
    id: 'rass',
    nameAr: 'الرس',
    groupId: 'hail_qassim',
    x: 41,
    y: 50,
    radius: 4.6,
    captureBonus: 3,
  ),
  TerritoryDef(
    id: 'majmaah',
    nameAr: 'المجمعة',
    groupId: 'hail_qassim',
    x: 72,
    y: 54,
    radius: 4.6,
    captureBonus: 3,
  ),
  // --- جزر المدينة ---
  TerritoryDef(
    id: 'ula',
    nameAr: 'العلا',
    groupId: 'madinah',
    x: 20,
    y: 50,
    radius: 4.8,
    captureBonus: 4,
  ),
  TerritoryDef(
    id: 'khaybar',
    nameAr: 'خيبر',
    groupId: 'madinah',
    x: 32,
    y: 48,
    radius: 4.6,
    captureBonus: 3,
  ),
  TerritoryDef(
    id: 'yanbu',
    nameAr: 'ينبع',
    groupId: 'madinah',
    x: 11,
    y: 60,
    radius: 4.8,
    captureBonus: 4,
  ),
  TerritoryDef(
    id: 'madinah',
    nameAr: 'المدينة',
    groupId: 'madinah',
    x: 24,
    y: 61,
    radius: 5.4,
    captureBonus: 7,
  ),
  TerritoryDef(
    id: 'hinakiyah',
    nameAr: 'الحناكية',
    groupId: 'madinah',
    x: 36,
    y: 60,
    radius: 4.6,
    captureBonus: 3,
  ),
  TerritoryDef(
    id: 'badr',
    nameAr: 'بدر',
    groupId: 'madinah',
    x: 14,
    y: 72,
    radius: 4.6,
    captureBonus: 3,
  ),
  // --- جزر مكة ---
  TerritoryDef(
    id: 'rabigh',
    nameAr: 'رابغ',
    groupId: 'makkah',
    x: 12,
    y: 83,
    radius: 4.6,
    captureBonus: 3,
  ),
  TerritoryDef(
    id: 'jeddah',
    nameAr: 'جدة',
    groupId: 'makkah',
    x: 24,
    y: 84,
    radius: 5.2,
    captureBonus: 7,
  ),
  TerritoryDef(
    id: 'makkah',
    nameAr: 'مكة',
    groupId: 'makkah',
    x: 34,
    y: 80,
    radius: 5.2,
    captureBonus: 8,
  ),
  TerritoryDef(
    id: 'taif',
    nameAr: 'الطائف',
    groupId: 'makkah',
    x: 47,
    y: 78,
    radius: 5.0,
    captureBonus: 5,
  ),
  TerritoryDef(
    id: 'lith',
    nameAr: 'الليث',
    groupId: 'makkah',
    x: 20,
    y: 96,
    radius: 4.6,
    captureBonus: 3,
  ),
  TerritoryDef(
    id: 'qunfudhah',
    nameAr: 'القنفذة',
    groupId: 'makkah',
    x: 32,
    y: 97,
    radius: 4.6,
    captureBonus: 3,
  ),
  // --- جزر الرياض ---
  TerritoryDef(
    id: 'dawadmi',
    nameAr: 'الدوادمي',
    groupId: 'riyadh',
    x: 50,
    y: 62,
    radius: 4.8,
    captureBonus: 3,
  ),
  TerritoryDef(
    id: 'afif',
    nameAr: 'عفيف',
    groupId: 'riyadh',
    x: 42,
    y: 70,
    radius: 4.6,
    captureBonus: 2,
  ),
  TerritoryDef(
    id: 'shaqra',
    nameAr: 'شقراء',
    groupId: 'riyadh',
    x: 61,
    y: 60,
    radius: 4.6,
    captureBonus: 3,
  ),
  TerritoryDef(
    id: 'diriyah',
    nameAr: 'الدرعية',
    groupId: 'riyadh',
    x: 72,
    y: 66,
    radius: 4.8,
    captureBonus: 3,
  ),
  TerritoryDef(
    id: 'riyadh',
    nameAr: 'الرياض',
    groupId: 'riyadh',
    x: 83,
    y: 72,
    radius: 5.8,
    captureBonus: 10,
  ),
  TerritoryDef(
    id: 'kharj',
    nameAr: 'الخرج',
    groupId: 'riyadh',
    x: 78,
    y: 84,
    radius: 4.8,
    captureBonus: 4,
  ),
  TerritoryDef(
    id: 'aflaj',
    nameAr: 'الأفلاج',
    groupId: 'riyadh',
    x: 66,
    y: 88,
    radius: 4.6,
    captureBonus: 3,
  ),
  TerritoryDef(
    id: 'wadi_dawasir',
    nameAr: 'وادي الدواسر',
    groupId: 'riyadh',
    x: 54,
    y: 94,
    radius: 4.8,
    captureBonus: 3,
  ),
  // --- جزر الشرقية ---
  TerritoryDef(
    id: 'hafar',
    nameAr: 'حفر الباطن',
    groupId: 'eastern',
    x: 86,
    y: 34,
    radius: 5.0,
    captureBonus: 4,
  ),
  TerritoryDef(
    id: 'khafji',
    nameAr: 'الخفجي',
    groupId: 'eastern',
    x: 100,
    y: 30,
    radius: 4.6,
    captureBonus: 3,
  ),
  TerritoryDef(
    id: 'jubail',
    nameAr: 'الجبيل',
    groupId: 'eastern',
    x: 108,
    y: 42,
    radius: 4.8,
    captureBonus: 4,
  ),
  TerritoryDef(
    id: 'dammam',
    nameAr: 'الدمام',
    groupId: 'eastern',
    x: 102,
    y: 54,
    radius: 5.4,
    captureBonus: 6,
  ),
  TerritoryDef(
    id: 'ahsa',
    nameAr: 'الأحساء',
    groupId: 'eastern',
    x: 96,
    y: 66,
    radius: 5.0,
    captureBonus: 5,
  ),
  TerritoryDef(
    id: 'salwa',
    nameAr: 'سلوى',
    groupId: 'eastern',
    x: 110,
    y: 68,
    radius: 4.6,
    captureBonus: 2,
  ),
  TerritoryDef(
    id: 'yabrin',
    nameAr: 'يبرين',
    groupId: 'eastern',
    x: 92,
    y: 80,
    radius: 4.6,
    captureBonus: 2,
  ),
  // --- جزر الجنوب ---
  TerritoryDef(
    id: 'baha',
    nameAr: 'الباحة',
    groupId: 'south',
    x: 41,
    y: 89,
    radius: 4.6,
    captureBonus: 3,
  ),
  TerritoryDef(
    id: 'bisha',
    nameAr: 'بيشة',
    groupId: 'south',
    x: 44,
    y: 98,
    radius: 4.6,
    captureBonus: 3,
  ),
  TerritoryDef(
    id: 'abha',
    nameAr: 'أبها',
    groupId: 'south',
    x: 34,
    y: 106,
    radius: 5.0,
    captureBonus: 5,
  ),
  TerritoryDef(
    id: 'khamis',
    nameAr: 'خميس مشيط',
    groupId: 'south',
    x: 46,
    y: 107,
    radius: 4.8,
    captureBonus: 4,
  ),
  TerritoryDef(
    id: 'jazan',
    nameAr: 'جازان',
    groupId: 'south',
    x: 22,
    y: 108,
    radius: 4.8,
    captureBonus: 4,
  ),
  TerritoryDef(
    id: 'najran',
    nameAr: 'نجران',
    groupId: 'south',
    x: 62,
    y: 104,
    radius: 4.8,
    captureBonus: 4,
  ),
  TerritoryDef(
    id: 'sharurah',
    nameAr: 'شرورة',
    groupId: 'south',
    x: 78,
    y: 100,
    radius: 4.6,
    captureBonus: 3,
  ),
  TerritoryDef(
    id: 'empty_quarter',
    nameAr: 'الربع الخالي',
    groupId: 'south',
    x: 96,
    y: 98,
    radius: 5.2,
    captureBonus: 2,
  ),
];

/// Land bridges / short crossings inside and between neighbouring groups.
const List<(String, String)> landEdges = [
  // Tabuk archipelago
  ('haql', 'tabuk'), ('haql', 'duba'), ('tabuk', 'duba'), ('tabuk', 'tayma'),
  ('duba', 'wajh'), ('wajh', 'umluj'), ('tayma', 'umluj'),
  // North archipelago
  ('qurayyat', 'turayf'), ('qurayyat', 'sakaka'), ('turayf', 'arar'),
  ('turayf', 'sakaka'), ('sakaka', 'domat'), ('arar', 'domat'),
  ('domat', 'rafha'), ('arar', 'rafha'),
  // Hail & Qassim archipelago
  ('hail', 'baqaa'), ('hail', 'unaizah'), ('hail', 'rass'),
  ('baqaa', 'buraydah'), ('buraydah', 'unaizah'), ('unaizah', 'rass'),
  ('buraydah', 'zulfi'), ('zulfi', 'majmaah'), ('buraydah', 'majmaah'),
  // Madinah archipelago
  ('ula', 'khaybar'), ('ula', 'madinah'), ('khaybar', 'madinah'),
  ('khaybar', 'hinakiyah'), ('madinah', 'hinakiyah'), ('madinah', 'yanbu'),
  ('yanbu', 'badr'), ('madinah', 'badr'),
  // Makkah archipelago
  ('rabigh', 'jeddah'), ('jeddah', 'makkah'), ('makkah', 'taif'),
  ('jeddah', 'lith'), ('lith', 'qunfudhah'), ('makkah', 'qunfudhah'),
  ('taif', 'baha'),
  // Riyadh archipelago
  ('dawadmi', 'shaqra'), ('dawadmi', 'afif'), ('shaqra', 'diriyah'),
  ('diriyah', 'riyadh'), ('riyadh', 'kharj'), ('kharj', 'aflaj'),
  ('aflaj', 'wadi_dawasir'), ('afif', 'wadi_dawasir'),
  ('shaqra', 'majmaah'), ('diriyah', 'majmaah'),
  // Eastern archipelago
  ('hafar', 'khafji'), ('khafji', 'jubail'), ('jubail', 'dammam'),
  ('dammam', 'ahsa'), ('ahsa', 'salwa'), ('ahsa', 'yabrin'),
  ('hafar', 'jubail'),
  // South archipelago
  ('baha', 'bisha'), ('bisha', 'khamis'), ('bisha', 'abha'),
  ('abha', 'khamis'), ('abha', 'jazan'), ('khamis', 'najran'),
  ('najran', 'sharurah'), ('sharurah', 'empty_quarter'),
  // Short crossings between neighbouring archipelagos
  ('tayma', 'hail'), ('wajh', 'ula'), ('umluj', 'yanbu'),
  ('khaybar', 'rass'), ('hinakiyah', 'dawadmi'), ('badr', 'rabigh'),
  ('rafha', 'hafar'), ('baqaa', 'sakaka'), ('taif', 'afif'),
  ('bisha', 'wadi_dawasir'), ('najran', 'aflaj'), ('sharurah', 'kharj'),
  ('kharj', 'ahsa'), ('yabrin', 'empty_quarter'),
];

/// Long sea routes between distant archipelagos, drawn as dashed lines.
/// Attacks and fortification may travel along them, including the
/// Jeddah ↔ Riyadh route requested by the game's owner.
const List<(String, String)> seaRoutes = [
  ('jeddah', 'riyadh'),
  ('tabuk', 'qurayyat'),
  ('yanbu', 'jeddah'),
  ('dammam', 'riyadh'),
  ('jazan', 'jeddah'),
  ('haql', 'ula'),
  ('salwa', 'empty_quarter'),
  ('najran', 'riyadh'),
];

/// Island polygons (original irregular blobs), adjacency from land edges
/// plus sea routes, and label anchors.
class TerritoryGeometry {
  TerritoryGeometry._(this.polygons, this.adjacency, this.labelAnchors);

  factory TerritoryGeometry.build() {
    final polygons = <String, List<MapPoint>>{};
    for (final def in territoryDefs) {
      polygons[def.id] = _islandPolygon(def);
    }

    final adjacency = <String, Set<String>>{
      for (final def in territoryDefs) def.id: <String>{},
    };
    for (final (a, b) in [...landEdges, ...seaRoutes]) {
      adjacency[a]!.add(b);
      adjacency[b]!.add(a);
    }

    final labelAnchors = <String, MapPoint>{
      for (final def in territoryDefs) def.id: def.seed,
    };
    return TerritoryGeometry._(polygons, adjacency, labelAnchors);
  }

  final Map<String, List<MapPoint>> polygons;
  final Map<String, Set<String>> adjacency;
  final Map<String, MapPoint> labelAnchors;

  static final TerritoryGeometry instance = TerritoryGeometry.build();

  bool areAdjacent(String a, String b) => adjacency[a]?.contains(b) ?? false;

  bool isSeaRoute(String a, String b) => seaRoutes.any(
    (r) => (r.$1 == a && r.$2 == b) || (r.$1 == b && r.$2 == a),
  );

  /// Returns the island containing [point]; falls back to the nearest
  /// island centre within a generous tap radius so small islands stay
  /// easy to tap on a phone.
  String? territoryAt(MapPoint point) {
    for (final def in territoryDefs) {
      if (_pointInPolygon(point, polygons[def.id]!)) return def.id;
    }
    String? nearest;
    var nearestDistance = 7.0;
    for (final def in territoryDefs) {
      final distance = point.distanceTo(def.seed);
      if (distance < nearestDistance) {
        nearestDistance = distance;
        nearest = def.id;
      }
    }
    return nearest;
  }
}

/// Deterministic irregular island outline around the territory centre.
/// The wobble is seeded by the id so every island has its own shape.
List<MapPoint> _islandPolygon(TerritoryDef def) {
  var seed = 0;
  for (final unit in def.id.codeUnits) {
    seed = (seed * 31 + unit) & 0x7fffffff;
  }
  final random = math.Random(seed);
  const points = 11;
  final wobbles = List<double>.generate(
    points,
    (_) => 0.82 + random.nextDouble() * 0.34,
  );
  return [
    for (var i = 0; i < points; i++)
      MapPoint(
        def.x + math.cos(i / points * 2 * math.pi) * def.radius * wobbles[i],
        def.y +
            math.sin(i / points * 2 * math.pi) * def.radius * 0.88 * wobbles[i],
      ),
  ];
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
