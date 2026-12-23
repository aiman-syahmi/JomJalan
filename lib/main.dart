import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'screens/map_screen.dart';

void main() {
  runApp(const JomJalanApp());
}

class JomJalanApp extends StatelessWidget {
  const JomJalanApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'JomJalan',
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark(useMaterial3: true),
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: const [
        Locale('en'),
      ],
      home: const MapScreen(),
    );
  }
}