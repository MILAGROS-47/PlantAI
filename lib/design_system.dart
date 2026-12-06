import 'package:flutter/material.dart';

class AppColors {
  static const Color deepGreen = Color(0xFF1E4A0A);
  static const Color green = Color(0xFF3DBE1F);
  static const Color lightGreen = Color(0xFF7CBF52);
  static const Color accent = Color(0xFFEF4600);
  static const Color lightAccent = Color(0xFFE8612A);
  static const Color darkAccent = Color(0xFFA4301A);

  static const Color primary = green;
  static const Color onPrimary = Colors.white;
  static const Color surface = Colors.white;
  static const Color surfaceVariant = Color(0xFFF4F7F2);
  static const Color success = deepGreen;
  static const Color error = accent;
}

class AppTypography {
  static const String fontFamily = 'Inter';

  static const TextStyle headlineSmall = TextStyle(
    fontFamily: fontFamily,
    fontWeight: FontWeight.w700,
    fontSize: 24,
  );

  static const TextStyle headlineMedium = TextStyle(
    fontFamily: fontFamily,
    fontWeight: FontWeight.w700,
    fontSize: 32,
  );

  static const TextStyle headlineLarge = TextStyle(
    fontFamily: fontFamily,
    fontWeight: FontWeight.w700,
    fontSize: 40,
  );

  static const TextStyle bodyLarge = TextStyle(
    fontFamily: fontFamily,
    fontWeight: FontWeight.w400,
    fontSize: 16,
  );

  static const TextStyle bodySmall = TextStyle(
    fontFamily: fontFamily,
    fontWeight: FontWeight.w400,
    fontSize: 14,
  );

  static const TextStyle caption = TextStyle(
    fontFamily: fontFamily,
    fontWeight: FontWeight.w500,
    fontSize: 12,
  );

  static const TextStyle button = TextStyle(
    fontFamily: fontFamily,
    fontWeight: FontWeight.w600,
    fontSize: 16,
  );
}

class DesignTokens {
  static const List<BoxShadow> elevation1 = [
    BoxShadow(color: Colors.black12, blurRadius: 4, offset: Offset(0, 1)),
  ];

  static const List<BoxShadow> elevation4 = [
    BoxShadow(color: Colors.black12, blurRadius: 12, offset: Offset(0, 4)),
  ];

  static const List<BoxShadow> elevation8 = [
    BoxShadow(color: Colors.black12, blurRadius: 24, offset: Offset(0, 8)),
  ];

  static InputDecoration inputDecoration({
    required String label,
    Widget? prefix,
    String? hint,
    bool dense = true,
  }) {
    return InputDecoration(
      labelText: label,
      hintText: hint,
      floatingLabelBehavior: FloatingLabelBehavior.auto,
      prefixIcon: prefix,
      isDense: dense,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: Colors.grey.shade300, width: 1.0),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: Colors.grey.shade300, width: 1.0),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: AppColors.primary, width: 2.0),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: AppColors.error, width: 2.0),
      ),
    );
  }
}
