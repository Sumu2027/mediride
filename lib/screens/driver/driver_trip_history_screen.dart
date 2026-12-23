import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class DriverTripHistoryScreen extends StatefulWidget {
  const DriverTripHistoryScreen({super.key});

  @override
  State<DriverTripHistoryScreen> createState() =>
      _DriverTripHistoryScreenState();
}

class _DriverTripHistoryScreenState extends State<DriverTripHistoryScreen> {
  static const navy = Color(0xFF102A52);
  static const blue = Color(0xFF2563EB);
  final _db = Supabase.instance.client;
  Stream<List<Map<String, dynamic>>>? _historyStream;

  @override
  void initState() {
    super.initState();
    final driverId = _db.auth.currentUser?.id;
    if (driverId != null) {
      _historyStream = _db
          .from('bookings')
          .stream(primaryKey: ['id']).eq('driver_id', driverId);
    }
  }

  String _date(dynamic raw) {
    final date = DateTime.tryParse(raw?.toString() ?? '');
    if (date == null) return 'Date unavailable';
    final local = date.toLocal();
    String two(int value) => value.toString().padLeft(2, '0');
    return '${two(local.day)}/${two(local.month)}/${local.year}  '
        '${two(local.hour)}:${two(local.minute)}';
  }

  Color _statusColor(String status) {
    switch (status) {
      case 'completed':
        return const Color(0xFF059669);
      case 'rejected':
        return const Color(0xFFDC2626);
      case 'cancelled':
        return const Color(0xFFB45309);
      default:
        return const Color(0xFFB45309);
    }
  }

  Widget _counterCard(String label, int count, Color color, IconData icon) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE5EAF3)),
      ),
      child: Column(
        children: [
          Icon(icon, color: color, size: 24),
          const SizedBox(height: 8),
          Text('$count',
              style: TextStyle(
                  fontSize: 24, fontWeight: FontWeight.w800, color: color)),
          const SizedBox(height: 5),
          Text(label,
              textAlign: TextAlign.center,
              style: const TextStyle(
                  color: navy, fontSize: 11, fontWeight: FontWeight.w700)),
        ],
      ),
    );
  }

  Widget _tripCard(Map<String, dynamic> booking) {
    final status = booking['status']?.toString() ?? 'unknown';
    final emergency = booking['is_emergency'] == true ||
        booking['booking_type']?.toString().toLowerCase() == 'emergency';
    final statusColor = _statusColor(status);
    final id = booking['id']?.toString() ?? '—';
    final patient = booking['patient_name']?.toString() ?? 'Patient';
    final pickup = booking['pickup_address']?.toString() ?? 'Not provided';
    final destination =
        booking['destination_address']?.toString() ?? 'Not provided';
    final fare = booking['fare']?.toString() ?? '—';

    return Card(
      margin: const EdgeInsets.only(bottom: 14),
      color: Colors.white,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: Color(0xFFE5EAF3)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text('Booking #$id',
                      style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: navy)),
                ),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: statusColor.withAlpha(22),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(status.replaceAll('_', ' ').toUpperCase(),
                      style: TextStyle(
                          color: statusColor,
                          fontSize: 11,
                          fontWeight: FontWeight.bold)),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(_date(booking['created_at']),
                style: const TextStyle(color: Colors.blueGrey, fontSize: 12)),
            const SizedBox(height: 10),
            if (emergency)
              const Padding(
                padding: EdgeInsets.only(bottom: 8),
                child: Text('🚨 EMERGENCY SOS',
                    style: TextStyle(
                        color: Color(0xFFDC2626), fontWeight: FontWeight.bold)),
              ),
            Text('Patient: $patient'),
            const SizedBox(height: 7),
            Text('Pickup: $pickup'),
            const SizedBox(height: 7),
            Text('Destination: $destination'),
            const SizedBox(height: 7),
            Text('Fare: ৳$fare',
                style:
                    const TextStyle(color: blue, fontWeight: FontWeight.bold)),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF3F6FC),
      appBar: AppBar(
        backgroundColor: Colors.white,
        foregroundColor: navy,
        title: const Text('My Trip History',
            style: TextStyle(fontWeight: FontWeight.bold)),
      ),
      body: _historyStream == null
          ? const Center(child: Text('Please sign in as a driver.'))
          : StreamBuilder<List<Map<String, dynamic>>>(
              stream: _historyStream,
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text('Could not load history: ${snapshot.error}',
                          textAlign: TextAlign.center),
                    ),
                  );
                }
                if (!snapshot.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }

                // Count all bookings for this signed-in driver, not only
                // finished requests shown in the history list.
                final bookings = snapshot.data!;
                final totalBookings = bookings.length;
                final completed =
                    bookings.where((b) => b['status'] == 'completed').length;
                final rejected =
                    bookings.where((b) => b['status'] == 'rejected').length;

                final history = bookings
                    .where((b) => ['completed', 'rejected', 'cancelled']
                        .contains(b['status']?.toString()))
                    .toList()
                  ..sort((a, b) => (b['created_at']?.toString() ?? '')
                      .compareTo(a['created_at']?.toString() ?? ''));

                return Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 750),
                    child: ListView(
                      padding: const EdgeInsets.all(16),
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: _counterCard(
                                  'Total Bookings',
                                  totalBookings,
                                  blue,
                                  Icons.receipt_long_outlined),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: _counterCard(
                                  'Completed Trips',
                                  completed,
                                  const Color(0xFF059669),
                                  Icons.check_circle_outline),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: _counterCard(
                                  'Rejected',
                                  rejected,
                                  const Color(0xFFDC2626),
                                  Icons.cancel_outlined),
                            ),
                          ],
                        ),
                        const SizedBox(height: 20),
                        Text('${history.length} past requests',
                            style: const TextStyle(
                                color: navy, fontWeight: FontWeight.bold)),
                        const SizedBox(height: 16),
                        if (history.isEmpty)
                          const Padding(
                            padding: EdgeInsets.symmetric(vertical: 30),
                            child: Text(
                              'No completed, rejected or cancelled trips yet.',
                              textAlign: TextAlign.center,
                            ),
                          )
                        else
                          ...history.map(_tripCard),
                      ],
                    ),
                  ),
                );
              },
            ),
    );
  }
}
