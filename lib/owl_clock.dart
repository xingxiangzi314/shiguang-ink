import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'models.dart';

class OwlClock extends StatefulWidget {
  const OwlClock({super.key});
  @override
  State<OwlClock> createState() => _OwlClockState();
}

class _OwlClockState extends State<OwlClock>
    with SingleTickerProviderStateMixin {
  late final blink = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 260),
  );
  Timer? timer;
  DateTime now = beijingNow();

  @override
  void initState() {
    super.initState();
    _scheduleMinute();
  }

  void _scheduleMinute() {
    timer = Timer(Duration(seconds: 60 - now.second), () {
      setState(() => now = beijingNow());
      _scheduleMinute();
    });
  }

  @override
  void dispose() {
    timer?.cancel();
    blink.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduced = MediaQuery.disableAnimationsOf(context);
    return Semantics(
      label: '猫头鹰时钟，${now.hour} 点 ${now.minute} 分',
      button: true,
      child: GestureDetector(
        onTap: () => blink.forward(from: 0),
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: .84, end: 1),
          duration: reduced ? Duration.zero : const Duration(milliseconds: 480),
          curve: Curves.easeOutBack,
          builder: (_, value, child) =>
              Transform.scale(scale: value, child: child),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(20),
            child: CustomPaint(
              foregroundPainter: _ClockFace(now, blink),
              child: Image.asset(
                'assets/clock_owl.png',
                width: 80,
                height: 80,
                cacheWidth: 320,
                excludeFromSemantics: true,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ClockFace extends CustomPainter {
  final DateTime now;
  final Animation<double> blink;
  _ClockFace(this.now, this.blink) : super(repaint: blink);
  @override
  void paint(Canvas canvas, Size size) {
    // Coordinates follow the 1024px owl asset.
    canvas.scale(size.width / 1024);
    final brush = Paint()..strokeCap = StrokeCap.round;
    for (final x in [421.0, 603.0]) {
      final eye = Offset(x, 382);
      canvas.drawCircle(eye, 60, brush..color = Colors.white);
      final closed = math.sin(math.pi * blink.value);
      final half = Offset(23 * closed, 20 * (1 - closed));
      canvas.drawLine(
        eye - half,
        eye + half,
        brush
          ..color = const Color(0xff111111)
          ..strokeWidth = 43 - 20 * closed,
      );
    }
    canvas.drawLine(
      const Offset(421, 583),
      const Offset(512, 648),
      brush
        ..color = Colors.white
        ..strokeWidth = 46,
    );
    canvas.drawLine(const Offset(512, 648), const Offset(655, 544), brush);
    const center = Offset(512, 648);
    void hand(double turns, double length, double width) {
      canvas.drawLine(
        center,
        center + Offset.fromDirection((turns - .25) * 2 * math.pi, length),
        brush
          ..color = const Color(0xff111111)
          ..strokeWidth = width,
      );
    }

    hand((now.hour + now.minute / 60) / 12, 90, 34);
    hand(now.minute / 60, 125, 26);
    canvas.drawCircle(center, 26, brush);
  }

  @override
  bool shouldRepaint(_ClockFace old) => old.now != now || old.blink != blink;
}
