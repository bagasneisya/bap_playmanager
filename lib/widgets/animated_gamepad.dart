import 'dart:math' as math;

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:material_ui/material_ui.dart';

/// Ikon stik PS dengan animasi halus: melayang naik-turun, miring ke kiri
/// dan kanan, serta berdenyut pelan. Ditekan = memantul sekali.
class AnimatedGamepad extends StatefulWidget {
  final double size;
  final Color color;

  const AnimatedGamepad({
    super.key,
    this.size = 48,
    this.color = Colors.white,
  });

  @override
  State<AnimatedGamepad> createState() => _AnimatedGamepadState();
}

class _AnimatedGamepadState extends State<AnimatedGamepad>
    with TickerProviderStateMixin {
  late final AnimationController _loop;
  late final AnimationController _tap;

  @override
  void initState() {
    super.initState();

    _loop = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2400),
    )..repeat();

    _tap = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 520),
    );
  }

  @override
  void dispose() {
    _loop.dispose();
    _tap.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => _tap.forward(from: 0),
      child: AnimatedBuilder(
        animation: Listenable.merge([_loop, _tap]),
        builder: (context, child) {
          final t = _loop.value * 2 * math.pi;

          // Melayang naik-turun.
          final dy = math.sin(t) * 5;

          // Miring pelan ke kiri dan kanan.
          final tilt = math.sin(t + math.pi / 2) * 0.12;

          // Berdenyut tipis.
          final pulse = 1 + math.sin(t * 2) * 0.04;

          // Pantulan saat ditekan.
          final bounce = math.sin(_tap.value * math.pi) * 0.25;

          return Transform.translate(
            offset: Offset(0, dy),
            child: Transform.rotate(
              angle: tilt + _tap.value * 2 * math.pi * 0.0,
              child: Transform.scale(
                scale: pulse + bounce,
                child: child,
              ),
            ),
          );
        },
        child: Icon(
          CupertinoIcons.game_controller,
          color: widget.color,
          size: widget.size,
        ),
      ),
    );
  }
}
