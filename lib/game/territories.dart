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

/// A major landmass ("جزيرة كبرى") on the v3 map, drawn like a small
/// continent: one connected blob of land in a fixed colour, divided
/// internally into its territories by dark borders. Sea separates the
/// landmasses, with dashed sea routes between them.
class IslandGroup {
  const IslandGroup({
    required this.id,
    required this.nameAr,
    required this.centerX,
    required this.centerY,
    required this.radiusX,
    required this.radiusY,
    required this.landColorValue,
  });
  final String id;
  final String nameAr;

  /// Landmass centre and radii in schematic map coordinates
  /// (map is roughly 176 wide, 152 high).
  final double centerX;
  final double centerY;
  final double radiusX;
  final double radiusY;

  /// Fixed land colour of the whole landmass (ARGB). The owner of each
  /// territory is shown by the colour of its troop-count circle.
  final int landColorValue;
}

const List<IslandGroup> islandGroups = [
  IslandGroup(
    id: 'tabuk',
    nameAr: 'جزيرة تبوك',
    centerX: 28,
    centerY: 27,
    radiusX: 24,
    radiusY: 20,
    landColorValue: 0xFFEBD94E,
  ),
  IslandGroup(
    id: 'north',
    nameAr: 'جزيرة الشمال',
    centerX: 82,
    centerY: 23,
    radiusX: 26,
    radiusY: 18,
    landColorValue: 0xFFC9D66B,
  ),
  IslandGroup(
    id: 'hail_qassim',
    nameAr: 'جزيرة حائل والقصيم',
    centerX: 76,
    centerY: 62,
    radiusX: 27,
    radiusY: 19,
    landColorValue: 0xFFF0B35E,
  ),
  IslandGroup(
    id: 'madinah',
    nameAr: 'جزيرة المدينة',
    centerX: 27,
    centerY: 72,
    radiusX: 23,
    radiusY: 20,
    landColorValue: 0xFFB7A6E3,
  ),
  IslandGroup(
    id: 'makkah',
    nameAr: 'جزيرة مكة',
    centerX: 36,
    centerY: 116,
    radiusX: 26,
    radiusY: 20,
    landColorValue: 0xFFF2A65A,
  ),
  IslandGroup(
    id: 'riyadh',
    nameAr: 'جزيرة الرياض',
    centerX: 110,
    centerY: 96,
    radiusX: 28,
    radiusY: 22,
    landColorValue: 0xFFE88CA0,
  ),
  IslandGroup(
    id: 'eastern',
    nameAr: 'جزيرة الشرقية',
    centerX: 146,
    centerY: 52,
    radiusX: 24,
    radiusY: 30,
    landColorValue: 0xFF8FD0C5,
  ),
  IslandGroup(
    id: 'south',
    nameAr: 'جزيرة الجنوب',
    centerX: 92,
    centerY: 134,
    radiusX: 34,
    radiusY: 16,
    landColorValue: 0xFFF2997A,
  ),
];

IslandGroup groupOf(String groupId) =>
    islandGroups.firstWhere((g) => g.id == groupId);

/// One playable territory ("إقليم") inside a landmass.
class TerritoryDef {
  const TerritoryDef({
    required this.id,
    required this.nameAr,
    required this.groupId,
    required this.x,
    required this.y,
    required this.captureBonus,
  });

  final String id;
  final String nameAr;
  final String groupId;

  /// Seed point inside the territory, in schematic map coordinates.
  /// The territory polygon is the part of its landmass closest to this
  /// seed (a Voronoi cell clipped to the landmass outline), so the
  /// territories of one landmass tile it completely with shared borders.
  /// The layout keeps the rough geography of Saudi Arabia (Tabuk
  /// north-west, Riyadh centre, Eastern Province east, Jazan south-west)
  /// while the landmasses themselves are separated by sea.
  final double x;
  final double y;

  /// One-time reward granted every time this territory is captured.
  /// Riyadh is +10 and Diriyah +3, as specified by the game's owner;
  /// the rest are balanced around them.
  final int captureBonus;

  MapPoint get seed => MapPoint(x, y);
}

