/// Reads bank notifications in many languages: amount, direction and who. Rules only.
library;

class MoneyNotice {
  const MoneyNotice({required this.amount, required this.isIncome, this.party, this.currency});
  final double amount;
  final bool isIncome;

  final String? party;

  final String? currency;
}

const currencyCodes =
    'USD|EUR|GBP|INR|LKR|PKR|BDT|NPR|AED|SAR|QAR|KWD|BHD|OMR|EGP|NGN|KES|GHS|ZAR|UGX|TZS|ETB|MAD|'
    'JPY|CNY|RMB|HKD|TWD|KRW|SGD|MYR|IDR|THB|PHP|VND|AUD|NZD|CAD|MXN|BRL|ARS|CLP|COP|PEN|UYU|'
    'CHF|SEK|NOK|DKK|PLN|CZK|HUF|RON|BGN|TRY|RUB|UAH|KZT|ILS|ISK';
const currencySymbols = r'R\$|S\$|A\$|C\$|NZ\$|HK\$|US\$|\$|€|£|¥|₹|₩|₦|₱|₫|₺|₽|₴|₪|₸|৳|₨|฿|zł|Kč|kr|Ft|RM|Rp|Rs\.?|lei|лв|руб\.?|грн';

const _number = r"\d{1,3}(?:[.,  '’]\d{2,3})+(?:[.,]\d{1,2})?|\d+(?:[.,]\d{1,2})?";

final _amount = RegExp('(?:(?<cur1>$currencyCodes|$currencySymbols)\\s?(?<num1>$_number))|(?:(?<num2>$_number)\\s?(?<cur2>$currencyCodes|$currencySymbols))', caseSensitive: false);

/// "Credit card" alone is neither.
final _out = RegExp(
  [
    r'debit(ed)?',
    r'spent',
    r'purchase[ds]?',
    r'paid',
    r'payment',
    r'withdrawn?',
    r'withdrawal',
    r'\bpos\b',
    r'charged',
    r'sent',
    r'transferred to',
    r'deducted',
    r'bought',
    r'bill paid',
    r'auto-?debit',
    r'compra',
    r'pago',
    r'pagado',
    r'retiro',
    r'cargo',
    r'd[ée]bito',
    r'enviado',
    r'transferencia enviada',
    r'achat',
    r'paiement',
    r'retrait',
    r'd[ée]bit[ée]?',
    r'pr[ée]l[èe]vement',
    r'zahlung',
    r'belastet',
    r'belastung',
    r'abbuchung',
    r'kauf',
    r'lastschrift',
    r'acquisto',
    r'pagamento',
    r'addebito',
    r'prelievo',
    r'spisanie',
    r'списан',
    r'оплата',
    r'покупка',
    r'снятие',
    r'pembayaran',
    r'pembelian',
    r'penarikan',
    r'harcama',
    r'ödeme',
  ].join('|'),
  caseSensitive: false,
);
final _in = RegExp(
  [
    r'credited',
    r'received',
    r'deposit(ed)?',
    r'refund(ed)?',
    r'reversal',
    r'salary',
    r'incoming',
    r'cashback',
    r'added to your',
    r'abono',
    r'abonado',
    r'dep[óo]sito',
    r'recibid[oa]',
    r'recibi(ó|ste)',
    r'ingreso',
    r'reembolso',
    r'recebid[oa]',
    r'recebeu',
    r'cr[ée]dito',
    r'cr[ée]dit[ée]',
    r're[çc]u',
    r'virement re[çc]u',
    r'remboursement',
    r'gutschrift',
    r'eingang',
    r'erhalten',
    r'gutgeschrieben',
    r'accredito',
    r'ricevuto',
    r'rimborso',
    r'зачислен',
    r'поступлен',
    r'пополнен',
    r'diterima',
    r'masuk',
    r'gelen',
    r'yatırıldı',
  ].join('|'),
  caseSensitive: false,
);

/// Used only when no clear money word is found.
final _weakOut = RegExp(r'transaction|\btxn\b|card (was )?used|used your card|transacci[óo]n|transa[çc][ãa]o|op[ée]ration|umsatz|operazione', caseSensitive: false);

final _balanceBefore = RegExp(
  r'(bal(ance)?|avl|avail(able)?|saldo|solde|kontostand|disponible|dispon[íi]vel|остаток|баланс|limit|credit limit)[^0-9]{0,15}$',
  caseSensitive: false,
);

