# UI Redesign Notes

এই সংস্করণে Material 3 ভিত্তিক আধুনিক নেভি/টিল থিম, ক্লিন কার্ড, নতুন হোমপেজ, কুইক এক্সেস গ্রিড এবং কর হার/সারচার্জ/জিপি রেট/অডিট রেফারেন্স পেজ যুক্ত করা হয়েছে।

## রেফারেন্স ডেটা
রেফারেন্স পেজগুলো `calculator_rules` টেবিলের Active রেকর্ড থেকে তথ্য পড়ে। `rule_key` prefix:
- কর হার: `tax_rate`, `taxrate`, `করহার`
- সারচার্জ: `surcharge`, `সারচার্জ`
- জিপি রেট: `gp_rate`, `gprate`, `gp-rate`
- অডিট: `audit`, `অডিট`

`payload_json`-এ `year_label`, `tax_year`, `assessment_year`, `year` বা `করবর্ষ` দিলে ওই মান দিয়ে করবর্ষ দেখাবে। না থাকলে Title থেকে বছর খোঁজে। বিস্তারিত পেজ payload-এর JSON object/list দেখায়।

## Admin-managed quick access
এই Flutter ZIP-এ কুইক এক্সেসের ছয়টি আইটেম ডিফল্টভাবে রাখা হয়েছে। Admin থেকে আইটেম যোগ/সম্পাদনা/মুছে ফেলার জন্য API manifest/download module এবং cPanel Admin CRUD endpoint-এ `quick_access` module যোগ করতে হবে। এই কাজ সম্পূর্ণ করতে backend/admin ZIP প্রয়োজন।

## Build
এই পরিবেশে Flutter SDK নেই; তাই `flutter analyze` বা APK build চালানো যায়নি। GitHub Actions-এ Build করে ফলাফল যাচাই করতে হবে।

## সংশোধনী (২০২৬-১২-২৬, backend কোড যাচাই করে)

উপরের "রেফারেন্স ডেটা" অংশটি পুরনো। Backend কোড অনুযায়ী প্রকৃত অবস্থা:

- রেফারেন্স ডেটা `calculator_rules` থেকে আসে না। Backend আলাদা module প্রকাশ করে — `tax_rates`, `surcharges`, `gp_rates` (Admin: `manage_references.php` / `manage_gp_rates.php`)। অ্যাপ এগুলো Sync করে `reference_records` / `gp_rates` টেবিলে snapshot হিসেবে রাখে এবং ReferenceScreen সেখান থেকে পড়ে।
- ক্যালকুলেটর চলে `income_tax_rules` module থেকে (`income_tax_years` + slabs, Admin: `manage_income_tax.php`)। `calculator_rules` (legacy, free-form payload) শুধু global search-এর ফলাফলে দেখানো হয়।
- Backend-এ `audit` module নেই (reference type শুধু `tax_rate`/`surcharge`)। তাই অ্যাপের "অডিট তালিকা" কুইক-অ্যাক্সেস কার্ডটি সরানো হয়েছে। অডিট গাইডলাইন চাইলে প্রকাশনা (publication/PDF) হিসেবে যোগ করা যায়, অথবা backend-এ নতুন `audit` reference type + module যোগ করতে হবে।
- Sections সার্ভার থেকে plain text হিসেবে আসে (`api/v1/download.php`-তে `html_to_plain_text()` প্রয়োগ হয়); অ্যাপ `SelectableText`-এ দেখায় — অর্থাৎ heading/bold-এর মতো HTML formatting পাওয়া যায় না, তবে কাঁচা HTML-ও দেখা যায় না।