/// The 54 territories of the v3 map, grouped into 8 landmasses.
const List<TerritoryDef> territoryDefs = [
  // --- جزيرة تبوك ---
  TerritoryDef(
    id: 'haql',
    nameAr: 'حقل',
    groupId: 'tabuk',
    x: 12,
    y: 16,
    captureBonus: 2,
  ),
  TerritoryDef(
    id: 'tabuk',
    nameAr: 'تبوك',
    groupId: 'tabuk',
    x: 28,
    y: 18,
    captureBonus: 5,
  ),
  TerritoryDef(
    id: 'duba',
    nameAr: 'ضباء',
    groupId: 'tabuk',
    x: 14,
    y: 32,
    captureBonus: 3,
  ),
  TerritoryDef(
    id: 'tayma',
    nameAr: 'تيماء',
    groupId: 'tabuk',
    x: 38,
    y: 30,
    captureBonus: 3,
  ),
  TerritoryDef(
    id: 'wajh',
    nameAr: 'الوجه',
    groupId: 'tabuk',
    x: 20,
    y: 42,
    captureBonus: 3,
  ),
  TerritoryDef(
    id: 'umluj',
    nameAr: 'أملج',
    groupId: 'tabuk',
    x: 36,
    y: 42,
    captureBonus: 3,
  ),
  // --- جزيرة الشمال ---
  TerritoryDef(
    id: 'qurayyat',
    nameAr: 'القريات',
    groupId: 'north',
    x: 64,
    y: 14,
    captureBonus: 3,
  ),
  TerritoryDef(
    id: 'turayf',
    nameAr: 'طريف',
    groupId: 'north',
    x: 82,
    y: 12,
    captureBonus: 3,
  ),
  TerritoryDef(
    id: 'arar',
    nameAr: 'عرعر',
    groupId: 'north',
    x: 98,
    y: 18,
    captureBonus: 4,
  ),
  TerritoryDef(
    id: 'sakaka',
    nameAr: 'سكاكا',
    groupId: 'north',
    x: 70,
    y: 28,
    captureBonus: 4,
  ),
  TerritoryDef(
    id: 'domat',
    nameAr: 'دومة الجندل',
    groupId: 'north',
    x: 86,
    y: 29,
    captureBonus: 3,
  ),
  TerritoryDef(
    id: 'rafha',
    nameAr: 'رفحاء',
    groupId: 'north',
    x: 100,
    y: 32,
    captureBonus: 3,
  ),
  // --- جزيرة حائل والقصيم ---
  TerritoryDef(
    id: 'hail',
    nameAr: 'حائل',
    groupId: 'hail_qassim',
    x: 58,
    y: 52,
    captureBonus: 5,
  ),
  TerritoryDef(
    id: 'baqaa',
    nameAr: 'بقعاء',
    groupId: 'hail_qassim',
    x: 76,
    y: 50,
    captureBonus: 3,
  ),
  TerritoryDef(
    id: 'zulfi',
    nameAr: 'الزلفي',
    groupId: 'hail_qassim',
    x: 94,
    y: 56,
    captureBonus: 3,
  ),
  TerritoryDef(
    id: 'buraydah',
    nameAr: 'بريدة',
    groupId: 'hail_qassim',
    x: 82,
    y: 64,
    captureBonus: 5,
  ),
  TerritoryDef(
    id: 'unaizah',
    nameAr: 'عنيزة',
    groupId: 'hail_qassim',
    x: 66,
    y: 66,
    captureBonus: 4,
  ),
  TerritoryDef(
    id: 'rass',
    nameAr: 'الرس',
    groupId: 'hail_qassim',
    x: 54,
    y: 70,
    captureBonus: 3,
  ),
  TerritoryDef(
    id: 'majmaah',
    nameAr: 'المجمعة',
    groupId: 'hail_qassim',
    x: 94,
    y: 72,
    captureBonus: 3,
  ),
  // --- جزيرة المدينة ---
  TerritoryDef(
    id: 'ula',
    nameAr: 'العلا',
    groupId: 'madinah',
    x: 16,
    y: 60,
    captureBonus: 4,
  ),
  TerritoryDef(
    id: 'khaybar',
    nameAr: 'خيبر',
    groupId: 'madinah',
    x: 34,
    y: 59,
    captureBonus: 3,
  ),
  TerritoryDef(
    id: 'yanbu',
    nameAr: 'ينبع',
    groupId: 'madinah',
    x: 12,
    y: 74,
    captureBonus: 4,
  ),
  TerritoryDef(
    id: 'madinah',
    nameAr: 'المدينة',
    groupId: 'madinah',
    x: 28,
    y: 74,
    captureBonus: 7,
  ),
  TerritoryDef(
    id: 'hinakiyah',
    nameAr: 'الحناكية',
    groupId: 'madinah',
    x: 42,
    y: 72,
    captureBonus: 3,
  ),
  TerritoryDef(
    id: 'badr',
    nameAr: 'بدر',
    groupId: 'madinah',
    x: 18,
    y: 86,
    captureBonus: 3,
  ),
  // --- جزيرة مكة ---
  TerritoryDef(
    id: 'rabigh',
    nameAr: 'رابغ',
    groupId: 'makkah',
    x: 18,
    y: 106,
    captureBonus: 3,
  ),
  TerritoryDef(
    id: 'jeddah',
    nameAr: 'جدة',
    groupId: 'makkah',
    x: 32,
    y: 108,
    captureBonus: 7,
  ),
  TerritoryDef(
    id: 'makkah',
    nameAr: 'مكة',
    groupId: 'makkah',
    x: 46,
    y: 104,
    captureBonus: 8,
  ),
  TerritoryDef(
    id: 'taif',
    nameAr: 'الطائف',
    groupId: 'makkah',
    x: 56,
    y: 116,
    captureBonus: 5,
  ),
  TerritoryDef(
    id: 'lith',
    nameAr: 'الليث',
    groupId: 'makkah',
    x: 24,
    y: 126,
    captureBonus: 3,
  ),
  TerritoryDef(
    id: 'qunfudhah',
    nameAr: 'القنفذة',
    groupId: 'makkah',
    x: 42,
    y: 127,
    captureBonus: 3,
  ),
  // --- جزيرة الرياض ---
  TerritoryDef(
    id: 'dawadmi',
    nameAr: 'الدوادمي',
    groupId: 'riyadh',
    x: 92,
    y: 84,
    captureBonus: 3,
  ),
  TerritoryDef(
    id: 'afif',
    nameAr: 'عفيف',
    groupId: 'riyadh',
    x: 90,
    y: 96,
    captureBonus: 2,
  ),
  TerritoryDef(
    id: 'shaqra',
    nameAr: 'شقراء',
    groupId: 'riyadh',
    x: 104,
    y: 82,
    captureBonus: 3,
  ),
  TerritoryDef(
    id: 'diriyah',
    nameAr: 'الدرعية',
    groupId: 'riyadh',
    x: 116,
    y: 88,
    captureBonus: 3,
  ),
  TerritoryDef(
    id: 'riyadh',
    nameAr: 'الرياض',
    groupId: 'riyadh',
    x: 128,
    y: 96,
    captureBonus: 10,
  ),
  TerritoryDef(
    id: 'kharj',
    nameAr: 'الخرج',
    groupId: 'riyadh',
    x: 120,
    y: 108,
    captureBonus: 4,
  ),
  TerritoryDef(
    id: 'aflaj',
    nameAr: 'الأفلاج',
    groupId: 'riyadh',
    x: 104,
    y: 110,
    captureBonus: 3,
  ),
  TerritoryDef(
    id: 'wadi_dawasir',
    nameAr: 'وادي الدواسر',
    groupId: 'riyadh',
    x: 88,
    y: 106,
    captureBonus: 3,
  ),
  // --- جزيرة الشرقية ---
  TerritoryDef(
    id: 'hafar',
    nameAr: 'حفر الباطن',
    groupId: 'eastern',
    x: 136,
    y: 32,
    captureBonus: 4,
  ),
  TerritoryDef(
    id: 'khafji',
    nameAr: 'الخفجي',
    groupId: 'eastern',
    x: 154,
    y: 30,
    captureBonus: 3,
  ),
  TerritoryDef(
    id: 'jubail',
    nameAr: 'الجبيل',
    groupId: 'eastern',
    x: 158,
    y: 46,
    captureBonus: 4,
  ),
  TerritoryDef(
    id: 'dammam',
    nameAr: 'الدمام',
    groupId: 'eastern',
    x: 146,
    y: 56,
    captureBonus: 6,
  ),
  TerritoryDef(
    id: 'ahsa',
    nameAr: 'الأحساء',
    groupId: 'eastern',
    x: 136,
    y: 68,
    captureBonus: 5,
  ),
  TerritoryDef(
    id: 'salwa',
    nameAr: 'سلوى',
    groupId: 'eastern',
    x: 156,
    y: 70,
    captureBonus: 2,
  ),
  TerritoryDef(
    id: 'yabrin',
    nameAr: 'يبرين',
    groupId: 'eastern',
    x: 138,
    y: 76,
    captureBonus: 2,
  ),
  // --- جزيرة الجنوب ---
  TerritoryDef(
    id: 'baha',
    nameAr: 'الباحة',
    groupId: 'south',
    x: 68,
    y: 126,
    captureBonus: 3,
  ),
  TerritoryDef(
    id: 'bisha',
    nameAr: 'بيشة',
    groupId: 'south',
    x: 80,
    y: 132,
    captureBonus: 3,
  ),
  TerritoryDef(
    id: 'abha',
    nameAr: 'أبها',
    groupId: 'south',
    x: 72,
    y: 142,
    captureBonus: 5,
  ),
  TerritoryDef(
    id: 'khamis',
    nameAr: 'خميس مشيط',
    groupId: 'south',
    x: 88,
    y: 140,
    captureBonus: 4,
  ),
  TerritoryDef(
    id: 'jazan',
    nameAr: 'جازان',
    groupId: 'south',
    x: 64,
    y: 138,
    captureBonus: 4,
  ),
  TerritoryDef(
    id: 'najran',
    nameAr: 'نجران',
    groupId: 'south',
    x: 104,
    y: 136,
    captureBonus: 4,
  ),
  TerritoryDef(
    id: 'sharurah',
    nameAr: 'شرورة',
    groupId: 'south',
    x: 114,
    y: 128,
    captureBonus: 3,
  ),
  TerritoryDef(
    id: 'empty_quarter',
    nameAr: 'الربع الخالي',
    groupId: 'south',
    x: 112,
    y: 143,
    captureBonus: 2,
  ),
];

