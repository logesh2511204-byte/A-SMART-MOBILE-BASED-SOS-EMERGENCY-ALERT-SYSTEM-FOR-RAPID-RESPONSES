import 'package:flutter/material.dart';
import '../models/contact_model.dart';

class ContactScreen extends StatefulWidget {
  final List<EmergencyContact> contacts;
  final VoidCallback saveContacts;

  const ContactScreen({
    super.key,
    required this.contacts,
    required this.saveContacts,
  });

  @override
  State<ContactScreen> createState() => _ContactScreenState();
}

class _ContactScreenState extends State<ContactScreen> {

  TextEditingController controller = TextEditingController();

  int maxContacts = 1000;

  void addContact() {

    // 🔹 Limit contacts
    if (widget.contacts.length >= maxContacts) {

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text("Maximum 1000 contacts allowed"),
        ),
      );

      return;
    }

    String number = controller.text.trim();

    // 🔹 Remove spaces
    number = number.replaceAll(" ", "");

    // 🔹 Validate number
    if (!RegExp(r'^[0-9]{10}$').hasMatch(number)) {

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            "Enter valid 10-digit mobile number",
          ),
        ),
      );

      return;
    }

    // 🔹 Duplicate check
    bool alreadyExists = widget.contacts.any(
      (contact) => contact.number == number,
    );

    if (alreadyExists) {

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text("This number already exists"),
        ),
      );

      return;
    }

    // 🔹 Add contact
    setState(() {

      widget.contacts.add(
        EmergencyContact(
          number: number,

          // first contact automatically primary
          isPrimary: widget.contacts.isEmpty,
        ),
      );

      controller.clear();
    });

    widget.saveContacts();
  }

  void removeContact(int index) {

    setState(() {

      widget.contacts.removeAt(index);

      // 🔹 if no primary exists
      bool hasPrimary = widget.contacts.any(
        (contact) => contact.isPrimary,
      );

      // 🔹 make first contact primary
      if (!hasPrimary &&
          widget.contacts.isNotEmpty) {

        widget.contacts.first.isPrimary = true;
      }
    });

    widget.saveContacts();
  }

  @override
  Widget build(BuildContext context) {

    return Scaffold(

      appBar: AppBar(
        title: const Text("Emergency Contacts"),
        backgroundColor: Colors.red,
      ),

      body: Column(
        children: [

          // 🔹 ADD CONTACT
          Padding(
            padding: const EdgeInsets.all(10),

            child: Row(
              children: [

                Expanded(
                  child: TextField(
                    controller: controller,
                    keyboardType: TextInputType.phone,

                    decoration: const InputDecoration(
                      hintText: "Enter phone number",
                      border: OutlineInputBorder(),
                    ),
                  ),
                ),

                IconButton(
                  icon: const Icon(Icons.add),
                  onPressed: addContact,
                ),
              ],
            ),
          ),

          // 🔹 CONTACT LIST
          Expanded(
            child: ListView.builder(

              itemCount: widget.contacts.length,

              itemBuilder: (context, index) {

                final contact =
                    widget.contacts[index];

                return Card(

                  margin: const EdgeInsets.all(8),

                  child: ListTile(

                    title: Text(contact.number),

                    // 🔹 PRIMARY LABEL
                    subtitle: contact.isPrimary
                        ? const Text(
                            "PRIMARY CONTACT",
                            style: TextStyle(
                              color: Colors.red,
                              fontWeight:
                                  FontWeight.bold,
                            ),
                          )
                        : null,

                    trailing: Row(
                      mainAxisSize:
                          MainAxisSize.min,

                      children: [

                        // 🔹 PRIMARY CHECKBOX
                        Checkbox(

                          value: contact.isPrimary,

                          onChanged: (value) {

                            setState(() {

                              // remove old primary
                              for (var c
                                  in widget.contacts) {

                                c.isPrimary = false;
                              }

                              // set selected primary
                              contact.isPrimary = true;
                            });

                            widget.saveContacts();
                          },
                        ),

                        // 🔹 DELETE BUTTON
                        IconButton(

                          icon: const Icon(
                            Icons.delete,
                            color: Colors.red,
                          ),

                          onPressed: () {
                            removeContact(index);
                          },
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),

          // 🔹 CONTACT COUNTER
          Container(

            margin:
                const EdgeInsets.fromLTRB(
                    10, 0, 10, 50),

            padding: const EdgeInsets.all(12),

            decoration: BoxDecoration(
              color: Colors.red.shade50,

              borderRadius:
                  BorderRadius.circular(20),

              border:
                  Border.all(color: Colors.red),
            ),

            child: Row(

              mainAxisAlignment:
                  MainAxisAlignment.center,

              children: [

                const Icon(
                  Icons.people,
                  color: Colors.red,
                ),

                const SizedBox(width: 8),

                Text(

                  "Contacts: ${widget.contacts.length} / $maxContacts",

                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    color: Colors.red,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}