import 'dart:async';
import 'package:flutter/material.dart';
import 'cloud_sync.dart';
import 'database_factory.dart';
import 'family_home.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  initializeDatabaseFactoryForPlatform();
  runApp(const SeafoodApp());
  unawaited(_removeLegacySavedPassword());
  // Firebase/session restoration must not block the first frame. This keeps
  // the app usable offline and avoids a blank page if the network stalls.
  unawaited(CloudSync.instance.initialize());
}

// Firebase Auth restores sessions itself; never store a plaintext password.
Future<void> _removeLegacySavedPassword() async {
  try {
    await SharedPreferencesAsync().remove('familyapp.saved_password');
  } catch (_) { /* Storage unavailable; startup must continue. */ }
}

class SeafoodApp extends StatelessWidget {
  const SeafoodApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'Hải sản gia đình',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          colorScheme: ColorScheme.fromSeed(
                  seedColor: const Color(0xff076f62),
                  brightness: Brightness.light)
              .copyWith(
            primary: const Color(0xff076f62),
            onPrimary: Colors.white,
            secondary: const Color(0xffa45b0b),
            onSecondary: Colors.white,
            secondaryContainer: const Color(0xffffedcf),
            onSecondaryContainer: const Color(0xff633800),
            tertiary: const Color(0xffa94d16),
            onTertiary: Colors.white,
            surface: Colors.white,
          ),
          useMaterial3: true,
          scaffoldBackgroundColor: const Color(0xfff5f7f7),
          cardTheme: CardThemeData(
              color: Colors.white,
              elevation: 0,
              margin: const EdgeInsets.only(bottom: 10),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(20),
                  side: const BorderSide(color: Color(0xffe7eeeb)))),
          inputDecorationTheme: InputDecorationTheme(
              floatingLabelBehavior: FloatingLabelBehavior.never,
              filled: true,
              helperMaxLines: 4,
              errorMaxLines: 4,
              fillColor: Colors.white,
              border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: const BorderSide(color: Color(0xffdce7e3))),
              enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: const BorderSide(color: Color(0xffdce7e3))),
              focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide:
                      const BorderSide(color: Color(0xff087f72), width: 1.5)),
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 16, vertical: 17)),
          appBarTheme: const AppBarTheme(
              backgroundColor: Color(0xfff5f7f7),
              foregroundColor: Color(0xff183b36),
              centerTitle: false,
              scrolledUnderElevation: 0,
              surfaceTintColor: Colors.transparent,
              titleTextStyle: TextStyle(
                  color: Color(0xff183b36),
                  fontSize: 20,
                  fontWeight: FontWeight.w700)),
          navigationBarTheme: NavigationBarThemeData(
              backgroundColor: Colors.white,
              indicatorColor: const Color(0xffd9f1e9),
              elevation: 0,
              height: 70,
              labelTextStyle: WidgetStateProperty.resolveWith((states) =>
                  TextStyle(
                      fontWeight: states.contains(WidgetState.selected)
                          ? FontWeight.w700
                          : FontWeight.w500,
                      fontSize: 11))),
          floatingActionButtonTheme: const FloatingActionButtonThemeData(
              backgroundColor: Color(0xff087f72),
              foregroundColor: Colors.white,
              elevation: 3),
          outlinedButtonTheme: OutlinedButtonThemeData(style:OutlinedButton.styleFrom(
            minimumSize:const Size(48,48), foregroundColor:const Color(0xff076f62),
            side:const BorderSide(color:Color(0xff82b5a8)),shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(14)),
            padding:const EdgeInsets.symmetric(horizontal:12,vertical:12))),
          textButtonTheme:TextButtonThemeData(style:TextButton.styleFrom(minimumSize:const Size(44,44))),
          filledButtonTheme: FilledButtonThemeData(
              style: FilledButton.styleFrom(
                  minimumSize:const Size(48,48),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14)),
                  padding: const EdgeInsets.symmetric(
                      horizontal: 18, vertical: 14))),
        ),
        home: const FamilyHomeScreen(),
      );
}
