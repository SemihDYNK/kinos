import 'package:flutter/material.dart';
import 'package:kinos/screens/shared/kinos_glass_mark.dart';

class KinosLogo extends StatelessWidget {
  const KinosLogo({super.key});
  @override
  Widget build(BuildContext context) =>
      const Hero(tag: 'Kinos_Logo_Tag', child: KinosGlassWordmark());
}
