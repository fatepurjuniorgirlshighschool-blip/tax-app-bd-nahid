import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../services/sync_service.dart';

class ContactScreen extends StatefulWidget {
  const ContactScreen({super.key});
  @override
  State<ContactScreen> createState() => _ContactScreenState();
}
class _ContactScreenState extends State<ContactScreen> {
  final name = TextEditingController(), phone = TextEditingController(), email = TextEditingController(), message = TextEditingController();
  String type = 'contact';
  bool sending = false;
  Future<void> launch(String value) async { final u = Uri.parse(value); if (await canLaunchUrl(u)) await launchUrl(u, mode: LaunchMode.externalApplication); }
  Future<void> submit() async {
    if (message.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('বিস্তারিত লিখুন।')));
      return;
    }
    setState(() => sending = true);
    final result = await SyncService.instance.submitFeedback({
      'name': name.text.trim(), 'phone': phone.text.trim(), 'email': email.text.trim(),
      'type': type, 'section_ref': '', 'message': message.text.trim(),
    });
    if (!mounted) return;
    setState(() => sending = false);
    message.clear();
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(
      result.sent ? 'আপনার মতামত সার্ভারে পাঠানো হয়েছে।' : 'ইন্টারনেট সংযোগ না থাকায় ফোনে সংরক্ষিত হয়েছে। পরবর্তী Sync-এ পাঠানো হবে।')));
  }
  @override
  void dispose() { name.dispose(); phone.dispose(); email.dispose(); message.dispose(); super.dispose(); }
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('যোগাযোগ ও মতামত')),
    body: ListView(padding: const EdgeInsets.all(16), children: [
      const Card(child: Padding(padding: EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('মোঃ নাহিদুল ইসলাম', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
        Text('আইটিপি (সদস্য, বাগেরহাট ট্যাক্সেস বার এসোসিয়েশন)'),
        Text('চেম্বার: ফকিরহাট, বাগেরহাট'), Text('bdincometax.com'),
      ]))),
      ListTile(leading: const Icon(Icons.phone), title: const Text('01837959677'), onTap: () => launch('tel:01837959677')),
      ListTile(leading: const Icon(Icons.chat), title: const Text('WhatsApp'), onTap: () => launch('https://wa.me/8801837959677')),
      ListTile(leading: const Icon(Icons.email), title: const Text('nahidul78@gmail.com'), onTap: () => launch('mailto:nahidul78@gmail.com')),
      const Divider(), const Text('মতামত / ভুল রিপোর্ট', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
      TextField(controller: name, decoration: const InputDecoration(labelText: 'নাম')),
      TextField(controller: phone, keyboardType: TextInputType.phone, decoration: const InputDecoration(labelText: 'মোবাইল')),
      TextField(controller: email, keyboardType: TextInputType.emailAddress, decoration: const InputDecoration(labelText: 'ইমেইল')),
      DropdownButtonFormField<String>(value: type, decoration: const InputDecoration(labelText: 'ধরন'),
        items: const [DropdownMenuItem(value: 'contact', child: Text('যোগাযোগ')), DropdownMenuItem(value: 'error_report', child: Text('ভুল রিপোর্ট')), DropdownMenuItem(value: 'feature_request', child: Text('নতুন ফিচার'))],
        onChanged: (v) => setState(() => type = v ?? 'contact')),
      TextField(controller: message, minLines: 3, maxLines: 5, decoration: const InputDecoration(labelText: 'বিস্তারিত লিখুন')),
      const SizedBox(height: 12),
      FilledButton.icon(onPressed: sending ? null : submit,
        icon: sending ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.send),
        label: Text(sending ? 'পাঠানো হচ্ছে...' : 'মতামত পাঠান')),
      const SizedBox(height: 10),
      const Text('ইন্টারনেট না থাকলে মতামত ফোনে জমা থাকবে এবং পরবর্তী Sync-এ পাঠানো হবে।', style: TextStyle(color: Colors.black54)),
    ]),
  );
}
