/// Amounts for each part of a split payment. A part with a typed amount keeps it; the others (null) share
/// what is left equally, the last one taking any rounding. Nothing goes below zero.
List<double> fillShares(double total, List<double?> typed, {int decimals = 2}) {
  final scale = _pow10(decimals);
  int units(double v) => (v * scale).round();
  final totalUnits = units(total);
  final fixed = typed.fold<int>(0, (s, v) => s + (v == null ? 0 : units(v)));
  final open = typed.where((v) => v == null).length;
  final left = (totalUnits - fixed).clamp(0, totalUnits);
  final each = open == 0 ? 0 : left ~/ open;
  var given = 0, seen = 0;
  return [
    for (final v in typed)
      if (v != null)
        v
      else
        () {
          seen++;
          final u = seen == open ? left - given : each;
          given += u;
          return u / scale;
        }(),
  ];
}

int _pow10(int n) {
  var r = 1;
  for (var i = 0; i < n; i++) {
    r *= 10;
  }
  return r;
}
