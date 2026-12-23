
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'live_tracking_screen.dart';
import 'quick_message_screen.dart';
import 'driver_rating_screen.dart';

class ActivityScreen extends StatefulWidget {
  final VoidCallback? onBookAmbulance;

  const ActivityScreen({
    super.key,
    this.onBookAmbulance,
  });

  @override
  State<ActivityScreen> createState() => _ActivityScreenState();
}

class _ActivityScreenState extends State<ActivityScreen> {
  static const blue = Color(0xFF2563EB);
  static const navy = Color(0xFF0F2F5F);

  late Stream<List<Map<String, dynamic>>> _bookings;

  final supabase = Supabase.instance.client;

  @override
  void initState() {
    super.initState();
    _connect();
  }

  void _connect() {
    final uid = supabase.auth.currentUser?.id;

    _bookings = uid == null
        ? Stream.value(<Map<String, dynamic>>[])
        : supabase
            .from('bookings')
            .stream(primaryKey: ['id'])
            .eq('user_id', uid)
            .order('created_at', ascending: false);
  }

  String _status(Map<String, dynamic> booking) =>
      (booking['status'] ?? 'pending').toString().toLowerCase();

  bool _isHistory(String status) =>
      ['completed', 'cancelled', 'canceled', 'rejected'].contains(status);

  String _statusLabel(String status) {
    switch (status) {
      case 'pending':
        return 'Pending';
      case 'accepted':
        return 'Accepted';
      case 'arrived':
        return 'Driver Arrived';
      case 'started':
      case 'in_progress':
        return 'In Progress';
      case 'completed':
        return 'Completed';
      case 'rejected':
        return 'Rejected';
      case 'cancelled':
      case 'canceled':
        return 'Cancelled';
      default:
        return status.replaceAll('_', ' ').toUpperCase();
    }
  }

  Color _statusColor(String status) {
    switch (status) {
      case 'accepted':
      case 'completed':
        return const Color(0xFF15803D);
      case 'rejected':
      case 'cancelled':
      case 'canceled':
        return const Color(0xFFDC2626);
      case 'pending':
        return const Color(0xFFEA580C);
      default:
        return blue;
    }
  }

  String _value(dynamic value) {
    final text = value?.toString().trim() ?? '';
    return text.isEmpty ? 'Not provided' : text;
  }

