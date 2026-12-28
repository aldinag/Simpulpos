import 'package:material_ui/material_ui.dart';

void main() => runApp(const SimpulPosApp());

class SimpulPosApp extends StatelessWidget {
  const SimpulPosApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Simpul POS',
      theme: ThemeData(colorSchemeSeed: Colors.teal),
      home: const Scaffold(body: Center(child: Text('Simpul POS'))),
    );
  }
}
