import 'dart:ui';

import 'package:kinos/theme/app_theme.dart';

/// Le verre de Kinos : un peu de saturation, une atténuation des zones
/// claires, puis un flou. Plus une zone est claire, plus elle est assombrie, les trois
/// couleurs ensemble : le verre garde la teinte du film (un plafond par canal
/// virait l'orange à l'olive), laisse les zones sombres telles quelles, et un
/// texte blanc y reste lisible même au-dessus d'une image blanche.
///
/// Le flou passe toujours en dernier. Impeller le calcule sur une image
/// réduite, qu'un filtre de couleur posé après lui agrandirait sans lissage :
/// le verre se couvrait de pavés.
///
/// [amount] va de 0 (rien : l'image est inchangée) à 1.
ImageFilter glassFilter({double amount = 1}) => ImageFilter.compose(
      outer: _blur(AppGlass.blur * amount),
      inner: ImageFilter.compose(
        outer: _tame(amount),
        inner: ColorFilter.matrix(
            _saturation(lerpDouble(1, AppGlass.saturation, amount)!)),
      ),
    );

/// L'atténuation : la clarté passe dans l'opacité, puis l'image est posée sur
/// du noir. Chaque pixel est donc multiplié par
/// `toneBase - clarté pondérée`, sans changer de teinte.
ImageFilter _tame(double amount) => ImageFilter.compose(
      outer: const ColorFilter.mode(Color(0xFF000000), BlendMode.dstOver),
      inner: ColorFilter.matrix([
        1, 0, 0, 0, 0, //
        0, 1, 0, 0, 0, //
        0, 0, 1, 0, 0, //
        -AppGlass.toneRed * amount,
        -AppGlass.toneGreen * amount,
        -AppGlass.toneBlue * amount,
        0,
        255 * lerpDouble(1, AppGlass.toneBase, amount)!,
      ]),
    );

ImageFilter _blur(double sigma) =>
    ImageFilter.blur(sigmaX: sigma, sigmaY: sigma, tileMode: TileMode.clamp);

/// Le choix actif de la navigation : ce qui passe dessous, à peine éclairci.
/// Jamais un gris posé par-dessus, qui éteindrait la couleur.
ImageFilter litFilter({double amount = 1}) => ImageFilter.compose(
      outer: _blur(AppGlass.litBlur * amount),
      inner: ColorFilter.matrix(_saturation(
          lerpDouble(1, AppGlass.litSaturation, amount)!,
          gain: lerpDouble(1, AppGlass.litGain, amount)!)),
    );

/// Le poids de chaque couleur dans la clarté.
const _r = .2126, _g = .7152, _b = .0722;

/// Matrice de saturation, avec un gain.
List<double> _saturation(double s, {double gain = 1}) {
  const r = _r, g = _g, b = _b;
  final i = 1 - s;
  return [
    gain * (r * i + s), gain * g * i, gain * b * i, 0, 0, //
    gain * r * i, gain * (g * i + s), gain * b * i, 0, 0, //
    gain * r * i, gain * g * i, gain * (b * i + s), 0, 0, //
    0, 0, 0, 1, 0,
  ];
}
