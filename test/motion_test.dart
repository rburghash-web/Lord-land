import 'package:flutter_test/flutter_test.dart';
import 'package:lord_land/ui/motion.dart';

void main() {
  group('camera travel between events', () {
    const from = (pan: Offset(-320, 140), zoom: 2.2);
    const to = (pan: Offset(380, -210), zoom: 1.7);

    test('endpoints are exact and the path has no jump', () {
      expect(cameraPoseAt(0, from: from, to: to, travelDistance: 300), from);
      expect(cameraPoseAt(1, from: from, to: to, travelDistance: 300), to);

      // Sample the whole glide: consecutive poses move only a small
      // step, so the map never teleports between distant events.
      var previous = cameraPoseAt(0, from: from, to: to, travelDistance: 300);
      var maxStep = 0.0;
      for (var i = 1; i <= 120; i++) {
        final pose = cameraPoseAt(
          i / 120,
          from: from,
          to: to,
          travelDistance: 300,
        );
        final step = (pose.pan - previous.pan).distance;
        if (step > maxStep) maxStep = step;
        previous = pose;
      }
      final total = (to.pan - from.pan).distance;
      expect(maxStep, lessThan(total / 25));
    });

    test('eases in and out, and dips zoom on a long hop', () {
      double panAt(double t) =>
          cameraPoseAt(t, from: from, to: to, travelDistance: 300).pan.dx;
      final early = panAt(0.1) - panAt(0);
      final middle = panAt(0.55) - panAt(0.45);
      final late = panAt(1) - panAt(0.9);
      expect(middle, greaterThan(early));
      expect(middle, greaterThan(late));

      final midZoom = cameraPoseAt(
        0.5,
        from: from,
        to: to,
        travelDistance: 300,
      ).zoom;
      expect(midZoom, lessThan(from.zoom));
      expect(midZoom, lessThan(to.zoom));
      // A short hop barely dips.
      final shortMidZoom = cameraPoseAt(
        0.5,
        from: from,
        to: to,
        travelDistance: 8,
      ).zoom;
      expect(shortMidZoom, greaterThan(midZoom));
    });

    test('duration grows with distance and shrinks with speed', () {
      expect(
        cameraTravelDuration(260, 1),
        greaterThan(cameraTravelDuration(20, 1)),
      );
      expect(
        cameraTravelDuration(260, 2),
        lessThan(cameraTravelDuration(260, 1)),
      );
      expect(
        cameraTravelDuration(260, 1),
        lessThan(cameraTravelDuration(260, 0)),
      );
      // Even across the whole map the glide stays under a second
      // at normal speed, so an event reads in about a second.
      expect(
        cameraTravelDuration(400, 1),
        lessThan(const Duration(seconds: 1)),
      );
    });
  });

  group('event pacing', () {
    test('normal speed is about a second per event', () {
      final pacing = eventPacing(1);
      final total =
          pacing.attackLine + pacing.resultHold + pacing.betweenEvents;
      expect(total.inMilliseconds, inInclusiveRange(900, 1250));
    });

    test('the speed button compresses every part', () {
      final slow = eventPacing(0);
      final normal = eventPacing(1);
      final fast = eventPacing(2);
      expect(fast.attackLine, lessThan(normal.attackLine));
      expect(normal.attackLine, lessThan(slow.attackLine));
      expect(fast.resultHold, lessThan(normal.resultHold));
      expect(fast.fortifyPerLeg, lessThan(normal.fortifyPerLeg));
      expect(fast.betweenEvents, lessThan(normal.betweenEvents));
    });
  });

  group('attack line', () {
    const from = Offset(40, 90);
    const to = Offset(310, 260);

    test('connects the two troop circles and lands exactly', () {
      final start = attackLineAt(0, from: from, to: to);
      expect(start.start, from);
      expect(start.end, from);
      final landed = attackLineAt(0.42, from: from, to: to);
      expect(landed.end, to);
      final held = attackLineAt(1, from: from, to: to);
      expect(held.start, from);
      expect(held.end, to);
      expect(held.pulse, 1);
    });

    test('grows monotonically along the straight segment', () {
      var previous = 0.0;
      for (var i = 0; i <= 40; i++) {
        final line = attackLineAt(i / 40, from: from, to: to);
        final grown = (line.end - from).distance;
        expect(grown, greaterThanOrEqualTo(previous));
        previous = grown;
      }
      expect(previous, closeTo((to - from).distance, 0.001));
    });
  });

  group('status bar wording', () {
    test('attack, capture and repelled match the event', () {
      expect(
        attackStatus(
          playerName: 'فهد',
          isHuman: false,
          fromName: 'ينبع',
          toName: 'العلا',
          attackingTroops: 5,
          defendingTroops: 3,
        ),
        'فهد يهاجم العلا من ينبع (5 ضد 3)',
      );
      expect(
        captureStatus(playerName: 'فهد', isHuman: false, toName: 'العلا'),
        'فهد احتل العلا',
      );
      expect(
        repelledStatus(playerName: 'فهد', isHuman: false, toName: 'العلا'),
        contains('فشل هجومه على العلا'),
      );
      expect(
        attackStatus(
          playerName: 'أنت',
          isHuman: true,
          fromName: 'ينبع',
          toName: 'العلا',
          attackingTroops: 5,
          defendingTroops: 3,
        ),
        startsWith('أنت تهاجم العلا من ينبع'),
      );
      expect(
        captureStatus(playerName: 'أنت', isHuman: true, toName: 'العلا'),
        'أنت احتللت العلا',
      );
    });

    test('move and turn lines match the event', () {
      expect(
        moveStatus(
          playerName: 'فهد',
          isHuman: false,
          count: 4,
          fromName: 'الرياض',
          toName: 'الدرعية',
        ),
        'فهد ينقل 4 جنود من الرياض إلى الدرعية',
      );
      expect(
        moveStatus(
          playerName: 'أنت',
          isHuman: true,
          count: 1,
          fromName: 'الرياض',
          toName: 'الدرعية',
        ),
        'أنت تنقل 1 جنديًا من الرياض إلى الدرعية',
      );
      expect(
        turnStatus(playerName: 'فهد', isHuman: false, phaseName: 'التعزيز'),
        'دور فهد • التعزيز',
      );
      expect(
        turnStatus(playerName: 'أنت', isHuman: true, phaseName: 'الهجوم'),
        'دورك • الهجوم',
      );
    });
  });
}
