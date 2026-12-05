import 'notice_parser.dart' show currencyCodes, currencySymbols;

/// Finds the total, date and shop name in the OCR text of a bill.
class BillReading {
  const BillReading({this.total, this.date, this.merchant});

  final double? total;
  final DateTime? date;

  final String? merchant;
}

/// Total line markers, best first.
const _totalWords = [
  'grand total',
  'net total',
  'net amount',
  'total amount',
  'amount due',
  'balance due',
  'total payable',
  'amount payable',
  'bill amount',
  'total a pagar',
  'importe total',
  'valor total',
  'total à payer',
  'montant total',
  'net à payer',
  'gesamtbetrag',
  'gesamtsumme',
  'zu zahlen',
  'totale',
  'importo',
  'jumlah',
  'totaal',
  'summe',
  'total',
];

/// Lines whose amounts are never the total.
final _notTotal = RegExp(
  r'sub\s*-?\s*total|zwischensumme|total\s*(items?|qty|quantity|saving|savings|discount|tax|vat)|no\.?\s*of\s*items|cash|change|tender|card\s*no|balance\s*point|points?|'
  r'efectivo|cambio|vuelto|espèces|rendu|monnaie|rückgeld|wechselgeld|resto|kembalian|tunai',
  caseSensitive: false,
);

/// Bare numbers need cents or a currency mark, so phone numbers and codes are skipped.
final _money = RegExp('(?:($currencyCodes|$currencySymbols)\\s*)?(\\d{1,3}(?:[, .]\\d{3})+|\\d+)(?:([.,])(\\d{2}))?(?!\\d)', caseSensitive: false);

List<double> _amountsIn(String line) {
  final out = <double>[];
  for (final m in _money.allMatches(line)) {
    final hasCents = m.group(4) != null;
    final hasMark = m.group(1) != null;
    final whole = m.group(2)!.replaceAll(RegExp('[, .]'), '');
    if (!hasCents && !hasMark) continue;
    final v = double.parse('$whole.${m.group(4) ?? '00'}');
    if (v > 0 && v < 100000000) out.add(v);
  }
  return out;
}

double? _findTotal(List<String> lines) {
  final lower = [for (final l in lines) l.toLowerCase()];
  for (final word in _totalWords) {
    // Totals sit near the bottom: the last match wins.
    for (var i = lower.length - 1; i >= 0; i--) {
      final l = lower[i];
      if (!l.contains(word) || _notTotal.hasMatch(l)) continue;
      final here = _amountsIn(lines[i]);
      if (here.isNotEmpty) return here.last;
      // The amount may be on the next line.
      for (var j = i + 1; j < lines.length && j <= i + 2; j++) {
        if (_notTotal.hasMatch(lower[j])) continue;
        final next = _amountsIn(lines[j]);
        if (next.isNotEmpty) return next.first;
      }
    }
  }
  // No total line: the largest amount in the bottom half.
  double? best;
  for (var i = lines.length ~/ 2; i < lines.length; i++) {
    if (_notTotal.hasMatch(lower[i])) continue;
    for (final v in _amountsIn(lines[i])) {
      if (best == null || v > best) best = v;
    }
  }
  return best;
}

const _months = {
  'jan': 1,
  'ene': 1,
  'gen': 1,
  'feb': 2,
  'fev': 2,
  'fév': 2,
  'mar': 3,
  'mär': 3,
  'mrz': 3,
  'apr': 4,
  'abr': 4,
  'avr': 4,
  'may': 5,
  'mai': 5,
  'mag': 5,
  'jun': 6,
  'giu': 6,
  'jul': 7,
  'lug': 7,
  'aug': 8,
  'ago': 8,
  'aoû': 8,
  'sep': 9,
  'set': 9,
  'oct': 10,
  'okt': 10,
  'ott': 10,
  'nov': 11,
  'dec': 12,
  'dic': 12,
  'dez': 12,
  'déc': 12,
  'des': 12,
};
final _monthNames = _months.keys.join('|');

DateTime? _findDate(List<String> lines, DateTime today) {
  DateTime? ok(int y, int m, int d) {
    if (y < 100) y += 2000;
    if (m < 1 || m > 12 || d < 1 || d > 31 || y < 2000) return null;
    final date = DateTime(y, m, d);
    if (date.month != m) return null;
    if (date.isAfter(today.add(const Duration(days: 1)))) return null;
    return date;
  }

  for (final line in lines) {
    final l = line.toLowerCase();
    var m = RegExp(r'\b(20\d{2})[-/.](\d{1,2})[-/.](\d{1,2})\b').firstMatch(l);
    if (m != null) {
      final d = ok(int.parse(m[1]!), int.parse(m[2]!), int.parse(m[3]!));
      if (d != null) return d;
    }
    // Ambiguous order: keep the reading closest to today.
    m = RegExp(r'\b(\d{1,2})[-/.](\d{1,2})[-/.](\d{2,4})\b').firstMatch(l);
    if (m != null) {
      final a = int.parse(m[1]!), b = int.parse(m[2]!), c = int.parse(m[3]!);
      final options = [
        ok(c, b, a), // day-month-year
        ok(c, a, b), // month-day-year
        if (m[3]!.length == 2) ok(a, b, c), // year-month-day
      ].whereType<DateTime>().toList()..sort((x, y) => today.difference(x).inDays.abs().compareTo(today.difference(y).inDays.abs()));
      if (options.isNotEmpty) return options.first;
    }
    m = RegExp('\\b(\\d{1,2})[\\s.-]*($_monthNames)[a-zéûä]*\\.?[\\s,-]*(\\d{2,4})\\b').firstMatch(l);
    if (m != null) {
      final d = ok(int.parse(m[3]!), _months[m[2]!]!, int.parse(m[1]!));
      if (d != null) return d;
    }
    m = RegExp('\\b($_monthNames)[a-zéûä]*[\\s.-]*(\\d{1,2}),?[\\s-]*(\\d{2,4})\\b').firstMatch(l);
    if (m != null) {
      final d = ok(int.parse(m[3]!), _months[m[1]!]!, int.parse(m[2]!));
      if (d != null) return d;
    }
  }
  return null;
}

