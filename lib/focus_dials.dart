part of 'tasks.dart';

class _DialStyleWheel extends PopupMenuEntry<void> {
  const _DialStyleWheel({
    required this.initial,
    required this.height,
    required this.extent,
    required this.onSettled,
  });

  final DialStyle initial;
  @override
  final double height;
  final double extent;
  final ValueChanged<DialStyle> onSettled;

  @override
  bool represents(void value) => false;

  @override
  State<_DialStyleWheel> createState() => _DialStyleWheelState();
}

class _DialStyleWheelState extends State<_DialStyleWheel> {
  late int selected = widget.initial.index;
  late int settled = widget.initial.index;
  late final wheel = FixedExtentScrollController(initialItem: selected);

  @override
  void dispose() {
    wheel.dispose();
    super.dispose();
  }

  void _step(int direction) {
    final next = (selected + direction).clamp(0, DialStyle.values.length - 1);
    if (next == selected || !wheel.hasClients) return;
    if (MediaQuery.disableAnimationsOf(context)) {
      wheel.jumpToItem(next);
    } else {
      unawaited(
        wheel.animateToItem(
          next,
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOutCubic,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) => CallbackShortcuts(
    bindings: {
      const SingleActivator(LogicalKeyboardKey.arrowUp): () => _step(-1),
      const SingleActivator(LogicalKeyboardKey.arrowDown): () => _step(1),
    },
    child: Focus(
      autofocus: true,
      child: SizedBox(
        height: widget.height,
        child: NotificationListener<ScrollEndNotification>(
          onNotification: (notification) {
            final metrics = notification.metrics;
            if (metrics is FixedExtentMetrics && metrics.itemIndex != settled) {
              settled = metrics.itemIndex;
              widget.onSettled(DialStyle.values[settled]);
            }
            return false;
          },
          child: ShaderMask(
            blendMode: BlendMode.dstIn,
            shaderCallback: (bounds) => const LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Colors.transparent,
                Color(0x55000000),
                Colors.black,
                Colors.black,
                Color(0x55000000),
                Colors.transparent,
              ],
              stops: [0, .25, .41, .59, .75, 1],
            ).createShader(bounds),
            child: ListWheelScrollView(
              key: const ValueKey('dial-style-wheel'),
              controller: wheel,
              physics: const FixedExtentScrollPhysics(),
              itemExtent: widget.extent,
              diameterRatio: 1.7,
              onSelectedItemChanged: (index) =>
                  setState(() => selected = index),
              children: [
                for (final v in DialStyle.values)
                  Semantics(
                    selected: v.index == selected,
                    child: Center(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        child: Text(
                          v.label,
                          style: Theme.of(context).textTheme.bodyMedium
                              ?.copyWith(
                                color: AppColors.of(context).ink,
                                fontWeight: v.index == selected
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                              ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

class FocusDial extends StatelessWidget {
  final FocusState state;
  final bool full;
  final double cover;
  const FocusDial({
    super.key,
    required this.state,
    this.full = false,
    this.cover = 1,
  });

  @override
  Widget build(BuildContext context) {
    final style = state.settings.dial;
    final oled = full && state.settings.oled && cover >= .5;
    final palette = AppColors.of(context);
    final ink = oled ? const Color(0xffeeeeee) : palette.ink;
    final paper = oled ? Colors.black : palette.card;
    final time = clockText(
      state.clockMs,
      countdown: state.countingDown,
    ).replaceFirst(RegExp(r'^00:'), '');
    final progress = state.focusProgress;
    final still = MediaQuery.disableAnimationsOf(context);
    final running = state.active?.running == true;
    final duration = still ? Duration.zero : const Duration(milliseconds: 350);
    Widget digits(double size) => FittedBox(
      fit: BoxFit.scaleDown,
      child: Text(
        time,
        style: TextStyle(
          fontSize: size,
          color: ink,
          fontWeight: style == DialStyle.minimal
              ? FontWeight.w400
              : FontWeight.w700,
          letterSpacing: -size * .036,
          height: 1.15,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
    );
    final dial = switch (style) {
      DialStyle.flip => _SplitClock(
        time: time,
        ink: ink,
        paper: paper,
        animate: running && !still,
      ),
      DialStyle.minimal ||
      DialStyle.digits => digits(style == DialStyle.minimal ? 110 : 94),
      DialStyle.rain => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _RainProgress(progress: progress, duration: duration, ink: ink),
          const SizedBox(height: 15),
          digits(38),
        ],
      ),
      DialStyle.breath => SizedBox.square(
        dimension: 256,
        child: Stack(
          alignment: Alignment.center,
          children: [
            _DialArt(
              style: style,
              ink: ink,
              progress: progress,
              moving: full && running && !still,
            ),
            SizedBox(width: 180, child: digits(53)),
          ],
        ),
      ),
      _ => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox.square(
            dimension: 181,
            child: _DialArt(
              style: style,
              ink: ink,
              progress: progress,
              moving: full && running && !still,
            ),
          ),
          const SizedBox(height: 16),
          digits(44),
        ],
      ),
    };
    return Semantics(
      label: '${style.label} $time',
      excludeSemantics: true,
      child: FittedBox(
        fit: BoxFit.contain,
        child: SizedBox(width: 320, child: Center(child: dial)),
      ),
    );
  }
}

class _SplitClock extends StatelessWidget {
  final String time;
  final Color ink, paper;
  final bool animate;
  const _SplitClock({
    required this.time,
    required this.ink,
    required this.paper,
    required this.animate,
  });

  @override
  Widget build(BuildContext context) {
    final parts = time.split(':');
    return FittedBox(
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final (i, part) in parts.indexed) ...[
            if (i > 0)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 5),
                child: Column(
                  children: [
                    for (var i = 0; i < 2; i++)
                      Padding(
                        padding: const EdgeInsets.all(5),
                        child: Container(
                          height: 7,
                          width: 7,
                          decoration: BoxDecoration(
                            color: ink,
                            shape: BoxShape.circle,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            _Leaf(
              key: ValueKey(parts.length - i),
              text: part,
              ink: paper == Colors.black ? const Color(0xff202020) : ink,
              paper: paper == Colors.black ? ink : paper,
              animate: animate,
            ),
          ],
        ],
      ),
    );
  }
}

class _Leaf extends StatefulWidget {
  final String text;
  final Color ink, paper;
  final bool animate;
  const _Leaf({
    super.key,
    required this.text,
    required this.ink,
    required this.paper,
    required this.animate,
  });
  @override
  State<_Leaf> createState() => _LeafState();
}

class _LeafState extends State<_Leaf> with SingleTickerProviderStateMixin {
  late final flip = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 360),
    value: 1,
  );
  late String previous = widget.text;
  @override
  void didUpdateWidget(_Leaf old) {
    super.didUpdateWidget(old);
    if (!widget.animate) {
      flip.value = 1;
    } else if (old.text != widget.text) {
      previous = old.text;
      flip.forward(from: 0);
    }
  }

  @override
  void dispose() {
    flip.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    Widget face(String text) => Container(
      width: 140,
      height: 144,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: widget.ink,
        borderRadius: BorderRadius.circular(17),
      ),
      child: Text(
        text,
        textScaler: TextScaler.noScaling,
        style: TextStyle(
          color: widget.paper,
          fontWeight: FontWeight.w700,
          fontSize: 90,
          letterSpacing: -3,
          height: 1,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
    );
    Widget half(String text, bool top) => ClipRect(
      child: Align(
        alignment: top ? Alignment.topCenter : Alignment.bottomCenter,
        heightFactor: .5,
        child: face(text),
      ),
    );
    return AnimatedBuilder(
      animation: flip,
      builder: (_, child) {
        final t = Curves.easeInOut.transform(flip.value);
        final top = t < .5;
        return SizedBox(
          width: 140,
          height: 144,
          child: Stack(
            alignment: Alignment.center,
            children: [
              if (t == 1)
                child!
              else ...[
                Column(
                  children: [half(widget.text, true), half(previous, false)],
                ),
                Positioned(
                  top: top ? 0 : 72,
                  child: Transform(
                    alignment: top
                        ? Alignment.bottomCenter
                        : Alignment.topCenter,
                    transform: Matrix4.identity()
                      ..setEntry(3, 2, .0018)
                      ..rotateX(math.pi * (top ? -t : 1 - t)),
                    child: ColorFiltered(
                      colorFilter: ColorFilter.mode(
                        Colors.black.withValues(
                          alpha: .32 * math.sin(math.pi * t),
                        ),
                        BlendMode.srcATop,
                      ),
                      child: half(top ? previous : widget.text, top),
                    ),
                  ),
                ),
              ],
              Container(height: 2, color: widget.paper),
            ],
          ),
        );
      },
      child: face(widget.text),
    );
  }
}

class _DialArt extends StatefulWidget {
  final DialStyle style;
  final double progress;
  final Color ink;
  final bool moving;
  const _DialArt({
    required this.style,
    required this.progress,
    required this.ink,
    required this.moving,
  });
  @override
  State<_DialArt> createState() => _DialArtState();
}

class _DialArtState extends State<_DialArt>
    with SingleTickerProviderStateMixin {
  late final pulse = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 8),
  );
  void sync() {
    final moving = widget.moving && widget.style != DialStyle.plant;
    if (moving && !pulse.isAnimating) pulse.repeat();
    if (!moving && pulse.isAnimating) pulse.stop();
  }

  @override
  void initState() {
    super.initState();
    sync();
  }

  @override
  void didUpdateWidget(_DialArt old) {
    super.didUpdateWidget(old);
    sync();
  }

  @override
  void dispose() {
    pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: CustomPaint(
      size: Size.infinite,
      painter: _DialPainter(widget, pulse),
    ),
  );
}

class _DialPainter extends CustomPainter {
  final _DialArt art;
  final Animation<double> pulse;
  _DialPainter(this.art, this.pulse) : super(repaint: pulse);
  @override
  bool shouldRepaint(_DialPainter old) =>
      old.art.progress != art.progress ||
      old.art.ink != art.ink ||
      old.art.style != art.style;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 200, size.height / 200);
    final p = art.progress;
    final pen = Paint()
      ..color = art.ink
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    switch (art.style) {
      case DialStyle.breath:
        const center = Offset(100, 100);
        final breath = (1 - math.cos(2 * math.pi * pulse.value)) * .5;
        canvas.drawCircle(
          center,
          72 + breath * 11,
          pen..color = art.ink.withValues(alpha: .045 + breath * .04),
        );
        canvas.drawCircle(
          center,
          90,
          pen
            ..style = PaintingStyle.stroke
            ..strokeWidth = 3
            ..color = art.ink.withValues(alpha: .12),
        );
        canvas.drawArc(
          Rect.fromCircle(center: center, radius: 90),
          -math.pi / 2,
          2 * math.pi * p,
          false,
          pen
            ..color = art.ink
            ..strokeWidth = 4,
        );
        canvas.drawCircle(
          center + Offset.fromDirection(2 * math.pi * p - math.pi / 2, 90),
          4,
          pen..style = PaintingStyle.fill,
        );
      case DialStyle.sand:
        final glass = Path()
          ..moveTo(45, 20)
          ..cubicTo(45, 73, 94, 88, 94, 100)
          ..cubicTo(94, 112, 45, 127, 45, 180)
          ..lineTo(155, 180)
          ..cubicTo(155, 127, 106, 112, 106, 100)
          ..cubicTo(106, 88, 155, 73, 155, 20)
          ..close();
        canvas.drawPath(
          glass,
          pen
            ..style = PaintingStyle.stroke
            ..strokeWidth = 3,
        );
        for (final y in [12.0, 188.0]) {
          canvas.drawLine(Offset(37, y), Offset(163, y), pen..strokeWidth = 6);
        }
        canvas.clipPath(glass);
        pen.style = PaintingStyle.fill;
        final level = 94 - 61 * math.sqrt(1 - p);
        final bottom = 180 - 57 * math.sqrt(p);
        if (p < 1) canvas.drawRect(Rect.fromLTRB(45, level, 155, 94), pen);
        if (p > 0)
          canvas.drawPath(
            Path()
              ..moveTo(42, 182)
              ..lineTo(42, bottom + 14)
              ..quadraticBezierTo(100, bottom - 14, 158, bottom + 14)
              ..lineTo(158, 182)
              ..close(),
            pen,
          );
        if (p < 1) {
          for (int i = 0; i < 10; i++) {
            final t = (pulse.value * 13 + i * .1) % 1;
            canvas.drawCircle(
              Offset(
                100 + 1.8 * math.sin(i * 4.1 + t * 2),
                94 + (bottom - 94) * t * t,
              ),
              1.35,
              pen,
            );
          }
        }
      case DialStyle.plant:
        canvas.drawLine(
          const Offset(49, 173),
          const Offset(151, 173),
          pen..strokeWidth = 3,
        );
        canvas.drawOval(const Rect.fromLTWH(90, 160, 20, 12), pen);
        final h = 136 * math.sqrt(p);
        final stem = Path()
          ..moveTo(100, 166)
          ..cubicTo(86, 166 - h * .4, 111, 166 - h * .68, 100, 166 - h);
        canvas.drawPath(
          stem,
          pen
            ..style = PaintingStyle.stroke
            ..strokeWidth = 3.4,
        );
        if (h > 0) {
          final metric = stem.computeMetrics().first;
          for (final (i, start) in [0.015, .1, .27, .45, .63, .81].indexed) {
            final growth = ((p - start) / .19).clamp(0.0, 1.0);
            if (growth == 0) continue;
            final anchor = metric
                .getTangentForOffset(metric.length * (.24 + i * .145))!
                .position;
            canvas.save();
            canvas.translate(anchor.dx, anchor.dy);
            final scale = math.sqrt(growth) * (1 - i * .06);
            canvas.scale(i.isEven ? -scale : scale, scale);
            canvas.drawPath(
              Path()
                ..moveTo(0, 0)
                ..cubicTo(4, -29, 30, -35, 52, -35)
                ..cubicTo(48, -8, 30, 5, 0, 0)
                ..close(),
              pen..style = PaintingStyle.fill,
            );
            canvas.restore();
          }
        }
      default:
        break;
    }
    canvas.restore();
  }
}
