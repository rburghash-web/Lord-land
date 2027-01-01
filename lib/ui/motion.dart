import 'dart:math' as math;
import 'dart:ui' show Offset;

/// Pure motion maths and status wording for the event camera, kept
/// separate from the widgets so the video-style movement (smooth
/// travel between events, thick red attack line, ~1s pacing) is
/// unit-testable without pumping the whole game.

/// One camera pose: pan offset (screen px) and zoom factor.
typedef CameraPose = ({Offset pan, double zoom});

double _easeInOutCubic(double t) {
  final x = t.clamp(0.0, 1.0);
  return x < 0.5 ? 4 * x * x * x : 1 - math.pow(-2 * x + 2, 3) / 2;
}

/// Camera pose at progress [t] travelling from [from] to [to].
///
/// The pan follows an ease-in-out cubic so the map accelerates out
/// of the previous event and settles onto the next one with no
/// jump. Zoom interpolates in log space and dips mid-flight in
/// proportion to [travelDistance] (map units): a long hop across
/// the map pulls back to show the journey, then pushes back in on
/// arrival, like the reference video. Endpoints are exact.
CameraPose cameraPoseAt(
  double t, {
  required CameraPose from,
  required CameraPose to,
  required double travelDistance,
}) {
  final x = t.clamp(0.0, 1.0);
  if (x == 0) return from;
  if (x == 1) return to;
  final eased = _easeInOutCubic(x);
  final pan = Offset.lerp(from.pan, to.pan, eased)!;
  final logZoom =
      math.log(from.zoom) + (math.log(to.zoom) - math.log(from.zoom)) * eased;
  final dip = (travelDistance / 260).clamp(0.0, 0.34) * math.sin(math.pi * x);
  return (pan: pan, zoom: math.exp(logZoom - dip));
}

/// How long the camera takes to travel [travelDistance] map units
/// at opponent speed [speed] (0 slow, 1 normal, 2 fast). Nearby
/// events are a short glide; a hop across the whole map gets time
/// to read as travel, capped so turns never drag.
Duration cameraTravelDuration(double travelDistance, int speed) {
  final base = switch (speed) {
    0 => 520.0,
    2 => 180.0,
    _ => 330.0,
  };
  final perUnit = switch (speed) {
    0 => 3.4,
    2 => 1.1,
    _ => 2.0,
  };
  final cap = switch (speed) {
    0 => 1250.0,
    2 => 480.0,
    _ => 820.0,
  };
  final ms = (base + travelDistance * perUnit).clamp(base, cap);
  return Duration(milliseconds: ms.round());
}

/// Pacing of one opponent event at [speed]: the red attack line,
/// the result hold, the fortify troop march and the pause between
/// events. Normal speed lands near one second per event all-in,
/// matching the reference video.
typedef EventPacing = ({
  Duration attackLine,
  Duration resultHold,
  Duration fortifyPerLeg,
  Duration betweenEvents,
});

EventPacing eventPacing(int speed) => switch (speed) {
  0 => (
    attackLine: const Duration(milliseconds: 950),
    resultHold: const Duration(milliseconds: 520),
    fortifyPerLeg: const Duration(milliseconds: 300),
    betweenEvents: const Duration(milliseconds: 420),
  ),
  2 => (
    attackLine: const Duration(milliseconds: 320),
    resultHold: const Duration(milliseconds: 160),
    fortifyPerLeg: const Duration(milliseconds: 110),
    betweenEvents: const Duration(milliseconds: 90),
  ),
  _ => (
    attackLine: const Duration(milliseconds: 620),
    resultHold: const Duration(milliseconds: 300),
    fortifyPerLeg: const Duration(milliseconds: 190),
    betweenEvents: const Duration(milliseconds: 180),
  ),
};

/// Attack-line geometry at animation progress [t]: the thick red
/// line shoots from the attacker's troop circle to the defender's
/// in the first part, then holds while the rings pulse.
({Offset start, Offset end, double pulse}) attackLineAt(
  double t, {
  required Offset from,
  required Offset to,
}) {
  final x = t.clamp(0.0, 1.0);
  final grow = _easeInOutCubic((x / 0.42).clamp(0.0, 1.0));
  final pulse = x <= 0.42 ? 0.0 : ((x - 0.42) / 0.58).clamp(0.0, 1.0);
  return (start: from, end: Offset.lerp(from, to, grow)!, pulse: pulse);
}

// --- Status-bar wording, in the reference video's formula ----------

String _verb(String playerName, bool isHuman, String human, String other) =>
    isHuman ? 'أنت $human' : '$playerName $other';

String attackStatus({
  required String playerName,
  required bool isHuman,
  required String fromName,
  required String toName,
  required int attackingTroops,
  required int defendingTroops,
}) =>
    '${_verb(playerName, isHuman, 'تهاجم', 'يهاجم')} $toName من $fromName '
    '($attackingTroops ضد $defendingTroops)';

String captureStatus({
  required String playerName,
  required bool isHuman,
  required String toName,
}) => '${_verb(playerName, isHuman, 'احتللت', 'احتل')} $toName';

String repelledStatus({
  required String playerName,
  required bool isHuman,
  required String toName,
}) =>
    '${_verb(playerName, isHuman, 'فشل هجومك', 'فشل هجومه')} على $toName '
    'وصُدّ المهاجمون';

String moveStatus({
  required String playerName,
  required bool isHuman,
  required int count,
  required String fromName,
  required String toName,
}) =>
    '${_verb(playerName, isHuman, 'تنقل', 'ينقل')} $count '
    '${count == 1 ? 'جنديًا' : 'جنود'} من $fromName إلى $toName';

String turnStatus({
  required String playerName,
  required bool isHuman,
  required String phaseName,
}) => isHuman ? 'دورك • $phaseName' : 'دور $playerName • $phaseName';

String reinforceStatus({required String playerName, required bool isHuman}) =>
    '${_verb(playerName, isHuman, 'تضع', 'يضع')} التعزيزات';
