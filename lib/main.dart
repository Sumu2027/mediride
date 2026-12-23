import 'dart:async';

import 'package:app_links/app_links.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'screens/splash_screen.dart';
import 'screens/reset_password_page.dart';
import 'package:shared_preferences/shared_preferences.dart';

final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();

Uri? initialLaunchUri;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Initialize SharedPreferences
  final preferences = await SharedPreferences.getInstance();

  // Capture incoming URL
  if (kIsWeb) {
    initialLaunchUri = Uri.base;
  } else {
    try {
      initialLaunchUri = await AppLinks().getInitialLink();
    } catch (e) {
      debugPrint('Could not read initial app link: $e');
    }
  }

  await Supabase.initialize(
    url: 'https://htcdrkiwxpzcbokjjaxg.supabase.co',
    anonKey: 'sb_publishable_kQsPdd_FeJLpoFFdU6ujUg_gKsyGklg',
  );

  runApp(MediRideApp(preferences: preferences));
}

class MediRideApp extends StatefulWidget {
  final SharedPreferences preferences;

  const MediRideApp({super.key, required this.preferences});

  @override
  State<MediRideApp> createState() => _MediRideAppState();
}

class _MediRideAppState extends State<MediRideApp> {
  StreamSubscription<AuthState>? _authSubscription;

  bool _recoveryPageOpened = false;
  ThemeMode _themeMode = ThemeMode.system;

  // Only identify the actual reset-password URL.
  bool get _isRecoveryLink {
    final uri = initialLaunchUri;

    if (uri == null) return false;

    if (kIsWeb) {
      return uri.path.replaceAll(RegExp(r'/$'), '') == '/reset-password' &&
          uri.queryParameters.containsKey('code');
    }

    return uri.scheme == 'mediride' && uri.host == 'reset-password';
  }

  @override
  void initState() {
    super.initState();
    // Load Saved Theme
    final savedTheme = widget.preferences.getString('theme_mode') ?? 'system';

    _themeMode = switch (savedTheme) {
      'light' => ThemeMode.light,
      'dark' => ThemeMode.dark,
      _ => ThemeMode.system,
    };

    _authSubscription = Supabase.instance.client.auth.onAuthStateChange.listen(
      (data) {
        debugPrint('Supabase auth event: ${data.event}');

        if (data.event == AuthChangeEvent.passwordRecovery) {
          _openResetPasswordPage();
        }
      },
      onError: (Object error, StackTrace stackTrace) {
        debugPrint('Supabase auth error: $error');
      },
    );

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;

      final session = Supabase.instance.client.auth.currentSession;

      if (_isRecoveryLink && session != null) {
        _openResetPasswordPage();
      }
    });
  }

  Future<void> changeTheme(ThemeMode mode) async {
    setState(() {
      _themeMode = mode;
    });

    final themeValue = switch (mode) {
      ThemeMode.light => 'light',
      ThemeMode.dark => 'dark',
      ThemeMode.system => 'system',
    };

    await widget.preferences.setString('theme_mode', themeValue);
  }

  void _openResetPasswordPage() {
    if (_recoveryPageOpened) return;

    _recoveryPageOpened = true;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      final navigator = navigatorKey.currentState;

      if (!mounted || navigator == null) {
        _recoveryPageOpened = false;
        return;
      }

      Navigator.pushAndRemoveUntil(
        context,
        MaterialPageRoute(
          builder: (_) => ResetPasswordPage(
            themeMode: _themeMode,
            onThemeChanged: changeTheme,
          ),
        ),
        (route) => false,
      );
    });
  }

  @override
  void dispose() {
    _authSubscription?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final hasRecoverySession =
        _isRecoveryLink && Supabase.instance.client.auth.currentSession != null;

    return MaterialApp(
      navigatorKey: navigatorKey,
      debugShowCheckedModeBanner: false,
      title: 'MediRide',

      // Light Theme
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF2563EB)),
        useMaterial3: true,
      ),

      // Theme Mode Selection
      themeMode: _themeMode,

      // Dark Theme
      darkTheme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF2563EB),
          brightness: Brightness.dark,
        ),
        useMaterial3: true,
      ),

      home: hasRecoverySession
          ? ResetPasswordPage(
              themeMode: _themeMode,
              onThemeChanged: changeTheme,
            )
          : SplashScreen(themeMode: _themeMode, onThemeChanged: changeTheme),
    );
  }
}