/// Land bridges / short crossings inside and between neighbouring landmasses.
const List<(String, String)> landEdges = [
  // Tabuk landmass
  ('haql', 'tabuk'), ('haql', 'duba'), ('tabuk', 'duba'), ('tabuk', 'tayma'),
  ('duba', 'wajh'), ('wajh', 'umluj'), ('tayma', 'umluj'),
  // North landmass
  ('qurayyat', 'turayf'), ('qurayyat', 'sakaka'), ('turayf', 'arar'),
  ('turayf', 'sakaka'), ('sakaka', 'domat'), ('arar', 'domat'),
  ('domat', 'rafha'), ('arar', 'rafha'),
  // Hail & Qassim landmass
  ('hail', 'baqaa'), ('hail', 'unaizah'), ('hail', 'rass'),
  ('baqaa', 'buraydah'), ('buraydah', 'unaizah'), ('unaizah', 'rass'),
  ('buraydah', 'zulfi'), ('zulfi', 'majmaah'), ('buraydah', 'majmaah'),
  // Madinah landmass
  ('ula', 'khaybar'), ('ula', 'madinah'), ('khaybar', 'madinah'),
  ('khaybar', 'hinakiyah'), ('madinah', 'hinakiyah'), ('madinah', 'yanbu'),
  ('yanbu', 'badr'), ('madinah', 'badr'),
  // Makkah landmass
  ('rabigh', 'jeddah'), ('jeddah', 'makkah'), ('makkah', 'taif'),
  ('jeddah', 'lith'), ('lith', 'qunfudhah'), ('makkah', 'qunfudhah'),
  ('taif', 'baha'),
  // Riyadh landmass
  ('dawadmi', 'shaqra'), ('dawadmi', 'afif'), ('shaqra', 'diriyah'),
  ('diriyah', 'riyadh'), ('riyadh', 'kharj'), ('kharj', 'aflaj'),
  ('aflaj', 'wadi_dawasir'), ('afif', 'wadi_dawasir'),
  ('shaqra', 'majmaah'), ('diriyah', 'majmaah'),
  // Eastern landmass
  ('hafar', 'khafji'), ('khafji', 'jubail'), ('jubail', 'dammam'),
  ('dammam', 'ahsa'), ('ahsa', 'salwa'), ('ahsa', 'yabrin'),
  ('hafar', 'jubail'),
  // South landmass
  ('baha', 'bisha'), ('bisha', 'khamis'), ('bisha', 'abha'),
  ('abha', 'khamis'), ('abha', 'jazan'), ('khamis', 'najran'),
  ('najran', 'sharurah'), ('sharurah', 'empty_quarter'),
  // Short crossings between neighbouring landmasss
  ('tayma', 'hail'), ('wajh', 'ula'), ('umluj', 'yanbu'),
  ('khaybar', 'rass'), ('hinakiyah', 'dawadmi'), ('badr', 'rabigh'),
  ('rafha', 'hafar'), ('baqaa', 'sakaka'), ('taif', 'afif'),
  ('bisha', 'wadi_dawasir'), ('najran', 'aflaj'), ('sharurah', 'kharj'),
  ('kharj', 'ahsa'), ('yabrin', 'empty_quarter'),
];

