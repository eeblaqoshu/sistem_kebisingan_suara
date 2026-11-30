import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Tema aplikasi GeoLeq dengan palet gradasi biru modern & tipografi Poppins
class AppTheme {
  // Palet Warna Kategori Kebisingan & Status (High Contrast)
  static const Color greenNormal = Color(0xFF168A3C);   // Hijau (< 55 dBA)
  static const Color yellowMedium = Color(0xFFC26A00);  // Amber (55-70 dBA)
  static const Color redHigh = Color(0xFFD93025);       // Merah (> 70 dBA)
  static const Color purpleAnomaly = Color(0xFF7B1FA2); // Ungu untuk Point Anomaly
  static const Color orangeAnomaly = Color(0xFFE65100); // Oranye untuk Collective Anomaly
  static const Color grayOffline = Color(0xFF607D8B);   // Abu-abu kebiruan untuk Offline

  // Warna Background Kategori (Pastel lembut untuk grafik dan kartu)
  static const Color greenBg = Color(0xFFE6F4EA);
  static const Color yellowBg = Color(0xFFFFF4E0);
  static const Color redBg = Color(0xFFFCE8E6);
  static const Color purpleBg = Color(0xFFF3E5F5);

  // Palet Warna Biru Gelap Utama
  static const Color darkBlue = Color(0xFF091E42);      // Deep Midnight Navy
  static const Color primaryBlue = Color(0xFF0D2C54);   // Dark Ocean Blue
  static const Color brightBlue = Color(0xFF133B70);    // Rich Dark Blue
  static const Color skyBlue = Color(0xFF1D4E89);       // Slate Blue Accent
  static const Color softBlueBg = Color(0xFFE6ECF5);    // Soft Cool Blue Tint
  static const Color borderBlue = Color(0xFFD0DCEB);    // Subtle Border
  static const Color surfaceLight = Color(0xFFF4F6FA);  // Clean Cool Canvas
  static const Color cardLight = Colors.white;
  static const Color textDark = Color(0xFF0F1D36);      // Deep Navy Ink
  static const Color textMuted = Color(0xFF56657D);     // Cool Slate Muted

