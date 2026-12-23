import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'edit_profile_screen.dart';
import 'saved_hospitals_screen.dart';
import 'emergency_contacts_screen.dart';
import 'notifications_screen.dart';
import 'notification_history_screen.dart';
import '../settings/settings_screen.dart';

class ProfileScreen extends StatefulWidget {
  final VoidCallback onLogout;

  final ThemeMode themeMode;

  final Future<void> Function(ThemeMode) onThemeChanged;

  const ProfileScreen({
    super.key,
    required this.onLogout,
    required this.themeMode,
    required this.onThemeChanged,
  });

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final supabase = Supabase.instance.client;

  static const Color primaryBlue = Color(0xFF2563EB);
  static const Color navy = Color(0xFF0F2F5F);
  static const Color lightBlue = Color(0xFFEFF6FF);

  String _name = '';
  String _email = '';
  String _phone = '';
  String? _avatarUrl;

  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadProfile();
  }

  // LOAD USER PROFILE FROM SUPABASE

  Future<void> _loadProfile() async {
    try {
      final user = supabase.auth.currentUser;

      if (user == null) {
        throw Exception('User is not logged in.');
      }

      final response = await supabase
          .from('profiles')
          .select('name, email, phone, avatar_url')
          .eq('id', user.id)
          .maybeSingle();

      if (!mounted) return;

      setState(() {
        _name = response?['name']?.toString() ?? 'MediRide User';
        _email = user.email ?? response?['email']?.toString() ?? '';
        _phone = response?['phone']?.toString() ?? '';
        _avatarUrl = response?['avatar_url']?.toString();
      });
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Unable to load profile: $e')));
      }
    } finally {
      if (mounted) {
        setState(() => _loading = false);
      }
    }
  }

  // OPEN EDIT PROFILE SCREEN

  Future<void> _openEditProfile() async {
    final result = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => const EditProfileScreen()),
    );

    if (!mounted) return;

    if (result == true) {
      await _loadProfile();
    }
  }

  // UPDATE PHONE NUMBER

  Future<void> _updatePhoneNumber() async {
    final controller = TextEditingController(text: _phone);

    await showDialog(
      context: context,
      builder: (dialogContext) {
        bool saving = false;

        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: const Text('Update Phone Number'),
              content: TextField(
                controller: controller,
                keyboardType: TextInputType.phone,
                maxLength: 15,
                decoration: const InputDecoration(
                  labelText: 'New Phone Number',
                  hintText: '01XXXXXXXXX',
                  prefixIcon: Icon(Icons.phone),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: saving ? null : () => Navigator.pop(dialogContext),
                  child: const Text('Cancel'),
                ),
                ElevatedButton(
                  onPressed: saving
                      ? null
                      : () async {
                          final phone = controller.text.trim();

                          if (!RegExp(r'^\+?[0-9]{10,15}$').hasMatch(phone)) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text(
                                  'Enter a valid phone number (10-15 digits).',
                                ),
                              ),
                            );
                            return;
                          }

                          setDialogState(() => saving = true);

                          try {
                            final user = supabase.auth.currentUser;

                            if (user == null) {
                              throw Exception('Please login first.');
                            }

                            await supabase
                                .from('profiles')
                                .update({'phone': phone})
                                .eq('id', user.id);

                            if (!mounted) return;

                            setState(() {
                              _phone = phone;
                            });

                            Navigator.pop(dialogContext);

                            ScaffoldMessenger.of(this.context).showSnackBar(
                              const SnackBar(
                                content: Text(
                                  'Phone number updated successfully!',
                                ),
                                backgroundColor: Colors.green,
                              ),
                            );
                          } catch (e) {
                            setDialogState(() => saving = false);

                            ScaffoldMessenger.of(this.context).showSnackBar(
                              SnackBar(
                                content: Text('Phone update failed: $e'),
                              ),
                            );
                          }
                        },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: primaryBlue,
                    foregroundColor: Colors.white,
                  ),
                  child: saving
                      ? const SizedBox(
                          height: 18,
                          width: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Text('Save'),
                ),
              ],
            );
          },
        );
      },
    );

    controller.dispose();
  }

  // PROFILE IMAGE

  Widget _profileImage() {
    if (_avatarUrl != null && _avatarUrl!.isNotEmpty) {
      return CircleAvatar(
        radius: 52,
        backgroundColor: lightBlue,
        backgroundImage: NetworkImage(_avatarUrl!),
        onBackgroundImageError: (_, __) {},
      );
    }

    return const CircleAvatar(
      radius: 52,
      backgroundColor: lightBlue,
      child: Icon(Icons.person, size: 58, color: primaryBlue),
    );
  }

  Widget _profileTile({
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return Card(
      elevation: 0,
      color: Colors.white,
      margin: const EdgeInsets.only(bottom: 12),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: Color(0xFFE5EAF2)),
      ),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
        leading: Container(
          height: 42,
          width: 42,
          decoration: BoxDecoration(
            color: lightBlue,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(icon, color: primaryBlue),
        ),
        title: Text(
          title,
          style: const TextStyle(fontWeight: FontWeight.w600, color: navy),
        ),
        subtitle: Text(subtitle, maxLines: 1, overflow: TextOverflow.ellipsis),
        trailing: const Icon(
          Icons.arrow_forward_ios_rounded,
          size: 16,
          color: Colors.grey,
        ),
        onTap: onTap,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF5F7FB),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: primaryBlue))
          : RefreshIndicator(
              onRefresh: _loadProfile,
              child: ListView(
                padding: const EdgeInsets.all(20),
                children: [
                  const SizedBox(height: 15),

                  // PROFILE HEADER
                  Center(
                    child: Column(
                      children: [
                        _profileImage(),

                        const SizedBox(height: 14),

                        Text(
                          _name,
                          style: const TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.bold,
                            color: navy,
                          ),
                        ),

                        const SizedBox(height: 5),

                        Text(
                          _email,
                          style: TextStyle(
                            color: Colors.grey.shade600,
                            fontSize: 13,
                          ),
                        ),

                        const SizedBox(height: 18),

                        ElevatedButton.icon(
                          onPressed: _openEditProfile,
                          icon: const Icon(Icons.edit),
                          label: const Text('Edit Profile'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: primaryBlue,
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 30),

                  const Text(
                    'Personal Information',
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.bold,
                      color: navy,
                    ),
                  ),

                  const SizedBox(height: 14),

                  _profileTile(
                    icon: Icons.person_outline,
                    title: 'Full Name',
                    subtitle: _name,
                    onTap: _openEditProfile,
                  ),

                  _profileTile(
                    icon: Icons.email_outlined,
                    title: 'Email Address',
                    subtitle: _email,
                    onTap: () {},
                  ),

                  _profileTile(
                    icon: Icons.phone_outlined,
                    title: 'Phone Number',
                    subtitle: _phone.isEmpty ? 'Add your phone number' : _phone,
                    onTap: _updatePhoneNumber,
                  ),

                  const SizedBox(height: 18),

                  const Text(
                    'Other Options',
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.bold,
                      color: navy,
                    ),
                  ),

                  const SizedBox(height: 14),

                  _profileTile(
                    icon: Icons.local_hospital_outlined,
                    title: 'Saved Hospitals',
                    subtitle: 'Your favourite hospitals',
                    onTap: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const SavedHospitalsScreen(),
                        ),
                      );
                    },
                  ),

                  _profileTile(
                    icon: Icons.contact_emergency_outlined,
                    title: 'Emergency Contacts',
                    subtitle: 'Manage emergency contacts',
                    onTap: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const EmergencyContactsScreen(),
                        ),
                      );
                    },
                  ),

                  _profileTile(
                    icon: Icons.notifications_outlined,
                    title: 'Notifications',
                    subtitle: 'Notification preferences',
                    onTap: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const NotificationsScreen(),
                        ),
                      );
                    },
                  ),

                  _profileTile(
                    icon: Icons.history,
                    title: 'Notification History',
                    subtitle: 'View your previous notifications',
                    onTap: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const NotificationHistoryScreen(),
                        ),
                      );
                    },
                  ),

                  _profileTile(
                    icon: Icons.settings_outlined,
                    title: 'App Settings',
                    subtitle: 'Manage app settings',
                    onTap: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => SettingsScreen(
                            themeMode: widget.themeMode,
                            onThemeChanged: widget.onThemeChanged,
                          ),
                        ),
                      );
                    },
                  ),

                  const SizedBox(height: 20),

                  SizedBox(
                    height: 52,
                    child: OutlinedButton.icon(
                      onPressed: widget.onLogout,
                      icon: const Icon(Icons.logout),
                      label: const Text(
                        'Logout',
                        style: TextStyle(fontWeight: FontWeight.bold),
                      ),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.red,
                        side: const BorderSide(color: Colors.red),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(13),
                        ),
                      ),
                    ),
                  ),

                  const SizedBox(height: 25),
                ],
              ),
            ),
    );
  }
}
