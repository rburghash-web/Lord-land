import 'dart:math' as math;

/// A point in schematic map coordinates (roughly 0..344 wide, 0..304 high).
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
    required this.coastProfile,
    required this.rotationDegrees,
    required this.shapePower,
  });
  final String id;
  final String nameAr;

  /// Landmass centre and radii in schematic map coordinates
  /// (map is 344 wide, 304 high).
  final double centerX;
  final double centerY;
  final double radiusX;
  final double radiusY;

  /// Fixed land colour of the whole landmass (ARGB). The owner of each
  /// territory is shown by the colour of its troop-count circle.
  final int landColorValue;

  /// Sixteen radius multipliers around the coast (starting east,
  /// going clockwise in screen coordinates). Every island has its own
  /// profile, so no two coastlines share the same silhouette.
  final List<double> coastProfile;

  /// Coastline rotation and polar shaping exponent. Together with the
  /// coast profile these give every island its own silhouette: some are
  /// long and pinched, some broad and boxy, none share a template.
  final double rotationDegrees;
  final double shapePower;
}

/// World size of the v5 map. Much larger than v4 (196x180) so islands
/// sit in wider sea and territories have room to breathe; the camera
/// pans/zooms across it on a phone.
const double mapWidth = 344;
const double mapHeight = 304;

