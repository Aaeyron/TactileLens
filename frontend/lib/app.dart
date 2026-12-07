// GUIDE: The main app widget: theme (colors, fonts) and first screen.
// TAGALOG: Pangunahing widget ng app: tema at unang screen.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'screens/splash/splash_screen.dart';
import 'utils/slide_page_transitions.dart';

// App colors and fonts (Kulay at font ng app)
/// The app's theme. Screen transitions are a horizontal slide only.
ThemeData appTheme() {
  return ThemeData(
    colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF0D47A1)),
    pageTransitionsTheme: slidePageTransitionsTheme,
    appBarTheme: const AppBarTheme(
      backgroundColor: Color(0xFF0D47A1),
      foregroundColor: Colors.white,
      systemOverlayStyle: SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.light,
        statusBarBrightness: Brightness.dark,
      ),
    ),
    snackBarTheme: const SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: Color(0xFF0D47A1),
      contentTextStyle: TextStyle(
        color: Colors.white,
        fontFamily: 'Poppins',
        fontWeight: FontWeight.w500,
      ),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(12)),
      ),
      elevation: 6,
    ),
  );
}

// Root widget of the whole app (Ugat na widget ng buong app)
class TactileLensApp extends StatelessWidget {
  const TactileLensApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'TactileLens',
      theme: appTheme(),
      home: const SplashScreen(),
    );
  }
}
