
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});

  @override
  State<NotificationsScreen> createState() =>
      _NotificationsScreenState();
}

class _NotificationsScreenState
    extends State<NotificationsScreen> {

  final supabase = Supabase.instance.client;

  final Color primaryBlue = const Color(0xFF2563EB);
  final Color navyBlue = const Color(0xFF172554);

  bool bookingUpdates = true;
  bool driverUpdates = true;
  bool promotional = false;

  bool isLoading = true;
  bool isSaving = false;

  @override
  void initState() {
    super.initState();
    loadPreferences();
  }

  // ================= LOAD PREFERENCES =================

  Future<void> loadPreferences() async {
    try {
      final user = supabase.auth.currentUser;

      if (user == null) {
        throw Exception('Please login first.');
      }

      final response = await supabase
          .from('notification_preferences')
          .select()
          .eq('user_id', user.id)
          .maybeSingle();

      if (response == null) {
        await supabase
            .from('notification_preferences')
            .insert({
          'user_id': user.id,
          'booking_updates': true,
          'driver_updates': true,
          'promotional': false,
        });

        bookingUpdates = true;
        driverUpdates = true;
        promotional = false;
      } else {
        bookingUpdates = response['booking_updates'] ?? true;
        driverUpdates = response['driver_updates'] ?? true;
        promotional = response['promotional'] ?? false;
      }

      if (!mounted) return;

      setState(() {
        isLoading = false;
      });

    } catch (e) {
      if (!mounted) return;

      setState(() {
        isLoading = false;
      });

      showMessage('Failed to load settings: $e');
    }
  }

  // ================= SAVE PREFERENCES =================

  Future<void> savePreferences() async {
    if (isSaving) return;

    final user = supabase.auth.currentUser;

    if (user == null) {
      showMessage('Please login first.');
      return;
    }

    setState(() {
      isSaving = true;
    });

    try {
      await supabase
          .from('notification_preferences')
          .upsert({
        'user_id': user.id,
        'booking_updates': bookingUpdates,
        'driver_updates': driverUpdates,
        'promotional': promotional,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      });

      if (!mounted) return;

      showMessage('Notification settings saved successfully!');

    } catch (e) {
      if (!mounted) return;

      showMessage('Failed to save settings: $e');

    } finally {
      if (mounted) {
        setState(() {
          isSaving = false;
        });
      }
    }
  }

  // ================= UPDATE SWITCH =================

  Future<void> updateSwitch(
    String type,
    bool value,
  ) async {
    if (isSaving) return;

    setState(() {
      if (type == 'booking') {
        bookingUpdates = value;
      } else if (type == 'driver') {
        driverUpdates = value;
      } else if (type == 'promotional') {
        promotional = value;
      }
    });

    await savePreferences();
  }

  // ================= SNACKBAR =================

  void showMessage(String message) {
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  // ================= NOTIFICATION TILE =================

  Widget notificationTile({
    required IconData icon,
    required String title,
    required String description,
    required bool value,
    required Function(bool) onChanged,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 15),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.04),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Row(
        children: [
          CircleAvatar(
            radius: 24,
            backgroundColor: primaryBlue.withOpacity(0.10),
            child: Icon(
              icon,
              color: primaryBlue,
              size: 25,
            ),
          ),

          const SizedBox(width: 14),

          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                    color: navyBlue,
                  ),
                ),

                const SizedBox(height: 5),

                Text(
                  description,
                  style: const TextStyle(
                    fontSize: 12,
                    color: Colors.grey,
                  ),
                ),
              ],
            ),
          ),

          Switch(
            value: value,
            activeThumbColor: primaryBlue,
            onChanged: isSaving ? null : onChanged,
          ),
        ],
      ),
    );
  }

  // ================= MAIN UI =================

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF5F7FB),

      appBar: AppBar(
        backgroundColor: navyBlue,
        foregroundColor: Colors.white,
        elevation: 0,
        title: const Text(
          'Notification Settings',
          style: TextStyle(
            fontWeight: FontWeight.bold,
          ),
        ),
      ),

      body: isLoading
          ? Center(
              child: CircularProgressIndicator(
                color: primaryBlue,
              ),
            )
          : ListView(
              padding: const EdgeInsets.all(20),
              children: [

                // Header
                Container(
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    color: primaryBlue.withOpacity(0.08),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.notifications_active_outlined,
                        color: primaryBlue,
                        size: 35,
                      ),

                      const SizedBox(width: 14),

                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Manage Notifications',
                              style: TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.bold,
                              ),
                            ),

                            SizedBox(height: 5),

                            Text(
                              'Choose which notifications you want to receive.',
                              style: TextStyle(
                                fontSize: 12,
                                color: Colors.grey,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 28),

                Text(
                  'Notification Preferences',
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.bold,
                    color: navyBlue,
                  ),
                ),

                const SizedBox(height: 15),

                // Booking Updates
                notificationTile(
                  icon: Icons.calendar_month_outlined,
                  title: 'Booking Updates',
                  description:
                      'Booking confirmation and completion updates.',
                  value: bookingUpdates,
                  onChanged: (value) {
                    updateSwitch('booking', value);
                  },
                ),

                // Driver Updates
                notificationTile(
                  icon: Icons.local_hospital_outlined,
                  title: 'Driver Updates',
                  description:
                      'Driver accepted and ambulance arrived.',
                  value: driverUpdates,
                  onChanged: (value) {
                    updateSwitch('driver', value);
                  },
                ),

                // Promotional Notifications
                notificationTile(
                  icon: Icons.campaign_outlined,
                  title: 'Promotional Notifications',
                  description:
                      'Offers, news and special announcements.',
                  value: promotional,
                  onChanged: (value) {
                    updateSwitch('promotional', value);
                  },
                ),

                const SizedBox(height: 15),

                if (isSaving)
                  const Center(
                    child: Padding(
                      padding: EdgeInsets.all(12),
                      child: CircularProgressIndicator(),
                    ),
                  ),

                const SizedBox(height: 10),

                const Text(
                  'Note: These settings control your notification preferences. '
                  'Push notifications require additional Firebase Cloud Messaging setup.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Colors.grey,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
    );
  }
}
