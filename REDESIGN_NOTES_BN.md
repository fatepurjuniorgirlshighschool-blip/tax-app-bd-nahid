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
