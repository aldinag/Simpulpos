import 'package:simpul_escpos/simpul_escpos.dart';
import 'package:test/test.dart';

void main() {
  test('nominal rata kanan selebar kertas', () {
    expect(receiptRow('Es Kopi', '22.000', width: 20), 'Es Kopi       22.000');
  });

  test('nama panjang dipotong, nominal tetap utuh', () {
    expect(receiptRow('Kaos Basic Hitam', '99.000', width: 16), 'Kaos Basi 99.000');
  });
}