/// Long sea routes between distant landmasss, drawn as dashed lines.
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

/// Landmass outlines, territory polygons (Voronoi cells of the seeds
/// clipped to their landmass outline, so territories tile each landmass
/// with shared internal borders), adjacency from land edges plus sea
/// routes, and label anchors.
class TerritoryGeometry {
  TerritoryGeometry._(
    this.polygons,
    this.groupOutlines,
    this.adjacency,
    this.labelAnchors,
  );

  factory TerritoryGeometry.build() {
    final groupOutlines = <String, List<MapPoint>>{
      for (final group in islandGroups) group.id: _landmassOutline(group),
    };

    final polygons = <String, List<MapPoint>>{};
    for (final def in territoryDefs) {
      var cell = groupOutlines[def.groupId]!;
      for (final other in territoryDefs) {
        if (other.groupId != def.groupId || other.id == def.id) continue;
        cell = _clipCloserTo(cell, def.seed, other.seed);
      }
      polygons[def.id] = cell;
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
    return TerritoryGeometry._(
      polygons,
      groupOutlines,
      adjacency,
      labelAnchors,
    );
  }

  /// Territory polygons; the territories of one landmass exactly tile
  /// that landmass outline.
  final Map<String, List<MapPoint>> polygons;

  /// Outline polygon of each landmass, keyed by group id.
  final Map<String, List<MapPoint>> groupOutlines;
  final Map<String, Set<String>> adjacency;
  final Map<String, MapPoint> labelAnchors;

  static final TerritoryGeometry instance = TerritoryGeometry.build();

  bool areAdjacent(String a, String b) => adjacency[a]?.contains(b) ?? false;

  bool isSeaRoute(String a, String b) => seaRoutes.any(
    (r) => (r.$1 == a && r.$2 == b) || (r.$1 == b && r.$2 == a),
  );

  /// True when [a] and [b] belong to different landmasses, so the
  /// connection between them crosses sea and is drawn dashed.
  bool crossesSea(String a, String b) =>
      territoryDefs.firstWhere((d) => d.id == a).groupId !=
      territoryDefs.firstWhere((d) => d.id == b).groupId;

  /// Returns the territory containing [point]; falls back to the nearest
  /// seed within a generous tap radius so edge territories stay easy to
  /// tap on a phone.
  String? territoryAt(MapPoint point) {
    for (final def in territoryDefs) {
      if (_pointInPolygon(point, polygons[def.id]!)) return def.id;
    }
    String? nearest;
    var nearestDistance = 9.0;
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

/// Original irregular landmass outline: an ellipse whose radius wobbles
/// smoothly with angle (seeded by the group id), like a small continent
/// coastline.
List<MapPoint> _landmassOutline(IslandGroup group) {
  var seed = 0;
  for (final unit in group.id.codeUnits) {
    seed = (seed * 31 + unit) & 0x7fffffff;
  }
  final random = math.Random(seed);
  final phase1 = random.nextDouble() * 2 * math.pi;
  final phase2 = random.nextDouble() * 2 * math.pi;
  const points = 64;
  return [
    for (var i = 0; i < points; i++)
      () {
        final angle = i / points * 2 * math.pi;
        final wobble =
            1 +
            0.03 * math.sin(3 * angle + phase1) +
            0.022 * math.sin(5 * angle + phase2) +
            0.012 * math.sin(8 * angle + phase1 * 2);
        return MapPoint(
          group.centerX + math.cos(angle) * group.radiusX * wobble,
          group.centerY + math.sin(angle) * group.radiusY * wobble,
        );
      }(),
  ];
}

/// Sutherland–Hodgman clip keeping the part of [polygon] that is closer
/// to [seed] than to [other] (one Voronoi half-plane).
List<MapPoint> _clipCloserTo(
  List<MapPoint> polygon,
  MapPoint seed,
  MapPoint other,
) {
  final midX = (seed.x + other.x) / 2;
  final midY = (seed.y + other.y) / 2;
  final dx = other.x - seed.x;
  final dy = other.y - seed.y;
  double side(MapPoint p) => (p.x - midX) * dx + (p.y - midY) * dy;

  final result = <MapPoint>[];
  for (var i = 0; i < polygon.length; i++) {
    final current = polygon[i];
    final previous = polygon[(i + polygon.length - 1) % polygon.length];
    final currentSide = side(current);
    final previousSide = side(previous);
    final currentIn = currentSide <= 0;
    final previousIn = previousSide <= 0;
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
