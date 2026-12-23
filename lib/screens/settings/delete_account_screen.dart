import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class DeleteAccountScreen extends StatefulWidget {
  const DeleteAccountScreen({super.key});

  @override
  State<DeleteAccountScreen> createState() => _DeleteAccountScreenState();
}

class _DeleteAccountScreenState extends State<DeleteAccountScreen> {
  bool _isConfirmed = false;
  bool _isDeleting = false;

  final TextEditingController _passwordController = TextEditingController();

  bool _obscurePassword = true;

  @override
  void dispose() {
    _passwordController.dispose();
    super.dispose();
  }

  final Color primaryColor = const Color(0xFF2563EB);

  Future<void> _verifyPassword() async {
    final supabase = Supabase.instance.client;
    final user = supabase.auth.currentUser;

    if (user == null || user.email == null) {
      _showMessage('Please login again.');
      return;
    }

    final password = _passwordController.text.trim();

    if (password.isEmpty) {
      _showMessage('Please enter your current password.');
      return;
    }

    try {
      final result = await supabase.auth.signInWithPassword(
        email: user.email!,
        password: password,
      );

      if (result.user == null || result.user!.id != user.id) {
        _showMessage('Password verification failed.');
        return;
      }

      // Password verified.
      await _deleteAccount();
    } on AuthException {
      _showMessage('Incorrect password. Please try again.');
    } catch (e) {
      _showMessage('Password verification failed.');
    }
  }

  Future<void> _deleteAccount() async {
    if (!_isConfirmed || _isDeleting) return;

    final supabase = Supabase.instance.client;

    final user = supabase.auth.currentUser;

    if (user == null) {
      _showMessage('Please login again to continue.');
      return;
    }

    setState(() {
      _isDeleting = true;
    });

    try {
      // Call Supabase Edge Function.
      final response = await supabase.functions.invoke(
        'delete-account',
        method: HttpMethod.post,
      );

      final data = response.data;

      if (response.status != 200 || data is! Map || data['success'] != true) {
        throw Exception(
          data is Map
              ? data['error'] ?? 'Account deletion failed.'
              : 'Account deletion failed.',
        );
      }

      // Account deleted successfully.
      // Now clear the local session.
      await supabase.auth.signOut();

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Your account has been deleted successfully.'),
          backgroundColor: Colors.green,
        ),
      );

