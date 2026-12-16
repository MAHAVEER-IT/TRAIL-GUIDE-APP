import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'providers/sos_provider.dart';
import 'services/pdr_sensor_fusion_service.dart';
import 'services/database_service.dart';
import 'screens/landing_screen.dart';
import 'ui/trail_ui.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await DatabaseService.init();
  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => SosProvider()),
        ChangeNotifierProvider(create: (_) => PdrSensorFusionService()),
      ],
      child: const TrailGuideApp(),
    ),
  );
}

class TrailGuideApp extends StatelessWidget {
  const TrailGuideApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'TrailGuide SOS Mesh',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: Brightness.dark,
        scaffoldBackgroundColor: TrailColors.ink,
        colorScheme: const ColorScheme.dark(
          primary: TrailColors.lime,
          secondary: TrailColors.moss,
          surface: TrailColors.surface,
          error: TrailColors.danger,
        ),
        useMaterial3: true,
        appBarTheme: const AppBarTheme(
          backgroundColor: TrailColors.ink,
          foregroundColor: TrailColors.mist,
          surfaceTintColor: Colors.transparent,
          elevation: 0,
        ),
        textTheme: const TextTheme(
          headlineMedium: TextStyle(
            fontWeight: FontWeight.w800,
            color: TrailColors.mist,
          ),
          titleLarge: TextStyle(
            fontWeight: FontWeight.w800,
            color: TrailColors.mist,
          ),
          bodyMedium: TextStyle(color: TrailColors.mist),
          labelLarge: TextStyle(
            color: TrailColors.sand,
            fontSize: 11,
            letterSpacing: 1.6,
            fontWeight: FontWeight.w800,
          ),
        ),
        pageTransitionsTheme: const PageTransitionsTheme(
          builders: {
            TargetPlatform.android: FadeUpwardsPageTransitionsBuilder(),
          },
        ),
      ),
      home: const LandingScreen(),
    );
  }
}
