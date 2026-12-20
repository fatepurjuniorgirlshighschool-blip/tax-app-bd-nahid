import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../services/sync_service.dart';

class ContactScreen extends StatefulWidget {
  const ContactScreen({super.key});
  @override
  State<ContactScreen> createState() => _ContactScreenState();
}

class _ContactScreenState extends State<ContactScreen> {
  final name = TextEditingController();
  final phone = TextEditingController();
  final email = TextEditingController();
  final message = TextEditingController();
  String type = 'contact';
  bool sending = false;

  Future<void> launch(String value) async {
    final uri = Uri.parse(value);
    try {
      final opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!opened && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('লিংকটি খোলা যাচ্ছে না।')),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('লিংকটি খোলার সময় সমস্যা হয়েছে।')),
        );
      }
    }
  }

  Future<void> submit() async {
    if (message.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('বিস্তারিত লিখুন।')),
      );
      return;
    }
    setState(() => sending = true);
    final result = await SyncService.instance.submitFeedback({
      'name': name.text.trim(),
      'phone': phone.text.trim(),
      'email': email.text.trim(),
      'type': type,
      'section_ref': '',
      'message': message.text.trim(),
    });
    if (!mounted) return;
    setState(() => sending = false);
    message.clear();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          result.sent
              ? 'আপনার মতামত সার্ভারে পাঠানো হয়েছে।'
              : 'ইন্টারনেট সংযোগ না থাকায় ফোনে সংরক্ষিত হয়েছে। পরবর্তী Sync-এ পাঠানো হবে।',
        ),
      ),
    );
  }

  @override
  void dispose() {
    name.dispose();
    phone.dispose();
    email.dispose();
    message.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('যোগাযোগ ও মতামত')),
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
            children: [
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFF153B65), Color(0xFF117C78)],
                  ),
                  borderRadius: BorderRadius.circular(22),
                ),
                child: const Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'মোঃ নাহিদুল ইসলাম',
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: 18,
                      ),
                    ),
                    Text(
                      'আইটিপি (সদস্য, বাগেরহাট ট্যাক্সেস বার এসোসিয়েশন)',
                      style: TextStyle(color: Colors.white70),
                    ),
                    Text(
                      'চেম্বার: ফকিরহাট, বাগেরহাট',
                      style: TextStyle(color: Colors.white70),
                    ),
                    Text(
                      'bdincometax.com',
                      style: TextStyle(color: Colors.white70),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              Card(
                child: Column(
                  children: [
                    ListTile(
                      leading: const Icon(Icons.phone_rounded),
                      title: const Text('01837959677'),
                      subtitle: const Text('ফোনে যোগাযোগ'),
                      onTap: () => launch('tel:01837959677'),
                    ),
                    const Divider(height: 1, indent: 58),
                    ListTile(
                      leading: const Icon(Icons.chat),
                      title: const Text('WhatsApp'),
                      onTap: () => launch('https://wa.me/8801837959677'),
                    ),
                    const Divider(height: 1, indent: 58),
                    ListTile(
                      leading: const Icon(Icons.email),
                      title: const Text('nahidul78@gmail.com'),
                      onTap: () => launch('mailto:nahidul78@gmail.com'),
                    ),
                    const Divider(height: 1, indent: 58),
                    ListTile(
                      leading: const Icon(Icons.language),
                      title: const Text('bdincometax.com'),
                      onTap: () => launch('https://bdincometax.com'),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 22),
              const Text(
                'মতামত / ভুল রিপোর্ট',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
              ),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    children: [
                      TextField(
                        controller: name,
                        decoration: const InputDecoration(labelText: 'নাম'),
                      ),
                      const SizedBox(height: 11),
                      TextField(
                        controller: phone,
                        keyboardType: TextInputType.phone,
                        decoration:
                            const InputDecoration(labelText: 'মোবাইল'),
                      ),
                      const SizedBox(height: 11),
                      TextField(
                        controller: email,
                        keyboardType: TextInputType.emailAddress,
                        decoration: const InputDecoration(labelText: 'ইমেইল'),
                      ),
                      const SizedBox(height: 11),
                      DropdownButtonFormField<String>(
                        value: type,
                        decoration:
                            const InputDecoration(labelText: 'ধরন'),
                        items: const [
                          DropdownMenuItem(
                            value: 'contact',
                            child: Text('যোগাযোগ'),
                          ),
                          DropdownMenuItem(
                            value: 'error_report',
                            child: Text('ভুল রিপোর্ট'),
                          ),
                          DropdownMenuItem(
                            value: 'feature_request',
                            child: Text('নতুন ফিচার'),
                          ),
                        ],
                        onChanged: (v) =>
                            setState(() => type = v ?? 'contact'),
                      ),
                      const SizedBox(height: 11),
                      TextField(
                        controller: message,
                        minLines: 3,
                        maxLines: 5,
                        decoration:
                            const InputDecoration(labelText: 'বিস্তারিত লিখুন'),
                      ),
                      const SizedBox(height: 15),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton.icon(
                          onPressed: sending ? null : submit,
                          icon: sending
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(Icons.send),
                          label: Text(
                            sending ? 'পাঠানো হচ্ছে...' : 'মতামত পাঠান',
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      const Text(
                        'ইন্টারনেট না থাকলে মতামত ফোনে জমা থাকবে এবং পরবর্তী Sync-এ পাঠানো হবে.',
                        style: TextStyle(color: Colors.black54),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      );
}