      // Return to the first route.
      // AuthGate will detect the signed-out session.
      Navigator.of(context).popUntil((route) => route.isFirst);
    } on FunctionException catch (e) {
      if (!mounted) return;

      _showMessage(
        'Server Error: ${e.details ?? e.reasonPhrase ?? 'Unable to delete account.'}',
      );
    } catch (e) {
      if (!mounted) return;

      _showMessage('Unable to delete account. Please try again.');
    } finally {
      if (mounted) {
        setState(() {
          _isDeleting = false;
        });
      }
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), backgroundColor: Colors.redAccent),
    );
  }

  Future<void> _showConfirmationDialog() async {
    if (!_isConfirmed || _isDeleting) return;

    final confirm = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text(
            'Delete Account?',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
          content: const Text(
            'Are you absolutely sure? Your account will be permanently deleted. This action cannot be undone.',
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.pop(dialogContext, false);
              },
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: () {
                Navigator.pop(dialogContext, true);
              },
              child: const Text(
                'Delete Permanently',
                style: TextStyle(
                  color: Colors.red,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        );
      },
    );

    if (confirm == true && mounted) {
      await _verifyPassword();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Delete Account',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        backgroundColor: primaryColor,
        foregroundColor: Colors.white,
        elevation: 0,
      ),

      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 20),

              // Warning Icon
              Center(
                child: Container(
                  height: 110,
                  width: 110,
                  decoration: BoxDecoration(
                    color: Colors.red.withValues(alpha: 0.10),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.delete_forever_outlined,
                    color: Colors.red,
                    size: 65,
                  ),
                ),
              ),

              const SizedBox(height: 25),

              const Center(
                child: Text(
                  'Delete Your Account?',
                  style: TextStyle(fontSize: 23, fontWeight: FontWeight.bold),
                  textAlign: TextAlign.center,
                ),
              ),

              const SizedBox(height: 12),

              const Text(
                'We are sorry to see you go. Before deleting your MediRide account, please read the information below.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 14, color: Colors.grey, height: 1.5),
              ),

              const SizedBox(height: 30),

              // Warning Card
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.red.withValues(alpha: 0.06),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: Colors.red.withValues(alpha: 0.25)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: const [
                    Row(
                      children: [
                        Icon(Icons.warning_amber_rounded, color: Colors.red),
                        SizedBox(width: 10),
                        Text(
                          'Important Warning',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 16,
                            color: Colors.red,
                          ),
                        ),
                      ],
                    ),

                    SizedBox(height: 14),

                    Text(
                      'Deleting your account will:',
                      style: TextStyle(fontWeight: FontWeight.w600),
                    ),

                    SizedBox(height: 10),

                    _WarningItem(
                      text: 'Permanently delete your login account.',
                    ),

                    _WarningItem(
                      text: 'Remove access to your MediRide account.',
                    ),

                    _WarningItem(
                      text:
                          'You may lose access to your personal information and services.',
                    ),

                    _WarningItem(text: 'This action cannot be undone.'),
                  ],
                ),
              ),

              const SizedBox(height: 25),

              TextField(
                controller: _passwordController,
                obscureText: _obscurePassword,
                enabled: !_isDeleting,
                decoration: InputDecoration(
                  labelText: 'Current Password',
                  hintText: 'Enter your account password',
                  prefixIcon: const Icon(Icons.lock_outline),
                  suffixIcon: IconButton(
                    icon: Icon(
                      _obscurePassword
                          ? Icons.visibility_off
                          : Icons.visibility,
                    ),
                    onPressed: () {
                      setState(() {
                        _obscurePassword = !_obscurePassword;
                      });
                    },
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),

              const SizedBox(height: 20),

              // Confirmation Checkbox
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.grey.withValues(alpha: 0.4)),
                ),
                child: CheckboxListTile(
                  value: _isConfirmed,
                  activeColor: primaryColor,
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  title: const Text(
                    'I understand that deleting my account is permanent and cannot be undone.',
                    style: TextStyle(fontSize: 14),
                  ),
                  onChanged: _isDeleting
                      ? null
                      : (value) {
                          setState(() {
                            _isConfirmed = value ?? false;
                          });
                        },
                ),
              ),

              const SizedBox(height: 25),

              // Delete Button
              SizedBox(
                width: double.infinity,
                height: 52,
                child: ElevatedButton(
                  onPressed: _isConfirmed && !_isDeleting
                      ? _showConfirmationDialog
                      : null,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.red,
                    foregroundColor: Colors.white,
                    disabledBackgroundColor: Colors.grey.shade300,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: _isDeleting
                      ? const SizedBox(
                          height: 24,
                          width: 24,
                          child: CircularProgressIndicator(
                            color: Colors.white,
                            strokeWidth: 2.5,
                          ),
                        )
                      : const Text(
                          'Delete My Account Permanently',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                ),
              ),

              const SizedBox(height: 15),

              // Cancel Button
              SizedBox(
                width: double.infinity,
                height: 50,
                child: OutlinedButton(
                  onPressed: _isDeleting
                      ? null
                      : () {
                          Navigator.pop(context);
                        },
                  style: OutlinedButton.styleFrom(
                    foregroundColor: primaryColor,
                    side: BorderSide(color: primaryColor),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: const Text(
                    'Cancel',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
              ),

              const SizedBox(height: 20),
            ],
          ),
        ),
      ),
    );
  }
}

// Warning List Item
class _WarningItem extends StatelessWidget {
  final String text;

  const _WarningItem({required this.text});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 9),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.close, color: Colors.red, size: 18),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(fontSize: 13, height: 1.4),
            ),
          ),
        ],
      ),
    );
  }
}
