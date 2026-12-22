import 'package:flutter/material.dart';

import 'app.dart';
import 'core/data/supabase_runtime.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SupabaseRuntime.initialize();
  runApp(const SmritiApp());
}
