import 'package:flutter_test/flutter_test.dart';
import 'package:kasi/data/bill_parser.dart';

final today = DateTime(2026, 12, 3);
BillReading read(String text) => readBill(text.trim().split('\n'), today: today);

void main() {
  test('a supermarket bill: name, total and date', () {
    final r = read('''
KEELLS SUPER
No. 117, Galle Road, Colombo 03
Tel: 011 2303500
Date: 02/12/2026  Time: 18:42
Bill No: 00451
Milk Powder 400g     1    1,150.00
Bread                2      340.00
Sub Total                 1,490.00
Discount                    -40.00
NET TOTAL                 1,450.00
CASH                      2,000.00
CHANGE                      550.00
No of items: 3
''');
    expect(r.merchant, 'Keells Super');
    expect(r.total, 1450.00);
    expect(r.date, DateTime(2026, 12, 2));
  });

  test('the total on the line below its label', () {
    final r = read('''
City Pharmacy
Invoice
Paracetamol 2 x 45.00     90.00
TOTAL
Rs. 2,350.00
Thank you
''');
    expect(r.merchant, 'City Pharmacy');
    expect(r.total, 2350.00);
  });

  test('subtotal, tax and cash lines are never the total', () {
    final r = read('''
CAFE MOCHA
SUBTOTAL 1,000.00
VAT 18% 180.00
GRAND TOTAL 1,180.00
CASH 1,500.00
''');
    expect(r.total, 1180.00);
  });

  test('without a total line, the largest amount near the bottom', () {
    final r = read('''
FUEL STATION 21
Petrol 92
Litres 3.50
Unit price 300.00
Amount 1,050.00
''');
    expect(r.total, 1050.00);
  });

  test('dates in other shapes, and none from the future', () {
    expect(read('Shop\n2026-11-28 10:00\nTotal 5.00').date, DateTime(2026, 11, 28));
    expect(read('Shop\n28 Nov 2026\nTotal 5.00').date, DateTime(2026, 11, 28));
    expect(read('Shop\nNov 28, 2026\nTotal 5.00').date, DateTime(2026, 11, 28));
    expect(read('Shop\n28-11-26\nTotal 5.00').date, DateTime(2026, 11, 28));
    expect(read('Shop\n15/01/2027\nTotal 5.00').date, isNull);
  });

  test('phone numbers and item codes are not read as money', () {
    final r = read('''
ABC STORES
Tel 0771234567
Item 885566 x1
Total 250.00
''');
    expect(r.total, 250.00);
    expect(r.merchant, 'ABC Stores');
  });

  test('words on the bill suggest a category', () {
    expect(categoryFromWords(['CITY PHARMACY', 'Total 500.00']), 'health');
    expect(categoryFromWords(['Green Valley Supermarket']), 'groceries');
    expect(categoryFromWords(['Supermercado La Esquina']), 'groceries');
    expect(categoryFromWords(['Boulangerie du Coin']), 'food');
    expect(categoryFromWords(['Something else']), isNull);
  });

  test('a bus ticket: year-first date and Transport', () {
    const lines = [
      'Giriulla',
      'BIN:NB-9746 Normal Cia.GU-<1 RT#:34/1',
      'Ref:336590427449',
      'D:26-12-01 T:21:31:55',
      'ROUTE :34/1 Gıriulla-Negamibo',
      'Negamtbo-Parnala',
      '(Jourriey 31.40 KM)',
      'FULL: 1 *177.00 = 1?7.00',
      'TOTAL : Rs.177.00',
      'Depot iiotline :03722830öI',
    ];
    final r = readBill(lines, today: today);
    expect(r.total, 177.00);
    expect(r.date, DateTime(2026, 12, 1));
    expect(categoryFromWords(lines), 'transport');
  });

  test('keywords match whole words only', () {
    expect(categoryFromWords(['Vijitha Yapa Bookshop', 'Stationery items']), 'education');
    expect(categoryFromWords(['Business Centre']), isNull);
  });

  test('totals, amounts and dates the way bills print them elsewhere', () {
    final de = readBill(['Bäckerei Schmidt', 'Datum: 03.12.2026', 'Brot 2,50 €', 'Summe 12,50 €', 'Bar 20,00 €', 'Rückgeld 7,50 €'], today: today);
    expect(de.total, 12.50);
    expect(de.date, DateTime(2026, 12, 3));
    final es = readBill(['Supermercado Sol', '3 dic 2026', 'TOTAL A PAGAR 1.234,50', 'EFECTIVO 1.300,00', 'CAMBIO 65,50'], today: today);
    expect(es.total, 1234.50);
    expect(es.date, DateTime(2026, 12, 3));
  });
}
