/// Où mène un saut de [offset] depuis [position], dans les bornes du titre.
///
/// [duration] ne borne que si elle peut être la sienne : avant la première
/// image, elle est encore à zéro ou celle du titre d'avant, et ramènerait
/// celui-ci à son début.
Duration jumpTarget(Duration position, Duration offset, {required Duration duration}) {
  final target = position + offset;
  if (target < Duration.zero) return Duration.zero;
  final known = duration > Duration.zero && duration >= position;
  return known && target > duration ? duration : target;
}