const List<IslandGroup> islandGroups = [
  IslandGroup(
    id: 'tabuk',
    nameAr: 'جزيرة تبوك',
    centerX: 48,
    centerY: 42,
    radiusX: 38,
    radiusY: 28,
    landColorValue: 0xFFEBD94E,
    coastProfile: [
      1.10,
      0.92,
      0.84,
      0.96,
      1.14,
      1.02,
      0.88,
      0.82,
      0.94,
      1.08,
      0.98,
      0.86,
      0.90,
      1.04,
      0.96,
      0.88,
    ],
    rotationDegrees: -16,
    shapePower: 1.18,
  ),
  IslandGroup(
    id: 'north',
    nameAr: 'جزيرة الشمال',
    centerX: 152,
    centerY: 36,
    radiusX: 45,
    radiusY: 25,
    landColorValue: 0xFFC9D66B,
    coastProfile: [
      0.94,
      1.08,
      1.00,
      0.86,
      0.92,
      1.10,
      0.98,
      0.84,
      0.90,
      1.04,
      0.96,
      0.82,
      0.90,
      1.02,
      1.12,
      0.92,
    ],
    rotationDegrees: 5,
    shapePower: 0.78,
  ),
  IslandGroup(
    id: 'hail_qassim',
    nameAr: 'جزيرة حائل والقصيم',
    centerX: 138,
    centerY: 112,
    radiusX: 42,
    radiusY: 31,
    landColorValue: 0xFFF0B35E,
    coastProfile: [
      1.04,
      0.86,
      0.94,
      1.14,
      0.90,
      0.82,
      1.00,
      1.08,
      0.88,
      0.94,
      1.12,
      0.90,
      0.84,
      0.98,
      1.06,
      0.90,
    ],
    rotationDegrees: -7,
    shapePower: 0.92,
  ),
  IslandGroup(
    id: 'madinah',
    nameAr: 'جزيرة المدينة',
    centerX: 46,
    centerY: 132,
    radiusX: 35,
    radiusY: 37,
    landColorValue: 0xFFB7A6E3,
    coastProfile: [
      0.90,
      1.10,
      0.96,
      0.84,
      0.94,
      1.14,
      0.88,
      0.82,
      0.92,
      1.06,
      0.86,
      0.98,
      1.10,
      0.90,
      0.84,
      1.00,
    ],
    rotationDegrees: 11,
    shapePower: 1.28,
  ),
  IslandGroup(
    id: 'makkah',
    nameAr: 'جزيرة مكة',
    centerX: 62,
    centerY: 224,
    radiusX: 43,
    radiusY: 32,
    landColorValue: 0xFFF2A65A,
    coastProfile: [
      1.12,
      0.94,
      0.84,
      0.98,
      0.88,
      1.06,
      0.92,
      0.82,
      1.00,
      1.14,
      0.90,
      0.86,
      0.98,
      1.08,
      0.90,
      0.84,
    ],
    rotationDegrees: -13,
    shapePower: 1.05,
  ),
  IslandGroup(
    id: 'riyadh',
    nameAr: 'جزيرة الرياض',
    centerX: 214,
    centerY: 180,
    radiusX: 47,
    radiusY: 36,
    landColorValue: 0xFFE88CA0,
    coastProfile: [
      0.96,
      1.12,
      0.92,
      0.86,
      1.04,
      0.90,
      1.00,
      0.84,
      0.94,
      1.10,
      0.88,
      0.98,
      0.82,
      1.04,
      1.08,
      0.92,
    ],
    rotationDegrees: 7,
    shapePower: 0.84,
  ),
  IslandGroup(
    id: 'eastern',
    nameAr: 'جزيرة الشرقية',
    centerX: 288,
    centerY: 94,
    radiusX: 36,
    radiusY: 53,
    landColorValue: 0xFF8FD0C5,
    coastProfile: [
      0.88,
      0.98,
      1.12,
      0.94,
      0.84,
      0.96,
      1.08,
      0.90,
      0.82,
      0.94,
      1.04,
      0.88,
      0.92,
      1.10,
      0.92,
      0.86,
    ],
    rotationDegrees: -5,
    shapePower: 1.22,
  ),
  IslandGroup(
    id: 'south',
    nameAr: 'جزيرة الجنوب',
    centerX: 178,
    centerY: 264,
    radiusX: 61,
    radiusY: 27,
    landColorValue: 0xFFF2997A,
    coastProfile: [
      1.06,
      0.90,
      0.98,
      0.86,
      0.92,
      1.12,
      0.90,
      0.84,
      0.96,
      1.08,
      0.92,
      0.86,
      0.98,
      1.04,
      0.88,
      0.94,
    ],
    rotationDegrees: 3,
    shapePower: 0.74,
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

/// The 54 territories of the v5 map, grouped into 8 landmasses.
const List<TerritoryDef> territoryDefs = [
  // --- جزيرة تبوك ---
  TerritoryDef(
    id: 'haql',
    nameAr: 'حقل',
    groupId: 'tabuk',
    x: 26.7,
    y: 29.0,
    captureBonus: 2,
  ),
  TerritoryDef(
    id: 'tabuk',
    nameAr: 'تبوك',
    groupId: 'tabuk',
    x: 48.0,
    y: 31.4,
    captureBonus: 5,
  ),
  TerritoryDef(
    id: 'duba',
    nameAr: 'ضباء',
    groupId: 'tabuk',
    x: 29.5,
    y: 47.9,
    captureBonus: 3,
  ),
  TerritoryDef(
    id: 'tayma',
    nameAr: 'تيماء',
    groupId: 'tabuk',
    x: 61.4,
    y: 45.5,
    captureBonus: 3,
  ),
  TerritoryDef(
    id: 'wajh',
    nameAr: 'الوجه',
    groupId: 'tabuk',
    x: 37.4,
    y: 59.7,
    captureBonus: 3,
  ),
  TerritoryDef(
    id: 'umluj',
    nameAr: 'أملج',
    groupId: 'tabuk',
    x: 58.6,
    y: 59.7,
    captureBonus: 3,
  ),
  // --- جزيرة الشمال ---
  TerritoryDef(
    id: 'qurayyat',
    nameAr: 'القريات',
    groupId: 'north',
    x: 125.8,
    y: 25.6,
    captureBonus: 3,
  ),
  TerritoryDef(
    id: 'turayf',
    nameAr: 'طريف',
    groupId: 'north',
    x: 152.0,
    y: 23.2,
    captureBonus: 3,
  ),
  TerritoryDef(
    id: 'arar',
    nameAr: 'عرعر',
    groupId: 'north',
    x: 175.3,
    y: 30.1,
    captureBonus: 4,
  ),
  TerritoryDef(
    id: 'sakaka',
    nameAr: 'سكاكا',
    groupId: 'north',
    x: 134.5,
    y: 41.9,
    captureBonus: 4,
  ),
  TerritoryDef(
    id: 'domat',
    nameAr: 'دومة الجندل',
    groupId: 'north',
    x: 157.8,
    y: 43.1,
    captureBonus: 3,
  ),
  TerritoryDef(
    id: 'rafha',
    nameAr: 'رفحاء',
    groupId: 'north',
    x: 178.2,
    y: 46.4,
    captureBonus: 3,
  ),
  // --- جزيرة حائل والقصيم ---
  TerritoryDef(
    id: 'hail',
    nameAr: 'حائل',
    groupId: 'hail_qassim',
    x: 114.5,
    y: 98.4,
    captureBonus: 5,
  ),
  TerritoryDef(
    id: 'baqaa',
    nameAr: 'بقعاء',
    groupId: 'hail_qassim',
    x: 138.0,
    y: 95.6,
    captureBonus: 3,
  ),
  TerritoryDef(
    id: 'zulfi',
    nameAr: 'الزلفي',
    groupId: 'hail_qassim',
    x: 161.5,
    y: 103.8,
    captureBonus: 3,
  ),
  TerritoryDef(
    id: 'buraydah',
    nameAr: 'بريدة',
    groupId: 'hail_qassim',
    x: 145.8,
    y: 114.8,
    captureBonus: 5,
  ),
  TerritoryDef(
    id: 'unaizah',
    nameAr: 'عنيزة',
    groupId: 'hail_qassim',
    x: 124.9,
    y: 117.4,
    captureBonus: 4,
  ),
  TerritoryDef(
    id: 'rass',
    nameAr: 'الرس',
    groupId: 'hail_qassim',
    x: 109.2,
    y: 123.0,
    captureBonus: 3,
  ),
  TerritoryDef(
    id: 'majmaah',
    nameAr: 'المجمعة',
    groupId: 'hail_qassim',
    x: 161.5,
    y: 125.6,
    captureBonus: 3,
  ),
  // --- جزيرة المدينة ---
  TerritoryDef(
    id: 'ula',
    nameAr: 'العلا',
    groupId: 'madinah',
    x: 32.0,
    y: 113.3,
    captureBonus: 4,
  ),
  TerritoryDef(
    id: 'khaybar',
    nameAr: 'خيبر',
    groupId: 'madinah',
    x: 55.0,
    y: 111.8,
    captureBonus: 3,
  ),
  TerritoryDef(
    id: 'yanbu',
    nameAr: 'ينبع',
    groupId: 'madinah',
    x: 26.8,
    y: 135.0,
    captureBonus: 4,
  ),
  TerritoryDef(
    id: 'madinah',
    nameAr: 'المدينة',
    groupId: 'madinah',
    x: 47.2,
    y: 135.0,
    captureBonus: 7,
  ),
  TerritoryDef(
    id: 'hinakiyah',
    nameAr: 'الحناكية',
    groupId: 'madinah',
    x: 65.2,
    y: 132.0,
    captureBonus: 3,
  ),
  TerritoryDef(
    id: 'badr',
    nameAr: 'بدر',
    groupId: 'madinah',
    x: 34.4,
    y: 153.7,
    captureBonus: 3,
  ),
  // --- جزيرة مكة ---
  TerritoryDef(
    id: 'rabigh',
    nameAr: 'رابغ',
    groupId: 'makkah',
    x: 37.0,
    y: 210.6,
    captureBonus: 3,
  ),
  TerritoryDef(
    id: 'jeddah',
    nameAr: 'جدة',
    groupId: 'makkah',
    x: 56.4,
    y: 213.2,
    captureBonus: 7,
  ),
  TerritoryDef(
    id: 'makkah',
    nameAr: 'مكة',
    groupId: 'makkah',
    x: 75.9,
    y: 207.8,
    captureBonus: 8,
  ),
  TerritoryDef(
    id: 'taif',
    nameAr: 'الطائف',
    groupId: 'makkah',
    x: 89.7,
    y: 224.0,
    captureBonus: 5,
  ),
  TerritoryDef(
    id: 'lith',
    nameAr: 'الليث',
    groupId: 'makkah',
    x: 45.3,
    y: 237.4,
    captureBonus: 3,
  ),
  TerritoryDef(
    id: 'qunfudhah',
    nameAr: 'القنفذة',
    groupId: 'makkah',
    x: 70.3,
    y: 238.8,
    captureBonus: 3,
  ),
  // --- جزيرة الرياض ---
  TerritoryDef(
    id: 'dawadmi',
    nameAr: 'الدوادمي',
    groupId: 'riyadh',
    x: 188.6,
    y: 163.6,
    captureBonus: 3,
  ),
  TerritoryDef(
    id: 'afif',
    nameAr: 'عفيف',
    groupId: 'riyadh',
    x: 185.8,
    y: 180.0,
    captureBonus: 2,
  ),
  TerritoryDef(
    id: 'shaqra',
    nameAr: 'شقراء',
    groupId: 'riyadh',
    x: 205.6,
    y: 160.7,
    captureBonus: 3,
  ),
  TerritoryDef(
    id: 'diriyah',
    nameAr: 'الدرعية',
    groupId: 'riyadh',
    x: 222.4,
    y: 169.0,
    captureBonus: 3,
  ),
  TerritoryDef(
    id: 'riyadh',
    nameAr: 'الرياض',
    groupId: 'riyadh',
    x: 239.4,
    y: 180.0,
    captureBonus: 10,
  ),
  TerritoryDef(
    id: 'kharj',
    nameAr: 'الخرج',
    groupId: 'riyadh',
    x: 228.1,
    y: 196.4,
    captureBonus: 4,
  ),
  TerritoryDef(
    id: 'aflaj',
    nameAr: 'الأفلاج',
    groupId: 'riyadh',
    x: 205.6,
    y: 199.3,
    captureBonus: 3,
  ),
  TerritoryDef(
    id: 'wadi_dawasir',
    nameAr: 'وادي الدواسر',
    groupId: 'riyadh',
    x: 183.0,
    y: 193.8,
    captureBonus: 3,
  ),
  // --- جزيرة الشرقية ---
  TerritoryDef(
    id: 'hafar',
    nameAr: 'حفر الباطن',
    groupId: 'eastern',
    x: 275.4,
    y: 64.3,
    captureBonus: 4,
  ),
  TerritoryDef(
    id: 'khafji',
    nameAr: 'الخفجي',
    groupId: 'eastern',
    x: 298.0,
    y: 61.4,
    captureBonus: 3,
  ),
  TerritoryDef(
    id: 'jubail',
    nameAr: 'الجبيل',
    groupId: 'eastern',
    x: 303.1,
    y: 85.2,
    captureBonus: 4,
  ),
  TerritoryDef(
    id: 'dammam',
    nameAr: 'الدمام',
    groupId: 'eastern',
    x: 288.0,
    y: 99.9,
    captureBonus: 6,
  ),
  TerritoryDef(
    id: 'ahsa',
    nameAr: 'الأحساء',
    groupId: 'eastern',
    x: 275.4,
    y: 117.8,
    captureBonus: 5,
  ),
  TerritoryDef(
    id: 'salwa',
    nameAr: 'سلوى',
    groupId: 'eastern',
    x: 300.6,
    y: 120.7,
    captureBonus: 2,
  ),
  TerritoryDef(
    id: 'yabrin',
    nameAr: 'يبرين',
    groupId: 'eastern',
    x: 278.0,
    y: 129.7,
    captureBonus: 2,
  ),
  // --- جزيرة الجنوب ---
  TerritoryDef(
    id: 'baha',
    nameAr: 'الباحة',
    groupId: 'south',
    x: 141.9,
    y: 252.7,
    captureBonus: 3,
  ),
  TerritoryDef(
    id: 'bisha',
    nameAr: 'بيشة',
    groupId: 'south',
    x: 159.9,
    y: 261.1,
    captureBonus: 3,
  ),
  TerritoryDef(
    id: 'abha',
    nameAr: 'أبها',
    groupId: 'south',
    x: 147.8,
    y: 275.3,
    captureBonus: 5,
  ),
  TerritoryDef(
    id: 'khamis',
    nameAr: 'خميس مشيط',
    groupId: 'south',
    x: 171.9,
    y: 272.6,
    captureBonus: 4,
  ),
  TerritoryDef(
    id: 'jazan',
    nameAr: 'جازان',
    groupId: 'south',
    x: 135.8,
    y: 269.7,
    captureBonus: 4,
  ),
  TerritoryDef(
    id: 'najran',
    nameAr: 'نجران',
    groupId: 'south',
    x: 196.1,
    y: 266.9,
    captureBonus: 4,
  ),
  TerritoryDef(
    id: 'sharurah',
    nameAr: 'شرورة',
    groupId: 'south',
    x: 211.2,
    y: 255.4,
    captureBonus: 3,
  ),
  TerritoryDef(
    id: 'empty_quarter',
    nameAr: 'الربع الخالي',
    groupId: 'south',
    x: 208.2,
    y: 276.7,
    captureBonus: 2,
  ),
];

/// The eight islands form one ring of geographic neighbours: each
/// island touches exactly two nearby islands, so a player who owns a
/// whole island can only be attacked (or crossed) through its two
/// external entrances, and no sea route crosses the whole map.
/// Ring order: Tabuk → North → Eastern → Riyadh → South → Makkah →
/// Madinah → Hail & Qassim → back to Tabuk.
const List<(String, String)> islandLinks = [
  ('tabuk', 'north'),
  ('north', 'eastern'),
  ('eastern', 'riyadh'),
  ('riyadh', 'south'),
  ('south', 'makkah'),
  ('makkah', 'madinah'),
  ('madinah', 'hail_qassim'),
  ('hail_qassim', 'tabuk'),
];

/// The only sea crossings in the game: exactly one short route per
/// island link, landing on a distinct coastal entrance territory at
/// each end, chosen as the closest practical pair between the two
/// neighbouring islands. Every island therefore has exactly two
/// external entrances in total, and there is no other way to attack
/// or fortify between islands.
const List<(String, String)> seaRoutes = [
  ('tayma', 'qurayyat'), // Tabuk island ↔ North island
  ('rafha', 'hafar'), // North island ↔ Eastern island
  ('yabrin', 'riyadh'), // Eastern island ↔ Riyadh island
  ('aflaj', 'sharurah'), // Riyadh island ↔ South island
  ('baha', 'taif'), // South island ↔ Makkah island
  ('rabigh', 'badr'), // Makkah island ↔ Madinah island
  ('hinakiyah', 'rass'), // Madinah island ↔ Hail & Qassim island
  ('hail', 'umluj'), // Hail & Qassim island ↔ Tabuk island
];

/// The two external entrance territories of each island, derived from
/// [seaRoutes]: the only territories through which another island can
/// attack or cross into this one.
Map<String, Set<String>> get islandEntrances {
  final groupOf = {for (final d in territoryDefs) d.id: d.groupId};
  final entrances = <String, Set<String>>{
    for (final group in islandGroups) group.id: <String>{},
  };
  for (final (a, b) in seaRoutes) {
    entrances[groupOf[a]]!.add(a);
    entrances[groupOf[b]]!.add(b);
  }
  return entrances;
}

/// Landmass outlines, territory polygons (Voronoi cells of the seeds
/// clipped to their landmass outline, so territories tile each landmass
/// with shared internal borders), adjacency derived from those shared
/// borders plus the dashed sea gates, and label anchors. Deriving
/// adjacency from the drawn geometry guarantees that two territories
/// sharing a visible border can always attack each other (the v3 bug
/// where Yanbu could not attack neighbouring AlUla).
class TerritoryGeometry {
  TerritoryGeometry._(
    this.polygons,
    this.rawPolygons,
    this.groupOutlines,
    this.adjacency,
    this.labelAnchors,
    this.sharedBorderLengths,
  );

  factory TerritoryGeometry.build() {
    final groupOutlines = <String, List<MapPoint>>{
      for (final group in islandGroups) group.id: _landmassOutline(group),
    };

    final rawPolygons = <String, List<MapPoint>>{};
    for (final def in territoryDefs) {
      var cell = groupOutlines[def.groupId]!;
      for (final other in territoryDefs) {
        if (other.groupId != def.groupId || other.id == def.id) continue;
        cell = _clipCloserTo(cell, def.seed, other.seed);
      }
      rawPolygons[def.id] = cell;
    }
    // Display polygons are pulled toward each territory's seed, so a
    // clear sandy gap separates neighbouring territories on the bigger
    // v5 map. Adjacency/hit-testing use the raw tiling cells, so the
    // gaps never change who borders whom.
    final polygons = <String, List<MapPoint>>{
      for (final def in territoryDefs)
        def.id: [
          for (final point in rawPolygons[def.id]!)
            MapPoint(
              def.seed.x + (point.x - def.seed.x) * territoryGapShrink,
              def.seed.y + (point.y - def.seed.y) * territoryGapShrink,
            ),
        ],
    };

    // Adjacency inside an island comes from the geometry itself: two
    // territories are neighbours exactly when their drawn polygons
    // share a border segment of meaningful length. Between islands,
    // only the dashed sea gates connect territories.
    final sharedBorderLengths = <String, double>{};
    final adjacency = <String, Set<String>>{
      for (final def in territoryDefs) def.id: <String>{},
    };
    for (var i = 0; i < territoryDefs.length; i++) {
      for (var j = i + 1; j < territoryDefs.length; j++) {
        final a = territoryDefs[i];
        final b = territoryDefs[j];
        if (a.groupId != b.groupId) continue;
        final shared = _sharedBorderLength(
          rawPolygons[a.id]!,
          rawPolygons[b.id]!,
        );
        if (shared > 0.05) {
          sharedBorderLengths['${a.id}|${b.id}'] = shared;
        }
        if (shared > 0.8) {
          adjacency[a.id]!.add(b.id);
          adjacency[b.id]!.add(a.id);
        }
      }
    }
    for (final (a, b) in seaRoutes) {
      adjacency[a]!.add(b);
      adjacency[b]!.add(a);
    }

    final labelAnchors = <String, MapPoint>{
      for (final def in territoryDefs) def.id: def.seed,
    };
    return TerritoryGeometry._(
      polygons,
      rawPolygons,
      groupOutlines,
      adjacency,
      labelAnchors,
      sharedBorderLengths,
    );
  }

  /// Display territory polygons, shrunk toward their seeds so visible
  /// gaps separate neighbouring territories.
  final Map<String, List<MapPoint>> polygons;

  /// Unshrunk Voronoi cells; the territories of one landmass exactly
  /// tile that landmass outline. Used for adjacency and hit-testing.
  final Map<String, List<MapPoint>> rawPolygons;

  /// How far display polygons are pulled toward their seeds (1 = no
  /// gap). 0.89 leaves a clear sandy separation between territories.
  static const double territoryGapShrink = 0.89;

  /// Outline polygon of each landmass, keyed by group id.
  final Map<String, List<MapPoint>> groupOutlines;
  final Map<String, Set<String>> adjacency;
  final Map<String, MapPoint> labelAnchors;

  /// Length of the drawn border shared by each same-island pair,
  /// keyed 'a|b' in [territoryDefs] order. Pairs sharing more than
  /// 0.8 map units are adjacent; tests audit this against [adjacency]
  /// so the visible map and the rules can never drift apart again.
  final Map<String, double> sharedBorderLengths;

  double sharedBorderBetween(String a, String b) =>
      sharedBorderLengths['$a|$b'] ?? sharedBorderLengths['$b|$a'] ?? 0;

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
      if (_pointInPolygon(point, rawPolygons[def.id]!)) return def.id;
    }
    String? nearest;
    var nearestDistance = 15.0;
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

/// Original irregular island outline: an ellipse scaled by the
/// island's own 16-point coast profile (smoothly interpolated), so
/// each island has a distinct, clearly fractured coastline rather
/// than the same wobbling oval.
List<MapPoint> _landmassOutline(IslandGroup group) {
  const points = 160;
  final profile = group.coastProfile;
  final rotation = group.rotationDegrees * math.pi / 180;
  double shaped(double value) =>
      value.sign * math.pow(value.abs(), group.shapePower).toDouble();
  return [
    for (var i = 0; i < points; i++)
      () {
        final angle = i / points * 2 * math.pi;
        final position = i / points * profile.length;
        final index = position.floor() % profile.length;
        final fraction = position - position.floor();
        final smooth = fraction * fraction * (3 - 2 * fraction);
        final rawScale =
            profile[index] * (1 - smooth) +
            profile[(index + 1) % profile.length] * smooth;
        // Amplify each island's own profile and add two gentle
        // harmonics (phase/frequency seeded by the island id) so the
        // coasts read as organic, wavy cartoon islands with lobes and
        // bays, never as matching ovals.
        final seed = group.id.codeUnits.fold<int>(0, (a, b) => a + b);
        final wobble =
            math.sin(angle * 3 + seed * 0.7) * 0.030 +
            math.sin(angle * (5 + seed % 3) + seed * 1.3) * 0.018;
        final scale = (1 + (rawScale - 1) * 1.45 + wobble).clamp(0.70, 1.26);
        final localX = shaped(math.cos(angle)) * group.radiusX * scale;
        final localY = shaped(math.sin(angle)) * group.radiusY * scale;
        return MapPoint(
          group.centerX +
              localX * math.cos(rotation) -
              localY * math.sin(rotation),
          group.centerY +
              localX * math.sin(rotation) +
              localY * math.cos(rotation),
        );
      }(),
  ];
}

/// Total length of border shared by two territory polygons: the sum
/// of overlaps between collinear edges. Voronoi neighbours share
/// exactly one such edge; territories that merely touch at a point
/// share ~0.
double _sharedBorderLength(List<MapPoint> a, List<MapPoint> b) {
  var total = 0.0;
  for (var i = 0; i < a.length; i++) {
    final a1 = a[i];
    final a2 = a[(i + 1) % a.length];
    final dx = a2.x - a1.x;
    final dy = a2.y - a1.y;
    final length = math.sqrt(dx * dx + dy * dy);
    if (length < 1e-9) continue;
    final ux = dx / length;
    final uy = dy / length;
    double distanceFromLine(MapPoint p) =>
        ((p.x - a1.x) * uy - (p.y - a1.y) * ux).abs();
    double projection(MapPoint p) => (p.x - a1.x) * ux + (p.y - a1.y) * uy;
    for (var j = 0; j < b.length; j++) {
      final b1 = b[j];
      final b2 = b[(j + 1) % b.length];
      if (distanceFromLine(b1) > 1e-6 || distanceFromLine(b2) > 1e-6) {
        continue;
      }
      final start = math.max(0.0, math.min(projection(b1), projection(b2)));
      final end = math.min(length, math.max(projection(b1), projection(b2)));
      if (end > start) total += end - start;
    }
  }
  return total;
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
