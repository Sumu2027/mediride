import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'change_password_screen.dart';
import 'privacy_policy_screen.dart';
import 'terms_conditions_screen.dart';
import 'delete_account_screen.dart';

class SettingsScreen extends StatefulWidget {
  final ThemeMode themeMode;
  final Future<void> Function(ThemeMode) onThemeChanged;

  const SettingsScreen({
    super.key,
    required this.themeMode,
    required this.onThemeChanged,
  });

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  String _language = 'en';
  bool _loading = true;

  static const Color primaryBlue = Color(0xFF2563EB);

  @override
  void initState() {
    super.initState();
    _loadSettings();
  }

  Future<void> _loadSettings() async {
    final prefs = await SharedPreferences.getInstance();

    if (!mounted) return;

    setState(() {
      _language = prefs.getString('language') ?? 'en';
      _loading = false;
    });
  }

  Future<void> _changeLanguage(String language) async {
    final prefs = await SharedPreferences.getInstance();

    await prefs.setString('language', language);

    if (!mounted) return;

    setState(() {
      _language = language;
    });

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          language == 'en'
              ? 'Language preference saved.'
              : 'ভাষার পছন্দ সংরক্ষণ করা হয়েছে।',
        ),
      ),
    );
  }

  String get _themeName {
    switch (widget.themeMode) {
      case ThemeMode.light:
        return 'Light';
      case ThemeMode.dark:
        return 'Dark';
      case ThemeMode.system:
        return 'System Default';
    }
  }

  Future<void> _selectTheme() async {
    final selected = await showModalBottomSheet<ThemeMode>(
      context: context,
      showDragHandle: true,
      builder: (context) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Choose Appearance',
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                ),

                const SizedBox(height: 15),

                _themeOption(
                  context,
                  'Light Mode',
                  Icons.light_mode_outlined,
                  ThemeMode.light,
                ),

                _themeOption(
                  context,
                  'Dark Mode',
                  Icons.dark_mode_outlined,
                  ThemeMode.dark,
                ),

                _themeOption(
                  context,
                  'System Default',
                  Icons.settings_suggest_outlined,
                  ThemeMode.system,
                ),
              ],
            ),
          ),
        );
      },
    );

    if (selected != null) {
      await widget.onThemeChanged(selected);
    }
  }

  Widget _themeOption(
    BuildContext context,
    String title,
    IconData icon,
    ThemeMode mode,
  ) {
    return ListTile(
      leading: const Icon(Icons.palette_outlined, color: primaryBlue),
      title: Text(title),
      trailing: widget.themeMode == mode
          ? const Icon(Icons.check_circle, color: primaryBlue)
          : null,
      onTap: () => Navigator.pop(context, mode),
    );
  }

  Future<void> _selectLanguage() async {
    final selected = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (context) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Padding(
                padding: EdgeInsets.all(20),
                child: Text(
                  'Choose Language',
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                ),
              ),

              RadioListTile<String>(
                value: 'en',
                groupValue: _language,
                title: const Text('English'),
                onChanged: (value) {
                  Navigator.pop(context, value);
                },
              ),

              RadioListTile<String>(
                value: 'bn',
                groupValue: _language,
                title: const Text('বাংলা'),
                onChanged: (value) {
                  Navigator.pop(context, value);
                },
              ),

              const SizedBox(height: 10),
            ],
          ),
        );
      },
    );

    if (selected != null) {
      await _changeLanguage(selected);
    }
  }

  void _openPage(Widget page) {
    Navigator.push(context, MaterialPageRoute(builder: (_) => page));
  }

  void _openDeleteAccountScreen() {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const DeleteAccountScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    if (_loading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Settings',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        centerTitle: true,
      ),

      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _sectionTitle('PREFERENCES'),

          _settingsTile(
            icon: Icons.palette_outlined,
            title: 'Appearance',
            subtitle: _themeName,
            onTap: _selectTheme,
          ),

          _settingsTile(
            icon: Icons.language,
            title: 'Language',
            subtitle: _language == 'en' ? 'English' : 'বাংলা',
            onTap: _selectLanguage,
          ),

          const SizedBox(height: 20),

          _sectionTitle('LEGAL'),

          // Privacy Policy
          _settingsTile(
            icon: Icons.privacy_tip_outlined,
            title: 'Privacy Policy',
            subtitle: 'How we protect your information',
            onTap: () {
              _openPage(const PrivacyPolicyScreen());
            },
          ),

          // Terms & Conditions
          _settingsTile(
            icon: Icons.description_outlined,
            title: 'Terms & Conditions',
            subtitle: 'Rules for using MediRide',
            onTap: () {
              _openPage(const TermsConditionsScreen());
            },
          ),

          const SizedBox(height: 20),

          _sectionTitle('ACCOUNT SECURITY'),

          // Change Password
          _settingsTile(
            icon: Icons.lock_outline,
            title: 'Change Password',
            subtitle: 'Update your account password',
            onTap: () {
              _openPage(const ChangePasswordScreen());
            },
          ),

          const SizedBox(height: 20),

          _sectionTitle('DANGER ZONE'),

          Card(
            color: isDark
                ? Colors.red.withValues(alpha: 0.10)
                : Colors.red.withValues(alpha: 0.05),
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
              side: BorderSide(color: Colors.red.withValues(alpha: 0.3)),
            ),
            child: ListTile(
              leading: const Icon(
                Icons.delete_forever_outlined,
                color: Colors.red,
              ),

              title: const Text(
                'Delete Account',
                style: TextStyle(
                  color: Colors.red,
                  fontWeight: FontWeight.w600,
                ),
              ),

              subtitle: const Text('Permanently remove your account'),

              onTap: _openDeleteAccountScreen,
            ),
          ),

          const SizedBox(height: 25),

          Center(
            child: Text(
              'MediRide',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: primaryBlue,
              ),
            ),
          ),

          const SizedBox(height: 5),

          Center(
            child: Text(
              'Your Emergency, Our Priority',
              style: TextStyle(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
                fontSize: 12,
              ),
            ),
          ),

          const SizedBox(height: 20),
        ],
      ),
    );
  }

  Widget _sectionTitle(String title) {
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 10, top: 5),
      child: Text(
        title,
        style: const TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.bold,
          color: primaryBlue,
          letterSpacing: 1.1,
        ),
      ),
    );
  }

  Widget _settingsTile({
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return Card(
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),

        leading: Container(
          height: 42,
          width: 42,
          decoration: BoxDecoration(
            color: primaryBlue.withValues(alpha: 0.10),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(icon, color: primaryBlue),
        ),

        title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),

        subtitle: Text(subtitle),

        trailing: const Icon(Icons.chevron_right),

        onTap: onTap,
      ),
    );
  }
}