/// Where each amount with a currency sits in [text], in order.
List<(int, int)> amountRanges(String text) => [for (final m in _amount.allMatches(text)) (m.start, m.end)];

/// The last separator is the decimal point when one or two digits follow.
double? parseNumber(String raw) {
  final s = raw.replaceAll(RegExp(r"[\s  '’]"), '');
  final last = s.lastIndexOf(RegExp('[.,]'));
  if (last < 0) return double.tryParse(s);
  final tail = s.length - last - 1;
  if (tail == 1 || tail == 2) {
    return double.tryParse('${s.substring(0, last).replaceAll(RegExp('[.,]'), '')}.${s.substring(last + 1)}');
  }
  return double.tryParse(s.replaceAll(RegExp('[.,]'), ''));
}

MoneyNotice? readNotice(String title, String text) {
  final all = '$title. $text'.replaceAll(RegExp(r'\s+'), ' ');
  final lower = all.toLowerCase();

  double? amount;
  String? currency;
  for (final m in _amount.allMatches(all)) {
    // Skip balance figures.
    final before = lower.substring(0, m.start);
    if (_balanceBefore.hasMatch(before.substring(before.length < 30 ? 0 : before.length - 30))) continue;
    final v = parseNumber((m.namedGroup('num1') ?? m.namedGroup('num2'))!);
    if (v != null && v > 0) {
      amount = v;
      currency = m.namedGroup('cur1') ?? m.namedGroup('cur2');
      break;
    }
  }
  if (amount == null) return null;

  final cleaned = lower.replaceAll(RegExp(r'credit\s*card|tarjeta de cr[ée]dito|carte de cr[ée]dit|kreditkarte|cart[ãa]o de cr[ée]dito'), '');
  final i = _in.firstMatch(cleaned);
  final o = _out.firstMatch(cleaned) ?? (i == null ? _weakOut.firstMatch(cleaned) : null);
  if (o == null && i == null) return null;
  // The first money word decides the direction.
  final isIncome = i != null && (o == null || i.start < o.start);

  return MoneyNotice(amount: amount, isIncome: isIncome, party: _party(all, isIncome), currency: currency);
}

/// The name stops at a long number.
String? _party(String all, bool isIncome) {
  final words = isIncome ? r'from|by|de|von|da|от' : r'at|to|@|merchant[:\s]|en|chez|bei|presso|в';
  final m = RegExp(
    '(?:^|\\s)(?:$words)\\s+([A-Za-zÀ-ÿĀ-žА-я][A-Za-zÀ-ÿĀ-žА-я0-9&\'. -]{1,40}?)'
    '(?=\\s+(?:on|for|via|ref|using|with|at|dated|from|is|was|el|le|am|il|le|по)\\b|[.,;:]|\\s+\\d{5,}|\$)',
    caseSensitive: false,
  ).firstMatch(all);
  if (m == null) return null;
  final name = m.group(1)!.trim();
  if (RegExp(r'^(your|own|self|my|a/?c|account|card|the|you|su|votre|ihr|tu|sua|il|la|el)\b', caseSensitive: false).hasMatch(name) || name.length < 2) return null;
  if (RegExp('^($currencyCodes)\$', caseSensitive: false).hasMatch(name)) return null;
  return name
      .split(RegExp(r'\s+'))
      .map((w) {
        final letters = w.replaceAll(RegExp(r'[^A-Za-zÀ-ÿ]'), '');
        if (letters.length > 1 && letters.length <= 3 && letters == letters.toUpperCase()) return w;
        return w.isEmpty ? w : w[0].toUpperCase() + w.substring(1).toLowerCase();
      })
      .join(' ');
}

double? feeIn(String text) {
  final m = RegExp(
    '(?:fee|fees|charge|charges|commission|service charge|surcharge|comisi[óo]n|tarifa|taxa|frais|geb[üu]hr|commissione|комиссия)'
    '[^0-9\\n]{0,15}?(?:(?:$currencyCodes|$currencySymbols)\\s?)?($_number)',
    caseSensitive: false,
  ).firstMatch(text);
  final v = m == null ? null : parseNumber(m.group(1)!);
  return v != null && v > 0 ? v : null;
}
