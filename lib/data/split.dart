/// Splitting a bill where each person spent a different amount. All sums are in cents, so shares add up exactly.
library;

int toCents(double v) => (v * 100).round();
double fromCents(int c) => c / 100;

enum SplitBy { spending, equally }

class SplitResult {
  const SplitResult(this.shares, this.subtotal, this.difference);

  /// What each person pays, in the order given; adds up to the bill exactly.
  final List<int> shares;
  final int subtotal;

  /// Bill minus subtotal: above 0 is charges, below 0 a discount.
  final int difference;

  /// Someone would get money back instead of paying.
  bool get hasNegative => shares.any((s) => s < 0);
}

/// Spreads the bill's charges or discount over [amounts] by [by]. Leftover cents go, one each, to the largest
/// remainders, then to earlier people, so the result never changes between runs.
SplitResult splitBill(int total, List<int> amounts, SplitBy by) {
  final n = amounts.length;
  final subtotal = amounts.fold(0, (t, a) => t + a);
  final diff = total - subtotal;
  if (n == 0) return SplitResult(const [], subtotal, diff);
  // Nothing spent by anyone: charges can only be shared equally.
  final weights = by == SplitBy.equally || subtotal <= 0 ? List.filled(n, 1) : amounts;
  final wTotal = weights.fold(0, (t, w) => t + w);
  final base = <int>[], rem = <int>[];
  for (var i = 0; i < n; i++) {
    final exact = diff * weights[i];
    // Floor division that also works for discounts (negative diff).
    final q = (exact / wTotal).floor();
    base.add(q);
    rem.add(exact - q * wTotal);
  }
  var left = diff - base.fold(0, (t, b) => t + b);
  final order = List.generate(n, (i) => i)..sort((a, b) => rem[b] != rem[a] ? rem[b].compareTo(rem[a]) : a.compareTo(b));
  for (var k = 0; left > 0; k = (k + 1) % n, left--) {
    base[order[k]]++;
  }
  return SplitResult([for (var i = 0; i < n; i++) amounts[i] + base[i]], subtotal, diff);
}
