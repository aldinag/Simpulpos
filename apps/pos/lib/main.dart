import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'src/config.dart';
import 'src/ui/app.dart';

void main() {
  try {
    apiUrlFromEnvironment();
  } on ConfigException catch (error) {
    runApp(ConfigErrorApp(message: error.message));
    return;
  }
  runApp(const ProviderScope(child: SimpulPosApp()));
}
