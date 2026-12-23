import 'package:flutter/material.dart';

/// Informational services tab. All bookings remain on the Home tab.
class ServicesScreen extends StatelessWidget {
  const ServicesScreen({super.key});

  static const _navy = Color(0xFF0F2F5F);
  static const _blue = Color(0xFF2563EB);
  static const _bg = Color(0xFFF5F7FB);

  static const _types = [
    ('Basic', '৳500 + ৳40/km', 'Oxygen, Stretcher', Color(0xFF2563EB)),
    (
      'CCU',
      '৳1,000 + ৳70/km',
      'Oxygen, Cardiac Monitor, Emergency Equipment',
      Color(0xFFDC5A42)
    ),
    (
      'ICU',
      '৳1,500 + ৳100/km',
      'Ventilator, Cardiac Monitor, Medical Support',
      Color(0xFF7C3AED)
    ),
  ];

  Widget _section(
      IconData icon, String title, String subtitle, Widget content) {
    return Card(
      margin: const EdgeInsets.only(bottom: 14),
      color: Colors.white,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: const BorderSide(color: Color(0xFFE5EAF2)),
      ),
      child: ExpansionTile(
        leading: Icon(icon, color: _blue),
        title: Text(title,
            style: const TextStyle(color: _navy, fontWeight: FontWeight.bold)),
        subtitle: Text(subtitle, style: const TextStyle(fontSize: 12)),
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 18),
        expandedCrossAxisAlignment: CrossAxisAlignment.start,
        children: [content],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: _bg,
      child: ListView(
        padding: const EdgeInsets.all(18),
        children: [
          const Text('Explore Our Services',
              style: TextStyle(
                  color: _navy, fontSize: 21, fontWeight: FontWeight.bold)),
          const SizedBox(height: 6),
          const Text(
              'Learn about ambulance facilities before choosing a ride on Home.',
              style: TextStyle(color: Colors.blueGrey, fontSize: 13)),
          const SizedBox(height: 20),
          _section(
            Icons.medical_services_outlined,
            'Ambulance Facilities',
            'Basic, CCU and ICU equipment',
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: _types
                  .map((item) => Padding(
                        padding: const EdgeInsets.only(bottom: 14),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(Icons.check_circle_outline,
                                color: item.$4, size: 20),
                            const SizedBox(width: 10),
                            Expanded(
                                child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('${item.$1} Ambulance',
                                    style: const TextStyle(
                                        fontWeight: FontWeight.bold,
                                        color: _navy)),
                                const SizedBox(height: 3),
                                Text(item.$3),
                              ],
                            )),
                          ],
                        ),
                      ))
                  .toList(),
            ),
          ),
          _section(
            Icons.compare_arrows_rounded,
            'Compare Ambulances',
            'Compare facilities and estimated fares',
            Column(
              children: [
                ..._types.map((item) => Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Row(
                        children: [
                          Expanded(
                              flex: 2,
                              child: Text(item.$1,
                                  style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                      color: _navy))),
                          Expanded(
                              flex: 4,
                              child: Text(item.$2,
                                  textAlign: TextAlign.end,
                                  style: TextStyle(color: item.$4))),
                        ],
                      ),
                    )),
                const Divider(),
                const Text(
                    'Rates are illustrative. Confirm actual fare, availability and equipment with the provider.',
                    style: TextStyle(fontSize: 12, color: Colors.blueGrey)),
              ],
            ),
          ),
          _section(
            Icons.info_outline_rounded,
            'Service Information',
            'How to book and choose an ambulance',
            const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                    '• Basic: general patient transport with basic equipment.'),
                SizedBox(height: 9),
                Text(
                    '• CCU: transport where cardiac monitoring may be required.'),
                SizedBox(height: 9),
                Text(
                    '• ICU: transport where advanced monitoring or ventilation may be needed.'),
                SizedBox(height: 12),
                Text(
                    'To book: open Home → choose Basic / CCU / ICU → select an available ambulance → enter patient and destination details → confirm.'),
                SizedBox(height: 12),
                Text(
                    'In a medical emergency, seek immediate professional emergency assistance. Equipment and staffing must be verified before travel.',
                    style: TextStyle(color: Colors.blueGrey, fontSize: 12)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
