import 'package:flutter_test/flutter_test.dart';
import 'package:simpul_pos/main.dart';

void main() {
  testWidgets('aplikasi terbuka', (tester) async {
    await tester.pumpWidget(const SimpulPosApp());
    expect(find.text('Simpul POS'), findsOneWidget);
  });
}
