import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'core/app_theme.dart';
import 'core/permission_service.dart';
import 'features/home/home_screen.dart';
import 'providers/settings_provider.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  
  // Request permissions on startup for absolute final version smoothness
  await PermissionService.requestBluetoothPermissions();
  
  runApp(
    const ProviderScope(
      child: BreakingTheSpasmsApp(),
    ),
  );
}

class BreakingTheSpasmsApp extends ConsumerWidget {
  const BreakingTheSpasmsApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    
    return MaterialApp(
      title: 'Breaking The Spasms',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      darkTheme: AppTheme.darkTheme,
      themeMode: settings.isDarkMode ? ThemeMode.dark : ThemeMode.light,
      home: const HomeScreen(),
    );
  }
}
