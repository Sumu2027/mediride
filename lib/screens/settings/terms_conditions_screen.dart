
import 'package:flutter/material.dart';

class TermsConditionsScreen extends StatelessWidget {
  const TermsConditionsScreen({super.key});

  static const Color primaryBlue = Color(0xFF2563EB);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Terms & Conditions'),
        centerTitle: true,
      ),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: const [
          Text(
            'Terms & Conditions',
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

          _TermsSection(
            heading: 'Acceptance of Terms',
            body:
                'By using MediRide, you agree to follow these '
                'terms and applicable laws.',
          ),

          _TermsSection(
            heading: 'Booking Services',
            body:
                'Users must provide accurate pickup, destination '
                'and contact information.',
          ),

          _TermsSection(
            heading: 'Booking Cancellation',
            body:
                'Booking cancellation is subject to the applicable '
                'cancellation rules and booking status.',
          ),

          _TermsSection(
            heading: 'Emergency Services',
            body:
                'MediRide is a booking platform and does not replace '
                'emergency medical advice or direct emergency '
                'response services.',
          ),

          _TermsSection(
            heading: 'Account Responsibility',
            body:
                'Users are responsible for keeping their account '
                'credentials secure.',
          ),

          SizedBox(height: 20),
        ],
      ),
    );
  }
}

class _TermsSection extends StatelessWidget {
  final String heading;
  final String body;

  const _TermsSection({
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