  // Palet Biru Gelap Siap Pakai
  static const LinearGradient primaryGradient = LinearGradient(
    colors: [darkBlue, primaryBlue],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static const LinearGradient appBarGradient = LinearGradient(
    colors: [darkBlue, primaryBlue],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static const LinearGradient softCardGradient = LinearGradient(
    colors: [Colors.white, Color(0xFFF7F9FC)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static const LinearGradient accentPillGradient = LinearGradient(
    colors: [Color(0xFFE6ECF5), Color(0xFFD6E2F0)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  // Helper AppBar Gradasi Biru agar seragam dan tidak monoton
  static AppBar buildGradientAppBar({
    required String title,
    String? subtitle,
    List<Widget>? actions,
    PreferredSizeWidget? bottom,
  }) {
    return AppBar(
      elevation: 0,
      scrolledUnderElevation: 0,
      backgroundColor: Colors.transparent,
      foregroundColor: Colors.white,
      iconTheme: const IconThemeData(color: Colors.white),
      actionsIconTheme: const IconThemeData(color: Colors.white),
      flexibleSpace: Container(
        decoration: const BoxDecoration(
          gradient: appBarGradient,
          borderRadius: BorderRadius.vertical(bottom: Radius.circular(18)),
        ),
      ),
      title: subtitle == null
          ? Text(
              title,
              style: GoogleFonts.poppins(
                fontWeight: FontWeight.w700,
                fontSize: 18,
                color: Colors.white,
                letterSpacing: -0.2,
              ),
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  style: GoogleFonts.poppins(
                    fontWeight: FontWeight.w700,
                    fontSize: 18,
                    color: Colors.white,
                    letterSpacing: -0.2,
                  ),
                ),
                Text(
                  subtitle,
                  style: GoogleFonts.poppins(
                    fontSize: 11,
                    fontWeight: FontWeight.w400,
                    color: Colors.white.withValues(alpha: 0.85),
                  ),
                ),
              ],
            ),
      actions: actions,
      bottom: bottom,
    );
  }

  // Helper mendapatkan warna berdasarkan kategori
  static Color colorForCategory(String category) {
    switch (category.toLowerCase()) {
      case 'green':
        return greenNormal;
      case 'yellow':
        return yellowMedium;
      case 'red':
        return redHigh;
      default:
        return grayOffline;
    }
  }

  // Helper mendapatkan warna latar belakang lembut
  static Color bgColorForCategory(String category) {
    switch (category.toLowerCase()) {
      case 'green':
        return greenBg;
      case 'yellow':
        return yellowBg;
      case 'red':
        return redBg;
      default:
        return const Color(0xFFEDF2F7);
    }
  }

  // Helper label teks bahasa Indonesia
  static String labelForCategory(String category) {
    switch (category.toLowerCase()) {
      case 'green':
        return 'Normal';
      case 'yellow':
        return 'Sedang';
      case 'red':
        return 'Tinggi';
      default:
        return 'Tidak Diketahui';
    }
  }

  // Helper icon untuk tri-faktor status visual
  static IconData iconForCategory(String category) {
    switch (category.toLowerCase()) {
      case 'green':
        return Icons.check_circle_outline;
      case 'yellow':
        return Icons.warning_amber_rounded;
      case 'red':
        return Icons.error_outline;
      default:
        return Icons.help_outline;
    }
  }

  // Light Theme dengan Poppins
  static ThemeData get lightTheme {
    final poppinsFont = GoogleFonts.poppins().fontFamily;
    final baseTextTheme = TextTheme(
      displayLarge: GoogleFonts.poppins(
        fontSize: 42,
        fontWeight: FontWeight.w700,
        fontFeatures: const [FontFeature.tabularFigures()],
        color: textDark,
      ),
      displayMedium: GoogleFonts.poppins(
        fontSize: 30,
        fontWeight: FontWeight.w700,
        fontFeatures: const [FontFeature.tabularFigures()],
        color: textDark,
      ),
      headlineMedium: GoogleFonts.poppins(
        fontSize: 20,
        fontWeight: FontWeight.w700,
        color: textDark,
      ),
      titleMedium: GoogleFonts.poppins(
        fontSize: 15,
        fontWeight: FontWeight.w600,
        color: textDark,
      ),
      bodyLarge: GoogleFonts.poppins(
        fontSize: 14,
        color: textDark,
      ),
      bodyMedium: GoogleFonts.poppins(
        fontSize: 13,
        color: textMuted,
      ),
      labelLarge: GoogleFonts.poppins(
        fontSize: 13,
        fontWeight: FontWeight.w600,
        color: textDark,
      ),
    );

    return ThemeData(
      useMaterial3: true,
      fontFamily: poppinsFont,
      colorScheme: ColorScheme.fromSeed(
        seedColor: primaryBlue,
        brightness: Brightness.light,
        primary: primaryBlue,
        secondary: skyBlue,
        surface: surfaceLight,
      ),
      scaffoldBackgroundColor: surfaceLight,
      textTheme: baseTextTheme,
      primaryTextTheme: baseTextTheme,
      cardTheme: CardThemeData(
        color: cardLight,
        elevation: 1.5,
        shadowColor: primaryBlue.withValues(alpha: 0.12),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: borderBlue, width: 1),
        ),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: primaryBlue,
        foregroundColor: Colors.white,
        elevation: 0,
        centerTitle: false,
        titleTextStyle: GoogleFonts.poppins(
          fontSize: 18,
          fontWeight: FontWeight.w700,
          color: Colors.white,
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: Colors.white,
        elevation: 8,
        shadowColor: darkBlue.withValues(alpha: 0.12),
        indicatorColor: softBlueBg,
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final isSelected = states.contains(WidgetState.selected);
          return GoogleFonts.poppins(
            fontSize: 11,
            fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
            color: isSelected ? primaryBlue : textMuted,
          );
        }),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          final isSelected = states.contains(WidgetState.selected);
          return IconThemeData(
            color: isSelected ? primaryBlue : textMuted,
            size: 23,
          );
        }),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: Colors.white,
        labelStyle: GoogleFonts.poppins(color: textMuted, fontSize: 13),
        hintStyle: GoogleFonts.poppins(color: textMuted.withValues(alpha: 0.7), fontSize: 13),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: borderBlue),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: borderBlue),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: brightBlue, width: 1.6),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        titleTextStyle: GoogleFonts.poppins(
          fontSize: 17,
          fontWeight: FontWeight.w700,
          color: textDark,
        ),
      ),
      materialTapTargetSize: MaterialTapTargetSize.padded,
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: primaryBlue,
          foregroundColor: Colors.white,
          minimumSize: const Size(44, 42),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          textStyle: GoogleFonts.poppins(fontWeight: FontWeight.w600, fontSize: 13),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: primaryBlue,
          side: const BorderSide(color: primaryBlue, width: 1.2),
          minimumSize: const Size(44, 42),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          textStyle: GoogleFonts.poppins(fontWeight: FontWeight.w600, fontSize: 13),
        ),
      ),
    );
  }
}
