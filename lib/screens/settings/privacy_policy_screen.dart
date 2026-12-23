
import 'package:flutter/material.dart';

class PrivacyPolicyScreen extends StatelessWidget {
  const PrivacyPolicyScreen({super.key});

  static const Color primaryBlue = Color(0xFF2563EB);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Privacy Policy'),
        centerTitle: true,
      ),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: const [
          Text(
            'Privacy Policy',
            style: TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.bold,
            ),
          ),

          SizedBox(height: 10),

          Text(
            'MediRide',
            style: TextStyle(
              color: primaryBlue,
              fontWeight: FontWeight.bold,
            ),
          ),

          SizedBox(height: 20),

          _PolicySection(
            heading: 'Information We Collect',
            body:
                'MediRide may collect your name, email, phone number, '
                'pickup location and booking information to provide '
                'ambulance services.',
          ),

          _PolicySection(
            heading: 'Location Information',
            body:
                'Your location may be used to help arrange ambulance '
                'pickup and booking services.',
          ),

          _PolicySection(
            heading: 'Data Storage',
            body:
                'Account and booking information is stored using '
                'our configured Supabase services.',
          ),

          _PolicySection(
            heading: 'Data Security',
            body:
                'We use appropriate security measures to protect '
                'user information. No online system can guarantee '
                'absolute security.',
          ),

          _PolicySection(
            heading: 'Contact',
            body:
                'For privacy questions, contact the MediRide '
                'support team through the official support channel.',
          ),

          SizedBox(height: 20),
        ],
      ),
    );
  }
}

class _PolicySection extends StatelessWidget {
  final String heading;
  final String body;

  const _PolicySection({
    required this.heading,
    required this.body,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            heading,
            style: const TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            body,
            style: const TextStyle(
              fontSize: 14,
              height: 1.6,
            ),
          ),
        ],
      ),
    );
  }
}
