/// Baris struk dengan [left] rata kiri dan [right] rata kanan, selebar [width] karakter.
///
/// Font A: 32 karakter untuk kertas 58 mm, 48 untuk 80 mm.
/// [left] dipotong bila tidak muat, karena [right] biasanya nominal dan harus utuh.
String receiptRow(String left, String right, {int width = 32}) {
  final room = width - right.length - 1;
  if (room < 0) throw ArgumentError.value(right, 'right', 'lebih lebar dari kertas');
  final label = left.length > room ? left.substring(0, room) : left;
  return label.padRight(room + 1) + right;
}
