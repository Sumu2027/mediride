import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'login_screen.dart';
import 'home_screen.dart';
import 'admin/admin_dashboard.dart';
import 'driver/driver_dashboard.dart';

class AuthGate extends StatelessWidget {
  final ThemeMode themeMode;
  final Future<void> Function(ThemeMode) onThemeChanged;

  const AuthGate({
    super.key,
    required this.themeMode,
    required this.onThemeChanged,
  });
  Future<String?> _getUserRole() async {
    final supabase = Supabase.instance.client;
    final user = supabase.auth.currentUser;

    if (user == null) return null;

    // Check driver application status
    final application = await supabase
        .from('driver_applications')
        .select('status')
        .eq('user_id', user.id)
        .maybeSingle();

    if (application != null) {
      final status = application['status'].toString().trim().toLowerCase();

      if (status == 'pending' || status == 'rejected') {
        await supabase.auth.signOut();
        return null;
      }
    }

    // Check profile role
    final profile = await supabase
        .from('profiles')
        .select('role')
        .eq('id', user.id)
        .maybeSingle();

    return profile?['role']?.toString().trim().toLowerCase();
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<AuthState>(
      stream: Supabase.instance.client.auth.onAuthStateChange,
      builder: (context, snapshot) {
        final session =
            snapshot.data?.session ??
            Supabase.instance.client.auth.currentSession;

        // Login না থাকলে Login Screen
        if (session == null) {
          return LoginScreen(
            themeMode: themeMode,
            onThemeChanged: onThemeChanged,
          );
        }

        return FutureBuilder<String?>(
          key: ValueKey(session.user.id),
          future: _getUserRole(),
          builder: (context, roleSnapshot) {
            // Role Load হওয়ার সময়
            if (roleSnapshot.connectionState == ConnectionState.waiting) {
              return const Scaffold(
                body: Center(child: CircularProgressIndicator()),
              );
            }

            // Role Load করতে Error হলে
            if (roleSnapshot.hasError) {
              return Scaffold(
                body: Center(
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.error_outline,
                          color: Colors.red,
                          size: 45,
                        ),
                        const SizedBox(height: 15),
                        const Text(
                          'Unable to load user role.',
                          style: TextStyle(fontSize: 18),
                        ),
                        const SizedBox(height: 15),
                        ElevatedButton(
                          onPressed: () {
                            Navigator.pushReplacement(
                              context,
                              MaterialPageRoute(
                                builder: (_) => AuthGate(
                                  themeMode: themeMode,
                                  onThemeChanged: onThemeChanged,
                                ),
                              ),
                            );
                          },
                          child: const Text('Try Again'),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            }

            final role = roleSnapshot.data;

            // MediUser Home Screen
            if (role == 'mediuser') {
              return HomeScreen(
                themeMode: themeMode,
                onThemeChanged: onThemeChanged,
              );
            }

            // Admin Dashboard
            if (role == 'admin') {
              return const AdminDashboard();
            }

            // Driver Dashboard
            if (role == 'driver') {
              return const DriverDashboard();
            }

            // Invalid Role
            return const Scaffold(
              body: Center(
                child: Text(
                  'Invalid user role. Please contact support.',
                  style: TextStyle(fontSize: 16),
                ),
              ),
            );
          },
        );
      },
    );
  }
}
