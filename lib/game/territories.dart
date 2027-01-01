import 'dart:math' as math;

/// A point in schematic map coordinates (roughly 0..196 wide, 0..180 high).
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
  });
  final String id;
  final String nameAr;

  /// Landmass centre and radii in schematic map coordinates
  /// (map is roughly 196 wide, 180 high).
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
}

const List<IslandGroup> islandGroups = [
  IslandGroup(
    id: 'tabuk',
    nameAr: 'جزيرة تبوك',
    centerX: 30,
    centerY: 28,
    radiusX: 25,
    radiusY: 19,
    landColorValue: 0xFFEBD94E,
    coastProfile: [
      1.02,
      0.94,
      0.88,
      0.96,
      1.05,
      0.98,
      0.90,
      0.86,
      0.94,
      1.03,
      0.97,
      0.89,
      0.92,
      1.00,
      0.95,
      0.90,
    ],
  ),
  IslandGroup(
    id: 'north',
    nameAr: 'جزيرة الشمال',
    centerX: 92,
    centerY: 24,
    radiusX: 28,
    radiusY: 17,
    landColorValue: 0xFFC9D66B,
    coastProfile: [
      0.96,
      1.04,
      0.98,
      0.90,
      0.94,
      1.02,
      0.97,
      0.89,
      0.93,
      1.00,
      0.95,
      0.88,
      0.92,
      0.99,
      1.03,
      0.94,
    ],
  ),
  IslandGroup(
    id: 'hail_qassim',
    nameAr: 'جزيرة حائل والقصيم',
    centerX: 84,
    centerY: 68,
    radiusX: 27,
    radiusY: 20,
    landColorValue: 0xFFF0B35E,
    coastProfile: [
      1.00,
      0.90,
      0.96,
      1.05,
      0.93,
      0.87,
      0.98,
      1.02,
      0.91,
      0.96,
      1.04,
      0.94,
      0.88,
      0.97,
      1.01,
      0.92,
    ],
  ),
  IslandGroup(
    id: 'madinah',
    nameAr: 'جزيرة المدينة',
    centerX: 29,
    centerY: 80,
    radiusX: 23,
    radiusY: 22,
    landColorValue: 0xFFB7A6E3,
    coastProfile: [
      0.94,
      1.02,
      0.96,
      0.89,
      0.97,
      1.05,
      0.92,
      0.88,
      0.95,
      1.00,
      0.90,
      0.96,
      1.03,
      0.93,
      0.89,
      0.98,
    ],
  ),
  IslandGroup(
    id: 'makkah',
    nameAr: 'جزيرة مكة',
    centerX: 38,
    centerY: 132,
    radiusX: 27,
    radiusY: 21,
    landColorValue: 0xFFF2A65A,
    coastProfile: [
      1.03,
      0.95,
      0.89,
      0.97,
      0.91,
      1.00,
      0.94,
      0.87,
      0.98,
      1.05,
      0.93,
      0.90,
      0.96,
      1.01,
      0.92,
      0.88,
    ],
  ),
  IslandGroup(
    id: 'riyadh',
    nameAr: 'جزيرة الرياض',
    centerX: 126,
    centerY: 108,
    radiusX: 29,
    radiusY: 23,
    landColorValue: 0xFFE88CA0,
    coastProfile: [
      0.97,
      1.05,
      0.94,
      0.90,
      1.00,
      0.92,
      0.98,
      0.89,
      0.95,
      1.03,
      0.91,
      0.97,
      0.88,
      0.99,
      1.02,
      0.93,
    ],
  ),
  IslandGroup(
    id: 'eastern',
    nameAr: 'جزيرة الشرقية',
    centerX: 168,
    centerY: 58,
    radiusX: 24,
    radiusY: 33,
    landColorValue: 0xFF8FD0C5,
    coastProfile: [
      0.92,
      0.98,
      1.04,
      0.95,
      0.89,
      0.97,
      1.02,
      0.93,
      0.88,
      0.96,
      1.00,
      0.91,
      0.95,
      1.03,
      0.94,
      0.90,
    ],
  ),
  IslandGroup(
    id: 'south',
    nameAr: 'جزيرة الجنوب',
    centerX: 104,
    centerY: 156,
    radiusX: 38,
    radiusY: 17,
    landColorValue: 0xFFF2997A,
    coastProfile: [
      1.00,
      0.93,
      0.98,
      0.90,
      0.95,
      1.04,
      0.92,
      0.88,
      0.97,
      1.02,
      0.94,
      0.89,
      0.96,
      1.00,
      0.91,
      0.95,
    ],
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

/// The 54 territories of the v4 map, grouped into 8 landmasses.
const List<TerritoryDef> territoryDefs = [
  // --- جزيرة تبوك ---
  TerritoryDef(
    id: 'haql',
    nameAr: 'حقل',
    groupId: 'tabuk',
    x: 16.0,
    y: 19.2,
    captureBonus: 2,
  ),
  TerritoryDef(
    id: 'tabuk',
    nameAr: 'تبوك',
    groupId: 'tabuk',
    x: 30.0,
    y: 20.8,
    captureBonus: 5,
  ),
  TerritoryDef(
    id: 'duba',
    nameAr: 'ضباء',
    groupId: 'tabuk',
    x: 17.8,
    y: 32.0,
    captureBonus: 3,
  ),
  TerritoryDef(
    id: 'tayma',
    nameAr: 'تيماء',
    groupId: 'tabuk',
    x: 38.8,
    y: 30.4,
    captureBonus: 3,
  ),
  TerritoryDef(
    id: 'wajh',
    nameAr: 'الوجه',
    groupId: 'tabuk',
    x: 23.0,
    y: 40.0,
    captureBonus: 3,
  ),
  TerritoryDef(
    id: 'umluj',
    nameAr: 'أملج',
    groupId: 'tabuk',
    x: 37.0,
    y: 40.0,
    captureBonus: 3,
  ),
  // --- جزيرة الشمال ---
  TerritoryDef(
    id: 'qurayyat',
    nameAr: 'القريات',
    groupId: 'north',
    x: 75.7,
    y: 16.9,
    captureBonus: 3,
  ),
  TerritoryDef(
    id: 'turayf',
    nameAr: 'طريف',
    groupId: 'north',
    x: 92.0,
    y: 15.3,
    captureBonus: 3,
  ),
  TerritoryDef(
    id: 'arar',
    nameAr: 'عرعر',
    groupId: 'north',
    x: 106.5,
    y: 20.0,
    captureBonus: 4,
  ),
  TerritoryDef(
    id: 'sakaka',
    nameAr: 'سكاكا',
    groupId: 'north',
    x: 81.1,
    y: 28.0,
    captureBonus: 4,
  ),
  TerritoryDef(
    id: 'domat',
    nameAr: 'دومة الجندل',
    groupId: 'north',
    x: 95.6,
    y: 28.8,
    captureBonus: 3,
  ),
  TerritoryDef(
    id: 'rafha',
    nameAr: 'رفحاء',
    groupId: 'north',
    x: 108.3,
    y: 31.1,
    captureBonus: 3,
  ),
  // --- جزيرة حائل والقصيم ---
  TerritoryDef(
    id: 'hail',
    nameAr: 'حائل',
    groupId: 'hail_qassim',
    x: 68.9,
    y: 59.2,
    captureBonus: 5,
  ),
  TerritoryDef(
    id: 'baqaa',
    nameAr: 'بقعاء',
    groupId: 'hail_qassim',
    x: 84.0,
    y: 57.4,
    captureBonus: 3,
  ),
  TerritoryDef(
    id: 'zulfi',
    nameAr: 'الزلفي',
    groupId: 'hail_qassim',
    x: 99.1,
    y: 62.7,
    captureBonus: 3,
  ),
  TerritoryDef(
    id: 'buraydah',
    nameAr: 'بريدة',
    groupId: 'hail_qassim',
    x: 89.0,
    y: 69.8,
    captureBonus: 5,
  ),
  TerritoryDef(
    id: 'unaizah',
    nameAr: 'عنيزة',
    groupId: 'hail_qassim',
    x: 75.6,
    y: 71.5,
    captureBonus: 4,
  ),
  TerritoryDef(
    id: 'rass',
    nameAr: 'الرس',
    groupId: 'hail_qassim',
    x: 65.5,
    y: 75.1,
    captureBonus: 3,
  ),
  TerritoryDef(
    id: 'majmaah',
    nameAr: 'المجمعة',
    groupId: 'hail_qassim',
    x: 99.1,
    y: 76.8,
    captureBonus: 3,
  ),
  // --- جزيرة المدينة ---
  TerritoryDef(
    id: 'ula',
    nameAr: 'العلا',
    groupId: 'madinah',
    x: 19.8,
    y: 68.9,
    captureBonus: 4,
  ),
  TerritoryDef(
    id: 'khaybar',
    nameAr: 'خيبر',
    groupId: 'madinah',
    x: 34.9,
    y: 68.0,
    captureBonus: 3,
  ),
  TerritoryDef(
    id: 'yanbu',
    nameAr: 'ينبع',
    groupId: 'madinah',
    x: 16.4,
    y: 81.8,
    captureBonus: 4,
  ),
  TerritoryDef(
    id: 'madinah',
    nameAr: 'المدينة',
    groupId: 'madinah',
    x: 29.8,
    y: 81.8,
    captureBonus: 7,
  ),
  TerritoryDef(
    id: 'hinakiyah',
    nameAr: 'الحناكية',
    groupId: 'madinah',
    x: 41.6,
    y: 80.0,
    captureBonus: 3,
  ),
  TerritoryDef(
    id: 'badr',
    nameAr: 'بدر',
    groupId: 'madinah',
    x: 21.4,
    y: 92.9,
    captureBonus: 3,
  ),
  // --- جزيرة مكة ---
  TerritoryDef(
    id: 'rabigh',
    nameAr: 'رابغ',
    groupId: 'makkah',
    x: 22.3,
    y: 123.2,
    captureBonus: 3,
  ),
  TerritoryDef(
    id: 'jeddah',
    nameAr: 'جدة',
    groupId: 'makkah',
    x: 34.5,
    y: 124.9,
    captureBonus: 7,
  ),
  TerritoryDef(
    id: 'makkah',
    nameAr: 'مكة',
    groupId: 'makkah',
    x: 46.7,
    y: 121.4,
    captureBonus: 8,
  ),
  TerritoryDef(
    id: 'taif',
    nameAr: 'الطائف',
    groupId: 'makkah',
    x: 55.4,
    y: 132.0,
    captureBonus: 5,
  ),
  TerritoryDef(
    id: 'lith',
    nameAr: 'الليث',
    groupId: 'makkah',
    x: 27.5,
    y: 140.8,
    captureBonus: 3,
  ),
  TerritoryDef(
    id: 'qunfudhah',
    nameAr: 'القنفذة',
    groupId: 'makkah',
    x: 43.2,
    y: 141.7,
    captureBonus: 3,
  ),
  // --- جزيرة الرياض ---
  TerritoryDef(
    id: 'dawadmi',
    nameAr: 'الدوادمي',
    groupId: 'riyadh',
    x: 110.3,
    y: 97.5,
    captureBonus: 3,
  ),
  TerritoryDef(
    id: 'afif',
    nameAr: 'عفيف',
    groupId: 'riyadh',
    x: 108.6,
    y: 108.0,
    captureBonus: 2,
  ),
  TerritoryDef(
    id: 'shaqra',
    nameAr: 'شقراء',
    groupId: 'riyadh',
    x: 120.8,
    y: 95.7,
    captureBonus: 3,
  ),
  TerritoryDef(
    id: 'diriyah',
    nameAr: 'الدرعية',
    groupId: 'riyadh',
    x: 131.2,
    y: 101.0,
    captureBonus: 3,
  ),
  TerritoryDef(
    id: 'riyadh',
    nameAr: 'الرياض',
    groupId: 'riyadh',
    x: 141.7,
    y: 108.0,
    captureBonus: 10,
  ),
  TerritoryDef(
    id: 'kharj',
    nameAr: 'الخرج',
    groupId: 'riyadh',
    x: 134.7,
    y: 118.5,
    captureBonus: 4,
  ),
  TerritoryDef(
    id: 'aflaj',
    nameAr: 'الأفلاج',
    groupId: 'riyadh',
    x: 120.8,
    y: 120.3,
    captureBonus: 3,
  ),
  TerritoryDef(
    id: 'wadi_dawasir',
    nameAr: 'وادي الدواسر',
    groupId: 'riyadh',
    x: 106.9,
    y: 116.8,
    captureBonus: 3,
  ),
  // --- جزيرة الشرقية ---
  TerritoryDef(
    id: 'hafar',
    nameAr: 'حفر الباطن',
    groupId: 'eastern',
    x: 159.6,
    y: 39.5,
    captureBonus: 4,
  ),
  TerritoryDef(
    id: 'khafji',
    nameAr: 'الخفجي',
    groupId: 'eastern',
    x: 174.7,
    y: 37.7,
    captureBonus: 3,
  ),
  TerritoryDef(
    id: 'jubail',
    nameAr: 'الجبيل',
    groupId: 'eastern',
    x: 178.1,
    y: 52.5,
    captureBonus: 4,
  ),
  TerritoryDef(
    id: 'dammam',
    nameAr: 'الدمام',
    groupId: 'eastern',
    x: 168.0,
    y: 61.7,
    captureBonus: 6,
  ),
  TerritoryDef(
    id: 'ahsa',
    nameAr: 'الأحساء',
    groupId: 'eastern',
    x: 159.6,
    y: 72.8,
    captureBonus: 5,
  ),
  TerritoryDef(
    id: 'salwa',
    nameAr: 'سلوى',
    groupId: 'eastern',
    x: 176.4,
    y: 74.6,
    captureBonus: 2,
  ),
  TerritoryDef(
    id: 'yabrin',
    nameAr: 'يبرين',
    groupId: 'eastern',
    x: 161.3,
    y: 80.2,
    captureBonus: 2,
  ),
  // --- جزيرة الجنوب ---
  TerritoryDef(
    id: 'baha',
    nameAr: 'الباحة',
    groupId: 'south',
    x: 81.5,
    y: 148.9,
    captureBonus: 3,
  ),
  TerritoryDef(
    id: 'bisha',
    nameAr: 'بيشة',
    groupId: 'south',
    x: 92.7,
    y: 154.2,
    captureBonus: 3,
  ),
  TerritoryDef(
    id: 'abha',
    nameAr: 'أبها',
    groupId: 'south',
    x: 85.2,
    y: 163.1,
    captureBonus: 5,
  ),
  TerritoryDef(
    id: 'khamis',
    nameAr: 'خميس مشيط',
    groupId: 'south',
    x: 100.2,
    y: 161.4,
    captureBonus: 4,
  ),
  TerritoryDef(
    id: 'jazan',
    nameAr: 'جازان',
    groupId: 'south',
    x: 77.7,
    y: 159.6,
    captureBonus: 4,
  ),
  TerritoryDef(
    id: 'najran',
    nameAr: 'نجران',
    groupId: 'south',
    x: 115.3,
    y: 157.8,
    captureBonus: 4,
  ),
  TerritoryDef(
    id: 'sharurah',
    nameAr: 'شرورة',
    groupId: 'south',
    x: 124.7,
    y: 150.6,
    captureBonus: 3,
  ),
  TerritoryDef(
    id: 'empty_quarter',
    nameAr: 'الربع الخالي',
    groupId: 'south',
    x: 122.8,
    y: 164.0,
    captureBonus: 2,
  ),
];

/// Island pairs that are neighbours on the v4 map. Every pair is
/// joined by at least two separate sea gates (see [seaRoutes]), with
/// different endpoint territories on each side, so no island can be
/// sealed off by holding a single crossing.
const List<(String, String)> islandLinks = [
  ('tabuk', 'north'),
  ('tabuk', 'madinah'),
  ('tabuk', 'hail_qassim'),
  ('north', 'hail_qassim'),
  ('north', 'eastern'),
  ('hail_qassim', 'madinah'),
  ('hail_qassim', 'riyadh'),
  ('hail_qassim', 'eastern'),
  ('madinah', 'makkah'),
  ('madinah', 'riyadh'),
  ('makkah', 'riyadh'),
  ('makkah', 'south'),
  ('riyadh', 'eastern'),
  ('riyadh', 'south'),
  ('eastern', 'south'),
];

/// Sea gates between islands, drawn as dashed lines with port markers
/// where they leave each coast. Attacks and fortification may travel
/// along them, including the Jeddah ↔ Riyadh route requested by the
/// game's owner. Each pair in [islandLinks] has at least two gates.
const List<(String, String)> seaRoutes = [
  // Tabuk ↔ North
  ('tabuk', 'qurayyat'), ('tayma', 'sakaka'),
  // Tabuk ↔ Madinah
  ('wajh', 'ula'), ('umluj', 'yanbu'),
  // Tabuk ↔ Hail & Qassim
  ('tayma', 'hail'), ('umluj', 'rass'),
  // North ↔ Hail & Qassim
  ('sakaka', 'baqaa'), ('rafha', 'zulfi'),
  // North ↔ Eastern
  ('rafha', 'hafar'), ('arar', 'khafji'),
  // Hail & Qassim ↔ Madinah
  ('rass', 'khaybar'), ('unaizah', 'hinakiyah'),
  // Hail & Qassim ↔ Riyadh
  ('majmaah', 'diriyah'), ('zulfi', 'shaqra'),
  // Hail & Qassim ↔ Eastern
  ('zulfi', 'hafar'), ('majmaah', 'ahsa'),
  // Madinah ↔ Makkah
  ('badr', 'rabigh'), ('yanbu', 'jeddah'),
  // Madinah ↔ Riyadh
  ('hinakiyah', 'dawadmi'), ('madinah', 'afif'),
  // Makkah ↔ Riyadh (including the requested Jeddah ↔ Riyadh gate)
  ('jeddah', 'riyadh'), ('taif', 'afif'),
  // Makkah ↔ South
  ('taif', 'baha'), ('qunfudhah', 'jazan'),
  // Riyadh ↔ Eastern
  ('riyadh', 'dammam'), ('kharj', 'ahsa'),
  // Riyadh ↔ South
  ('aflaj', 'najran'), ('wadi_dawasir', 'bisha'), ('sharurah', 'kharj'),
  // Eastern ↔ South
  ('yabrin', 'empty_quarter'), ('salwa', 'sharurah'),
];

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
    this.groupOutlines,
    this.adjacency,
    this.labelAnchors,
    this.sharedBorderLengths,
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
        final shared = _sharedBorderLength(polygons[a.id]!, polygons[b.id]!);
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
      groupOutlines,
      adjacency,
      labelAnchors,
      sharedBorderLengths,
    );
  }

  /// Territory polygons; the territories of one landmass exactly tile
  /// that landmass outline.
  final Map<String, List<MapPoint>> polygons;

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

/// Original irregular island outline: an ellipse scaled by the
/// island's own 16-point coast profile (smoothly interpolated), so
/// each island has a distinct, clearly fractured coastline rather
/// than the same wobbling oval.
List<MapPoint> _landmassOutline(IslandGroup group) {
  const points = 128;
  final profile = group.coastProfile;
  return [
    for (var i = 0; i < points; i++)
      () {
        final angle = i / points * 2 * math.pi;
        final position = i / points * profile.length;
        final index = position.floor() % profile.length;
        final fraction = position - position.floor();
        final smooth = fraction * fraction * (3 - 2 * fraction);
        final scale =
            profile[index] * (1 - smooth) +
            profile[(index + 1) % profile.length] * smooth;
        return MapPoint(
          group.centerX + math.cos(angle) * group.radiusX * scale,
          group.centerY + math.sin(angle) * group.radiusY * scale,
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
