# অডিট তালিকা — Backend Patch (bdincometax.com/taxapp)

অ্যাপের "অডিট তালিকা" অপশনটি সচল করতে server-side `audit` module যোগ করা হয়েছে।
নতুন কোনো SQL/table লাগবে না — বিদ্যমান `reference_sets` টেবিলেই `module_type='audit'` হিসেবে
ডাটা সংরক্ষিত হবে (কর হার/সারচার্জের মতো একই কাঠামো)।

## ইন্সটলেশন (cPanel)

1. প্রথমে বর্তমান ফাইলগুলোর backup নিন।
2. এই folder-এর ভেতরের path অনুযায়ী ফাইলগুলো `public_html/taxapp/`-এ replace করুন:
   - `api/v1/manifest.php`
   - `api/v1/download.php`
   - `admin/publish.php`
   - `admin/manage_references.php`
   - `admin/index.php`
3. Admin panel-এ login করুন → Dashboard-এ নতুন **অডিট তালিকা** card দেখা যাবে →
   **Manage Audit List** → নতুন অডিট set যোগ করুন (করবর্ষ, শিরোনাম, বিবরণ এবং
   টেবিলের columns/rows JSON) → সঠিকভাবে published করুন।
4. Dashboard থেকে **Publish Update** চাপুন।
5. অ্যাপে Sync করুন — "অডিট তালিকা" অপশনে ডাটা দেখাবে।

## নোট

- Patch দেওয়ার আগে অ্যাপ Sync করলে `audit` module manifest-এ না থাকায় অ্যাপ সেটি
  নিরাপদে skip করবে (কোনো error হবে না)।
- অডিট গাইডলাইন PDF/DOCX সরাসরি দেখাতে চাইলে সেগুলো Publication হিসেবে যোগ করা সহজতর।
