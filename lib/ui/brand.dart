import 'package:flutter/material.dart';
import 'theme.dart';

/// Türk bayrağı (kamu malı görsel; oran 3:2).
class TurkishFlag extends StatelessWidget {
  const TurkishFlag({super.key, this.height = 28});
  final double height;
  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: BorderRadius.circular(2),
        child: Image.asset('assets/img/bayrak.png', height: height, width: height * 1.5, fit: BoxFit.cover, filterQuality: FilterQuality.medium),
      );
}

/// Atatürk imzası (siyah, şeffaf PNG). [color] verilirse o renge boyar.
class AtaturkSignature extends StatelessWidget {
  const AtaturkSignature({super.key, this.height = 40, this.color});
  final double height;
  final Color? color;
  @override
  Widget build(BuildContext context) => Image.asset('assets/img/imza.png', height: height, color: color, filterQuality: FilterQuality.medium);
}

class AtaturkPortrait extends StatelessWidget {
  const AtaturkPortrait({super.key, this.size = 120, this.round = true});
  final double size;
  final bool round;
  @override
  Widget build(BuildContext context) {
    final img = Image.asset('assets/img/ataturk.jpg', width: size, height: round ? size : size * 1.3, fit: BoxFit.cover, alignment: const Alignment(0, -0.6), filterQuality: FilterQuality.medium);
    return Container(
      decoration: BoxDecoration(
        shape: round ? BoxShape.circle : BoxShape.rectangle,
        borderRadius: round ? null : BorderRadius.circular(8),
        border: Border.all(color: Colors.white, width: 3),
        boxShadow: const [BoxShadow(color: Color(0x44000000), blurRadius: 12, offset: Offset(0, 4))],
      ),
      clipBehavior: Clip.antiAlias,
      child: img,
    );
  }
}

class MebLogo extends StatelessWidget {
  const MebLogo({super.key, this.size = 44});
  final double size;
  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
        padding: EdgeInsets.all(size * 0.04),
        child: Image.asset('assets/img/logo.png', fit: BoxFit.contain),
      );
}

/// Üst şerit: MEB logosu + kurum adı + bayrak.
class BrandBar extends StatelessWidget {
  const BrandBar({super.key, required this.institution, required this.parent});
  final String institution, parent;
  @override
  Widget build(BuildContext context) => Container(
        height: 58,
        decoration: const BoxDecoration(gradient: LinearGradient(colors: [Brand.greenDeep, Brand.green])),
        padding: const EdgeInsets.symmetric(horizontal: 14),
        child: Row(children: [
          const MebLogo(size: 42),
          const SizedBox(width: 12),
          Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(parent, style: const TextStyle(color: Colors.white70, fontSize: 11, letterSpacing: .6)),
            Text(institution, style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w700)),
          ]),
          const Spacer(),
          const AtaturkSignature(height: 34, color: Colors.white),
          const SizedBox(width: 18),
          const TurkishFlag(height: 32),
        ]),
      );
}
