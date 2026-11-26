import 'package:flutter/material.dart';
import 'screens/home_screen.dart';

void main() {
  runApp(const CareNearApp());
}

class CareNearApp extends StatelessWidget {
  const CareNearApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'CareNear India',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF00897B),
          primary: const Color(0xFF0A2540),
        ),
        useMaterial3: true,
      ),
      home: const HomeScreen(),
    );
  }
}