/// Lines near the top that are never the shop name.
final _notName = RegExp(
  r'receipt|invoice|tax|vat|tel|phone|fax|mobile|hotline|date|time|www|http|@|\.com|bill\s*no|no\s*[:.]|cashier|counter|welcome|thank|order|table|reg\s*no|branch|'
  r'factura|facture|rechnung|quittung|ricevuta|scontrino|recibo|ticket|kassenbon|struk|nif|cif|siret|ust',
  caseSensitive: false,
);

String? _findMerchant(List<String> lines) {
  for (final raw in lines.take(6)) {
    final l = raw.trim();
    final letters = RegExp('[A-Za-z]').allMatches(l).length;
    if (letters < 3 || _notName.hasMatch(l)) continue;
    if (RegExp(r'\d').allMatches(l).length > letters) continue;
    return _titleCase(l.replaceAll(RegExp(r'[*#=_~|]+'), ' ').replaceAll(RegExp(r'\s+'), ' ').trim());
  }
  return null;
}

/// Title Case; short all-capital words stay.
String _titleCase(String s) => s
    .split(' ')
    .map((w) {
      final letters = w.replaceAll(RegExp('[^A-Za-z]'), '');
      if (letters.length > 1 && letters.length <= 3 && letters == letters.toUpperCase()) return w;
      final i = w.indexOf(RegExp('[A-Za-z]'));
      return i < 0 ? w : w.substring(0, i) + w[i].toUpperCase() + w.substring(i + 1).toLowerCase();
    })
    .join(' ');

BillReading readBill(List<String> lines, {DateTime? today}) {
  final clean = [for (final l in lines) l.trim()].where((l) => l.isNotEmpty).toList();
  return BillReading(total: _findTotal(clean), date: _findDate(clean, today ?? DateTime.now()), merchant: _findMerchant(clean));
}

/// Generic words on a bill that suggest a category.
const billKeywords = {
  'groceries': [
    'supermarket',
    'super market',
    'hypermarket',
    'minimarket',
    'mini market',
    'grocery',
    'groceries',
    'grocer',
    'market',
    'supermercado',
    'mercado',
    'supermarché',
    'hypermarché',
    'épicerie',
    'supermarkt',
    'lebensmittel',
    'supermercato',
    'alimentari',
    'pasar',
    'swalayan',
  ],
  'food': [
    'restaurant',
    'restaurante',
    'ristorante',
    'cafe',
    'café',
    'cafeteria',
    'coffee',
    'bakery',
    'pizzeria',
    'pizza',
    'burger',
    'bistro',
    'diner',
    'takeaway',
    'take away',
    'canteen',
    'food court',
    'panadería',
    'boulangerie',
    'bäckerei',
    'panetteria',
    'trattoria',
    'brasserie',
    'warung',
  ],
  'health': [
    'pharmacy',
    'chemist',
    'drugstore',
    'farmacia',
    'pharmacie',
    'apotheke',
    'apotek',
    'hospital',
    'hôpital',
    'krankenhaus',
    'ospedale',
    'clinic',
    'clínica',
    'clinique',
    'klinik',
    'medical',
    'dental',
    'dentist',
    'optician',
    'laboratory',
  ],
  'transport': [
    'fuel',
    'petrol',
    'diesel',
    'gasoline',
    'gas station',
    'filling station',
    'service station',
    'gasolinera',
    'gasolina',
    'carburant',
    'tankstelle',
    'benzin',
    'taxi',
    'parking',
    'estacionamiento',
    'stationnement',
    'parkhaus',
    'bus',
    'metro',
    'subway',
    'railway',
    'train',
    'tren',
    'toll',
    'peaje',
    'péage',
    'maut',
    'route',
    'journey',
    'fare',
    'depot',
  ],
  'bills': ['electricity', 'electricidad', 'électricité', 'strom', 'elettricità', 'water bill', 'utility', 'utilities', 'internet', 'broadband', 'telecom'],
  'shopping': ['fashion', 'clothing', 'apparel', 'boutique', 'shoes', 'footwear', 'electronics', 'department store', 'mall'],
  'fun': ['cinema', 'cine', 'cinéma', 'kino', 'movie', 'theatre', 'theater', 'concert'],
  'education': ['bookshop', 'bookstore', 'librería', 'librairie', 'buchhandlung', 'stationery', 'papelería', 'papeterie', 'tuition', 'school', 'university'],
  'travel': ['hotel', 'hostel', 'airline', 'airlines', 'airways', 'airport', 'resort', 'guest house', 'travel agency', 'tours'],
};

String? categoryFromWords(List<String> lines) {
  final text = lines.join(' ').toLowerCase();
  // Whole words only.
  bool has(String w) => RegExp('(^|[^a-z])${RegExp.escape(w)}(\$|[^a-z])').hasMatch(text);
  for (final e in billKeywords.entries) {
    if (e.value.any(has)) return e.key;
  }
  return null;
}

class ScannedBill {
  const ScannedBill({required this.imagePath, required this.lines, required this.reading});
  final String imagePath;
  final List<String> lines;
  final BillReading reading;
}
