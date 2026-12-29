import 'package:flutter/material.dart';
import 'core/services/notification_service.dart';
import 'features/timestamp/presentation/pages/timestamp_home_page.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await NotificationService.init();
  runApp(const AjlTimestampApp());
}

class AjlTimestampApp extends StatelessWidget {
  const AjlTimestampApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'AJL Timestamp',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF0D47A1)),
        useMaterial3: true,
      ),
      home: const TimestampHomePage(),
    );
  }
}