  Widget _detail(IconData icon, String title, dynamic value) =>
      Padding(
        padding: const EdgeInsets.only(top: 10),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 17, color: blue),
            const SizedBox(width: 9),
            Expanded(
              child: Text(
                '$title: ${_value(value)}',
                style: const TextStyle(
                  color: navy,
                  fontSize: 12,
                  height: 1.5,
                ),
              ),
            ),
          ],
        ),
      );

  // Open Driver Rating Screen
  Future<void> _openRating(
    Map<String, dynamic> booking,
  ) async {
    final bookingId = booking['id'];
    final ambulanceId = booking['ambulance_id'];

    if (bookingId is! num || ambulanceId is! num) {
      _showMessage('Booking or ambulance information is missing.');
      return;
    }

    try {
      // Get driver information from ambulances table
      final ambulance = await supabase
          .from('ambulances')
          .select('driver_id, vehicle_number')
          .eq('id', ambulanceId)
          .maybeSingle();

      if (!mounted) return;

      if (ambulance == null || ambulance['driver_id'] == null) {
        _showMessage('Driver information is not available.');
        return;
      }

      final driverId = ambulance['driver_id'].toString();

      // Get driver name from profiles table
      final profile = await supabase
          .from('profiles')
          .select('name')
          .eq('id', driverId)
          .maybeSingle();

      if (!mounted) return;

      final driverName =
          profile?['name']?.toString() ?? 'Your Driver';

      final vehicleNumber =
          ambulance['vehicle_number']?.toString() ?? '';

      // Navigate to rating screen
      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => DriverRatingScreen(
            bookingId: bookingId.toInt(),
            driverId: driverId,
            driverName: driverName,
            vehicleNumber: vehicleNumber,
          ),
        ),
      );
    } catch (e) {
      debugPrint('Open rating error: $e');
      if (mounted) {
        _showMessage('Unable to open rating screen.');
      }
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  Widget _bookingCard(Map<String, dynamic> booking) {
    final status = _status(booking);
    final color = _statusColor(status);
    final fare = booking['fare'];
    final patient = _value(booking['patient_name']);
    final id = booking['id'];
    final ambulanceId = booking['ambulance_id'];

    final canTrack =
        ['accepted', 'arrived', 'started', 'in_progress']
                .contains(status) &&
            id is num &&
            ambulanceId is num;

    final canMessage =
        ['accepted', 'arrived', 'in_progress'].contains(status) &&
            id is num;

    // Rating is available only after trip completion
    final canRate =
        status == 'completed' &&
            id is num &&
            ambulanceId is num;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(17),
        border: Border.all(
          color: const Color(0xFFE5EAF2),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.local_shipping_rounded,
                color: blue,
                size: 27,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Booking #$id',
                      style: const TextStyle(
                        color: navy,
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      'Patient: $patient',
                      style: const TextStyle(
                        color: Colors.black54,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 9,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: color.withOpacity(0.10),
                  borderRadius: BorderRadius.circular(9),
                ),
                child: Text(
                  _statusLabel(status),
                  style: TextStyle(
                    color: color,
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),

          const Divider(height: 24),

          _detail(
            Icons.trip_origin_rounded,
            'Pickup',
            booking['pickup_address'],
          ),

          _detail(
            Icons.location_on_outlined,
            'Destination',
            booking['destination_address'],
          ),

          _detail(
            Icons.medical_information_outlined,
            'Emergency',
            booking['emergency_type'],
          ),

          _detail(
            Icons.local_shipping_outlined,
            'Ambulance ID',
            ambulanceId,
          ),

          if (fare != null)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(
                'Fare: ৳$fare',
                style: const TextStyle(
                  color: blue,
                  fontWeight: FontWeight.bold,
                  fontSize: 15,
                ),
              ),
            ),

          if (status == 'pending')
            const Padding(
              padding: EdgeInsets.only(top: 12),
              child: Text(
                'Waiting for the assigned driver to respond.',
                style: TextStyle(
                  color: Colors.black54,
                  fontSize: 12,
                ),
              ),
            ),

          if (status == 'accepted')
            const Padding(
              padding: EdgeInsets.only(top: 12),
              child: Text(
                'Your driver has accepted the booking.',
                style: TextStyle(
                  color: Color(0xFF15803D),
                  fontSize: 12,
                ),
              ),
            ),

          // Message Driver
          if (canMessage)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => QuickMessageScreen(
                        bookingId: id.toInt(),
                      ),
                    ),
                  ),
                  icon: const Icon(
                    Icons.chat_bubble_outline_rounded,
                  ),
                  label: const Text('Message Driver'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: blue,
                    padding: const EdgeInsets.symmetric(
                      vertical: 13,
                    ),
                  ),
                ),
              ),
            ),

          // Track Ambulance
          if (canTrack)
            Padding(
              padding: const EdgeInsets.only(top: 14),
              child: SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => LiveTrackingScreen(
                        bookingId: id.toInt(),
                        ambulanceId: ambulanceId.toInt(),
                      ),
                    ),
                  ),
                  icon: const Icon(
                    Icons.location_searching,
                  ),
                  label: const Text('Track Ambulance'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: blue,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(
                      vertical: 13,
                    ),
                  ),
                ),
              ),
            ),

          // Rate Your Driver - Completed Booking Only
          if (canRate)
            Padding(
              padding: const EdgeInsets.only(top: 14),
              child: SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: () => _openRating(booking),
                  icon: const Icon(
                    Icons.star_rounded,
                    color: Colors.amber,
                  ),
                  label: const Text(
                    'Rate Your Driver',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: navy,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(
                      vertical: 13,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _heading(String title, IconData icon) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Row(
          children: [
            Icon(icon, color: blue, size: 22),
            const SizedBox(width: 9),
            Text(
              title,
              style: const TextStyle(
                color: navy,
                fontSize: 17,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
      );

  Widget _empty(String message) => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(25),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(17),
          border: Border.all(
            color: const Color(0xFFE5EAF2),
          ),
        ),
        child: Column(
          children: [
            const Icon(
              Icons.receipt_long_outlined,
              color: blue,
              size: 38,
            ),
            const SizedBox(height: 10),
            Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Colors.black54,
                fontSize: 13,
              ),
            ),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) =>
      StreamBuilder<List<Map<String, dynamic>>>(
        stream: _bookings,
        builder: (context, snapshot) {
          final rows =
              snapshot.data ?? <Map<String, dynamic>>[];

          final active = rows
              .where((b) => !_isHistory(_status(b)))
              .toList();

          final history = rows
              .where((b) => _isHistory(_status(b)))
              .toList();

          return ListView(
            padding: const EdgeInsets.all(20),
            children: [
              const Text(
                'My Activity',
                style: TextStyle(
                  fontSize: 21,
                  fontWeight: FontWeight.bold,
                  color: navy,
                ),
              ),

              const SizedBox(height: 6),

              const Text(
                'Track your bookings and driver responses.',
                style: TextStyle(
                  color: Colors.black54,
                  fontSize: 13,
                ),
              ),

              const SizedBox(height: 22),

              if (snapshot.connectionState ==
                      ConnectionState.waiting &&
                  !snapshot.hasData)
                const Center(
                  child: Padding(
                    padding: EdgeInsets.all(24),
                    child: CircularProgressIndicator(),
                  ),
                )
              else if (snapshot.hasError)
                _empty(
                  'Could not load bookings: ${snapshot.error}',
                )
              else ...[
                _heading(
                  'Upcoming & Active',
                  Icons.event_available_rounded,
                ),

                if (active.isEmpty)
                  _empty('No active bookings')
                else
                  ...active.map(_bookingCard),

                const SizedBox(height: 22),

                _heading(
                  'Booking History',
                  Icons.history_rounded,
                ),

                if (history.isEmpty)
                  _empty('No booking history yet')
                else
                  ...history.map(_bookingCard),
              ],

              const SizedBox(height: 22),

              OutlinedButton.icon(
                onPressed: widget.onBookAmbulance,
                icon: const Icon(Icons.add_rounded),
                label: const Text('Book an Ambulance'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: blue,
                  padding: const EdgeInsets.symmetric(
                    vertical: 14,
                  ),
                ),
              ),
            ],
          );
        },
      );
}
