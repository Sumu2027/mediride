import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class EmergencyContactsScreen extends StatefulWidget {
  const EmergencyContactsScreen({super.key});

  @override
  State<EmergencyContactsScreen> createState() =>
      _EmergencyContactsScreenState();
}

class _EmergencyContactsScreenState extends State<EmergencyContactsScreen> {
  final supabase = Supabase.instance.client;

  List<Map<String, dynamic>> contacts = [];

  bool isLoading = true;

  final Color primaryBlue = const Color(0xFF2563EB);
  final Color navyBlue = const Color(0xFF172554);

  @override
  void initState() {
    super.initState();
    fetchContacts();
  }

  // ================= FETCH CONTACTS =================

  Future<void> fetchContacts() async {
    try {
      final user = supabase.auth.currentUser;

      if (user == null) return;

      final response = await supabase
          .from('emergency_contacts')
          .select()
          .eq('user_id', user.id)
          .order('created_at', ascending: true);

      if (!mounted) return;

      setState(() {
        contacts = List<Map<String, dynamic>>.from(response);
        isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;

      setState(() {
        isLoading = false;
      });

      showMessage('Failed to load contacts: $e');
    }
  }

  // ================= ADD CONTACT =================

  Future<void> addContact(
    BuildContext dialogContext,
    String name,
    String relationship,
    String phone,
  ) async {
    try {
      final user = supabase.auth.currentUser;

      if (user == null) {
        showMessage('Please login first.');
        return;
      }

      await supabase.from('emergency_contacts').insert({
        'user_id': user.id,
        'contact_name': name,
        'relationship': relationship,
        'phone': phone,
      });

      if (!mounted) return;

      Navigator.pop(dialogContext);
      showMessage('Emergency contact added successfully!');

      await fetchContacts();
    } catch (e) {
      showMessage('Failed to add contact: $e');
    }
  }

  // ================= UPDATE CONTACT =================

  Future<void> updateContact(
    BuildContext dialogContext,
    String id,
    String name,
    String relationship,
    String phone,
  ) async {
    try {
      await supabase
          .from('emergency_contacts')
          .update({
            'contact_name': name,
            'relationship': relationship,
            'phone': phone,
          })
          .eq('id', id)
          .eq('user_id', supabase.auth.currentUser!.id);

      if (!mounted) return;

      Navigator.pop(dialogContext);
      showMessage('Contact updated successfully!');

      await fetchContacts();
    } catch (e) {
      showMessage('Failed to update contact: $e');
    }
  }

  // ================= DELETE CONTACT =================

  Future<void> deleteContact(String id) async {
    try {
      await supabase
          .from('emergency_contacts')
          .delete()
          .eq('id', id)
          .eq('user_id', supabase.auth.currentUser!.id);

      if (!mounted) return;

      showMessage('Contact deleted successfully!');

      await fetchContacts();
    } catch (e) {
      showMessage('Failed to delete contact: $e');
    }
  }

  // ================= SNACKBAR =================

  void showMessage(String message) {
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
    );
  }

  // ================= ADD / EDIT DIALOG =================

  void showContactDialog({Map<String, dynamic>? contact}) {
    final bool isEditing = contact != null;

    final nameController = TextEditingController(
      text: contact?['contact_name'] ?? '',
    );

    final relationshipController = TextEditingController(
      text: contact?['relationship'] ?? '',
    );

    final phoneController = TextEditingController(
      text: contact?['phone'] ?? '',
    );

    final formKey = GlobalKey<FormState>();

    showDialog(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          title: Text(
            isEditing ? 'Edit Emergency Contact' : 'Add Emergency Contact',
            style: TextStyle(
              color: navyBlue,
              fontWeight: FontWeight.bold,
              fontSize: 18,
            ),
          ),
          content: SingleChildScrollView(
            child: Form(
              key: formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Contact Name
                  TextFormField(
                    controller: nameController,
                    textCapitalization: TextCapitalization.words,
                    decoration: InputDecoration(
                      labelText: 'Contact Name',
                      prefixIcon: const Icon(Icons.person_outline),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    validator: (value) {
                      if (value == null || value.trim().isEmpty) {
                        return 'Enter contact name';
                      }
                      return null;
                    },
                  ),

                  const SizedBox(height: 15),

                  // Relationship
                  TextFormField(
                    controller: relationshipController,
                    textCapitalization: TextCapitalization.words,
                    decoration: InputDecoration(
                      labelText: 'Relationship',
                      hintText: 'Example: Father, Mother, Brother',
                      prefixIcon: const Icon(Icons.people_outline),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    validator: (value) {
                      if (value == null || value.trim().isEmpty) {
                        return 'Enter relationship';
                      }
                      return null;
                    },
                  ),

                  const SizedBox(height: 15),

                  // Phone Number
                  TextFormField(
                    controller: phoneController,
                    keyboardType: TextInputType.phone,
                    decoration: InputDecoration(
                      labelText: 'Phone Number',
                      hintText: '01XXXXXXXXX',
                      prefixIcon: const Icon(Icons.phone_outlined),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    validator: (value) {
                      if (value == null || value.trim().isEmpty) {
                        return 'Enter phone number';
                      }

                      if (value.trim().length < 7) {
                        return 'Enter a valid phone number';
                      }

                      return null;
                    },
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.pop(dialogContext);
              },
              child: const Text('Cancel'),
            ),

            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: primaryBlue,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              onPressed: () {
                if (formKey.currentState!.validate()) {
                  final name = nameController.text.trim();
                  final relationship = relationshipController.text.trim();
                  final phone = phoneController.text.trim();

                  if (isEditing) {
                    updateContact(
                      dialogContext,
                      contact['id'].toString(),
                      name,
                      relationship,
                      phone,
                    );
                  } else {
                    addContact(dialogContext, name, relationship, phone);
                  }
                }
              },
              child: Text(isEditing ? 'Update' : 'Add Contact'),
            ),
          ],
        );
      },
    ).then((_) {
      nameController.dispose();
      relationshipController.dispose();
      phoneController.dispose();
    });
  }

  // ================= DELETE CONFIRMATION =================

  void confirmDelete(String id, String name) {
    showDialog(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Delete Contact?'),
          content: Text('Are you sure you want to delete $name?'),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.pop(dialogContext);
              },
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.red,
                foregroundColor: Colors.white,
              ),
              onPressed: () {
                Navigator.pop(dialogContext);
                deleteContact(id);
              },
              child: const Text('Delete'),
            ),
          ],
        );
      },
    );
  }

  // ================= CONTACT CARD =================

  Widget contactCard(Map<String, dynamic> contact) {
    final name = contact['contact_name'].toString();
    final relationship = contact['relationship'].toString();
    final phone = contact['phone'].toString();
    final id = contact['id'].toString();

    return Card(
      elevation: 2,
      margin: const EdgeInsets.only(bottom: 14),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(15),
        child: Row(
          children: [
            // Contact Icon
            CircleAvatar(
              radius: 25,
              backgroundColor: primaryBlue.withOpacity(0.12),
              child: Icon(Icons.person, color: primaryBlue, size: 28),
            ),

            const SizedBox(width: 13),

            // Contact Information
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: navyBlue,
                    ),
                  ),

                  const SizedBox(height: 4),

                  Text(
                    relationship,
                    style: const TextStyle(color: Colors.grey, fontSize: 13),
                  ),

                  const SizedBox(height: 5),

                  Row(
                    children: [
                      Icon(Icons.phone, size: 14, color: primaryBlue),
                      const SizedBox(width: 5),
                      Flexible(
                        child: Text(
                          phone,
                          style: const TextStyle(fontSize: 13),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),

            // Edit and Delete
            PopupMenuButton<String>(
              onSelected: (value) {
                if (value == 'edit') {
                  showContactDialog(contact: contact);
                } else if (value == 'delete') {
                  confirmDelete(id, name);
                }
              },
              itemBuilder: (context) => [
                const PopupMenuItem(
                  value: 'edit',
                  child: Row(
                    children: [
                      Icon(Icons.edit, color: Colors.blue),
                      SizedBox(width: 10),
                      Text('Edit'),
                    ],
                  ),
                ),
                const PopupMenuItem(
                  value: 'delete',
                  child: Row(
                    children: [
                      Icon(Icons.delete, color: Colors.red),
                      SizedBox(width: 10),
                      Text('Delete'),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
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
          'Emergency Contacts',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
      ),

      body: isLoading
          ? Center(child: CircularProgressIndicator(color: primaryBlue))
          : RefreshIndicator(
              onRefresh: fetchContacts,
              color: primaryBlue,
              child: contacts.isEmpty
                  ? ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      children: [
                        const SizedBox(height: 100),

                        Icon(
                          Icons.contact_phone_outlined,
                          size: 85,
                          color: Colors.grey.shade400,
                        ),

                        const SizedBox(height: 20),

                        const Center(
                          child: Text(
                            'No Emergency Contacts Yet',
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),

                        const SizedBox(height: 8),

                        const Center(
                          child: Text(
                            'Add your family members or trusted contacts.',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: Colors.grey),
                          ),
                        ),

                        const SizedBox(height: 20),
                      ],
                    )
                  : ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.all(18),
                      children: [
                        Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: primaryBlue.withOpacity(0.08),
                            borderRadius: BorderRadius.circular(15),
                          ),
                          child: const Row(
                            children: [
                              Icon(
                                Icons.health_and_safety,
                                color: Color(0xFF2563EB),
                                size: 30,
                              ),
                              SizedBox(width: 12),
                              Expanded(
                                child: Text(
                                  'Keep your emergency contacts ready. '
                                  'You can manage your trusted contacts here.',
                                  style: TextStyle(fontSize: 13),
                                ),
                              ),
                            ],
                          ),
                        ),

                        const SizedBox(height: 22),

                        Text(
                          'My Contacts (${contacts.length})',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: navyBlue,
                          ),
                        ),

                        const SizedBox(height: 14),

                        ...contacts.map(contactCard),
                      ],
                    ),
            ),

      // Add Contact Button
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () {
          showContactDialog();
        },
        backgroundColor: primaryBlue,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add),
        label: const Text(
          'Add Contact',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
      ),
    );
  }
}
