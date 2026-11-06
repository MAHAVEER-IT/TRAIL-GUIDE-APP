import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'providers/sos_provider.dart';
import 'services/pdr_sensor_fusion_service.dart';
import 'services/database_service.dart';
import 'screens/landing_screen.dart';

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
        scaffoldBackgroundColor: const Color(0xFF050505),
        colorScheme: const ColorScheme.dark(
          primary: Color(0xFF34D399),
          secondary: Color(0xFF22D3EE),
          surface: Color(0xFF0F0F11),
        ),
        useMaterial3: true,
      ),
      home: const LandingScreen(),
    );
  }
}
