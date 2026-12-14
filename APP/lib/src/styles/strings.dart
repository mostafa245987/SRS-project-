import 'package:flutter/widgets.dart';

extension AutoCareStrings on BuildContext {
  bool get arabic => Localizations.localeOf(this).languageCode == 'ar';
  String id(String value) => arabic ? '\u2066$value\u2069' : value;
  String errorText(String value) => arabic
      ? (_ar[value] ??
            staffCopy(value) ??
            'تعذر إكمال الطلب. تحقق من الاتصال وحاول مجددًا.')
      : value;
  String tr(String value) {
    if (!arabic) return value;
    if (value.startsWith('Today, ') || value.startsWith('Tomorrow, ')) {
      final pair = value.split(', ');
      return '${_ar[pair.first]}، ${pair.last.replaceAll(" PM", " م").replaceAll(" AM", " ص")}';
    }
    if (value.startsWith('Selected pickup: ')) {
      return 'الاستلام المختار — ${tr(value.substring(17))}';
    }
    if (value.startsWith('Pickup: ')) {
      return 'الاستلام — ${tr(value.substring(8))}';
    }
    final exact = _ar[value] ?? staffCopy(value);
    if (exact != null) return exact;
    if (value.startsWith('Refresh failed.')) {
      return 'تعذر التحديث. نعرض آخر بيانات متاحة.';
    }
    if (value.startsWith('Waiting on ')) {
      return 'بانتظار توفر ${value.substring(11).replaceAll(' (out of stock).', '')}';
    }
    if (value.startsWith('Appointment ') &&
        value.endsWith(' booked successfully.')) {
      return 'تم حجز الموعد ${id(value.split(' ')[1])} بنجاح.';
    }
    if (value.startsWith('Service order ') &&
        value.endsWith(' has been cancelled.')) {
      return 'أُلغي أمر الصيانة ${id(value.split(' ')[2])}.';
    }
    if (value.startsWith('Maintenance due: ')) {
      final parts = value.substring(17).split(' is due for your ');
      if (parts.length == 2) {
        return 'حان موعد ${parts.first} لمركبتك ${id(parts.last)}';
      }
    }
    final date = RegExp(
      r'^(Today|Tomorrow|[A-Z][a-z]{2})( \d+)?, (\d+:\d+) (AM|PM)$',
    ).firstMatch(value);
    if (date != null) {
      final month = _ar[date[1]] ?? date[1];
      return '${date[2]?.trim() ?? ""} $month، ${id(date[3]!)} ${date[4] == "PM" ? "م" : "ص"}'
          .trim();
    }
    for (final pair in const {
      'Service Order ': 'أمر الصيانة ',
      'Appointment ': 'الموعد ',
      'Reported issue: ': 'المشكلة المبلّغ عنها — ',
      'Status: ': 'الحالة — ',
      'Cancellation reason: ': 'سبب الإلغاء — ',
      'Estimated pickup: ': 'موعد الاستلام — ',
      'Scheduled: ': 'الموعد — ',
      'Services: ': 'الخدمات — ',
      'Notes: ': 'ملاحظات — ',
      'Vehicle: ': 'المركبة — ',
      'Paused — Waiting for Parts: ': 'بانتظار قطع الغيار — ',
      'Cancelled (not completed): ': 'أُلغيت الصيانة — ',
      'Handed over to ': 'تم التسليم إلى ',
      'Price Estimate (v': 'عرض السعر (نسخة ',
      'Historical Quote (v': 'عرض سابق (نسخة ',
      '• Part: ': '• قطعة غيار — ',
    }.entries) {
      if (value.startsWith(pair.key)) {
        final detail = value.substring(pair.key.length);
        return pair.value + (_ar[detail] ?? detail);
      }
    }
    return value
        .replaceAll('Service • Qty', 'خدمة • الكمية')
        .replaceAll('Part • Qty', 'قطعة غيار • الكمية')
        .replaceAll('Qty ', 'الكمية ')
        .replaceAll('Step ', 'المرحلة ')
        .replaceAll(' of 4', ' من 4')
        .replaceAll(' service orders', ' من أوامر الصيانة')
        .replaceAll(' km', ' كم')
        .replaceAll(' (Current)', ' (الحالية)')
        .replaceAll(' (Paused)', ' (متوقفة)')
        .replaceAll(' (Not completed)', ' (غير مكتملة)')
        .replaceAll(' (Waiting for Parts)', ' (بانتظار قطع الغيار)')
        .replaceAll(' PM', ' م')
        .replaceAll(' AM', ' ص');
  }
}

const _ar = <String, String>{
  'Recorded receiver': 'المستلم المسجّل',
  'Customer not found': 'لم يتم العثور على العميل.',
  'Vehicle not found': 'لم يتم العثور على المركبة.',
  'Customer is inactive': 'حساب العميل غير نشط.',
  'Active owner account required': 'يلزم حساب مالك نشط.',
  'Simulated payments are disabled': 'الدفعات التجريبية معطلة.',
  'Try again in a minute': 'أعد المحاولة بعد دقيقة.',
  'Authentication required': 'سجّل الدخول أولًا.',
  'Username and password are required': 'أدخل اسم المستخدم وكلمة المرور.',
  'Internal server error': 'حدث خطأ في الخادم.',

  "Enter both username and password.": "أدخل اسم المستخدم وكلمة المرور.",
  "Sign in failed. Please try again.": "تعذر تسجيل الدخول. حاول مجددًا.",
  "Sign in to access your AutoCare services.":
      "سجّل الدخول للوصول إلى خدمات أوتو كير.",
  "Username": "اسم المستخدم",
  "e.g. customerA or tech1": "أدخل اسم المستخدم",
  "Password": "كلمة المرور",
  "Signing in…": "جارٍ تسجيل الدخول…",
  "Sign In": "تسجيل الدخول",
  "Password reset. Sign in with your new password.":
      "تم تغيير كلمة المرور. سجّل الدخول بكلمة المرور الجديدة.",
  "Account activated. Sign in with your chosen password.":
      "تم تفعيل الحساب. سجّل الدخول بكلمة المرور التي اخترتها.",
  "Activate account": "تفعيل الحساب",
  "Forgot password?": "نسيت كلمة المرور؟",
  "Explore Demo Mode": "استكشف الوضع التجريبي",
  "Uses sample data": "يستخدم بيانات تجريبية",
  "Invalid credentials": "اسم المستخدم أو كلمة المرور غير صحيحة.",
  "Account is inactive": "الحساب غير نشط.",
  "Check your username and recovery code or request a new code.":
      "تحقق من اسم المستخدم ورمز الاسترداد أو اطلب رمزًا جديدًا.",
  "This code is invalid, expired, or already used. Ask your advisor for a new one.": "الرمز غير صالح أو منتهي أو استُخدم سابقًا. اطلب رمزًا جديدًا من المستشار.",
  "This username is taken. Choose another.":
      "اسم المستخدم مستخدم بالفعل. اختر اسمًا آخر.",
  "Unable to activate this account. Check your code or contact your advisor.":
      "تعذّر تفعيل الحساب. راجع الرمز أو تواصل مع المستشار.",
  "Could not confirm the request. Try signing in before retrying.":
      "تعذر تأكيد الطلب. جرّب تسجيل الدخول أولًا.",
  "Reset password": "إعادة تعيين كلمة المرور",
  "Ask your advisor in person for a recovery code. Enter your existing username and choose a new password.": "اطلب رمز الاسترداد من المستشار شخصيًا. أدخل اسم المستخدم الحالي واختر كلمة مرور جديدة.",
  "Enter the one-time code from your service advisor. Then choose a username and password.":
      "أدخل الرمز الذي تسلمته من مستشار الصيانة ثم اختر اسم مستخدم وكلمة مرور.",
  "Recovery code": "رمز الاسترداد",
  "Activation code": "رمز التفعيل",
  "Enter the full code.": "أدخل الرمز كاملًا.",
  "Choose username": "اختر اسم مستخدم",
  "Use 3–50 characters with no spaces.": "استخدم من 3 إلى 50 حرفًا دون مسافات.",
  "Choose password": "اختر كلمة مرور",
  "Use 8–128 characters.": "استخدم من 8 إلى 128 حرفًا.",
  "Confirm password": "تأكيد كلمة المرور",
  "Passwords must match.": "كلمتا المرور غير متطابقتين.",
  "Resetting…": "جارٍ إعادة التعيين…",
  "Activating…": "جارٍ التفعيل…",
  "This customer is inactive or already has a login.":
      "العميل غير نشط أو لديه حساب بالفعل.",
  "Unable to issue a code. Refresh the customer and try again.":
      "تعذر إصدار الرمز. حدّث بيانات العميل وأعد المحاولة.",
  "Could not confirm issuance. Please try again.":
      "تعذر تأكيد الإصدار. حاول مجددًا.",
  "Could not copy the code.": "تعذر نسخ الرمز.",
  "Owner recovery code": "رمز استرداد حساب المالك",
  "Owner activation code": "رمز تفعيل حساب المالك",
  "Verify identity in person first. Hand the code directly to the owner. A new code replaces any unused code.": "تحقق من الهوية شخصيًا وسلّم الرمز للمالك مباشرة. يحل الرمز الجديد محل أي رمز سابق غير مستخدم.",
  "This code won’t be shown again after you close this dialog.":
      "لن يظهر الرمز مجددًا بعد إغلاق النافذة.",
  "Generating…": "جارٍ الإصدار…",
  "Generate code": "إصدار رمز",
  "Copied": "تم النسخ",
  "Copy code": "نسخ الرمز",
  "Unable to load appointments.": "تعذر تحميل المواعيد.",
  "Could not confirm the change. Check the refreshed list before retrying.":
      "تعذر تأكيد التغيير. راجع القائمة المحدثة قبل إعادة المحاولة.",
  "Unable to load advisor intake data.": "تعذر تحميل بيانات الاستقبال.",
  "Vehicle history": "سجل المركبة",
  "Book appointment": "حجز موعد",
  "Select a customer and vehicle.": "اختر العميل والمركبة.",
  "Enter a valid non-negative odometer reading.": "أدخل قراءة صحيحة غير سالبة.",
  "Reported problem is required.": "أدخل المشكلة المبلغ عنها.",
  "Unable to create service order.": "تعذر إنشاء أمر الصيانة.",
  "Unable to load active technicians.": "تعذر تحميل الفنيين النشطين.",
  "Select an active technician for this PENDING order.":
      "اختر فنيًا نشطًا لهذا الأمر قيد الانتظار.",
  "No active technicians available.": "لا يوجد فنيون نشطون.",
  "Assigned": "تم الإسناد",
  "Unable to assign technician.": "تعذر إسناد الفني.",
  "Clear pickup estimate (No estimate yet)": "مسح وقت الاستلام المتوقع",
  "Advisor Intake": "استقبال المركبات",
  "Could not load intake data": "تعذر تحميل بيانات الاستقبال",
  "Hide appointments": "إخفاء المواعيد",
  "Booked appointments": "المواعيد المحجوزة",
  "Retry appointments": "إعادة تحميل المواعيد",
  "No booked appointments.": "لا توجد مواعيد محجوزة.",
  "Walk-In Vehicle Check-In": "استقبال مركبة دون موعد",
  "Creates a Pending order (estimate approval remains unset).":
      "يُنشئ أمرًا قيد الانتظار دون اعتماد عرض السعر.",
  "Find customer": "بحث عن عميل",
  "Register customer": "تسجيل عميل",
  "Customer": "العميل",
  "Add vehicle": "إضافة مركبة",
  "Edit customer": "تعديل بيانات العميل",
  "Deactivate": "تعطيل",
  "Owner password reset": "استرداد حساب المالك",
  "Generate owner activation code": "إصدار رمز تفعيل للمالك",
  "Odometer (km)": "قراءة العداد (كم)",
  "Reported Problem *": "المشكلة المبلّغ عنها *",
  "Describe the issue reported by the customer":
      "صف المشكلة التي أبلغ عنها العميل",
  "Advisor Findings (Internal, Optional)":
      "ملاحظات المستشار (داخلية، اختيارية)",
  "Create Pending Order": "إنشاء أمر قيد الانتظار",
  "Service Orders": "أوامر الصيانة",
  "Cancel Order": "إلغاء الأمر",
  "View Invoice": "عرض الفاتورة",
  "Invoice & Handover": "الفاتورة والتسليم",
  "Parts": "قطع الغيار",
  "Assign Tech": "إسناد فني",
  "Reassign Tech": "تغيير الفني",
  "Estimate": "عرض السعر",
  "Set / Clear ETA": "تعديل موعد الاستلام",
  "Time unavailable": "الوقت غير متاح",
  "Check In": "استقبال المركبة",
  "The customer approved cancellation.": "وافق العميل على الإلغاء.",
  "The customer refused to wait for parts.": "رفض العميل انتظار قطع الغيار.",
  "Cancellation reason": "سبب الإلغاء",
  "Enter a reason.": "أدخل السبب.",
  "Use at most 1000 characters.": "استخدم 1000 حرف على الأكثر.",
  "Back": "رجوع",
  "Confirm cancellation": "تأكيد الإلغاء",
  "Could not confirm the request. Check your connection and refresh before retrying.":
      "تعذر تأكيد الطلب. تحقق من الاتصال وحدّث الصفحة قبل المحاولة.",
  "Required": "مطلوب",
  "Enter a year from 1886 to 2100": "أدخل سنة بين 1886 و2100",
  "Enter whole kilometres, zero or more":
      "أدخل عددًا صحيحًا غير سالب بالكيلومترات",
  "Save changes": "حفظ التغييرات",
  "Deactivate customer?": "تعطيل العميل؟",
  "Search": "بحث",
  "Save customer": "حفظ العميل",
  "Save vehicle": "حفظ المركبة",
  "Name, phone, email, plate or order ID":
      "الاسم أو الهاتف أو البريد أو اللوحة أو رقم الأمر",
  "No active customers found.": "لا يوجد عملاء نشطون مطابقون.",
  "Full name": "الاسم الكامل",
  "Phone": "الهاتف",
  "Email (optional)": "البريد الإلكتروني (اختياري)",
  "Address (optional)": "العنوان (اختياري)",
  "Plate number": "رقم اللوحة",
  "Make": "الشركة المصنعة",
  "Model": "الطراز",
  "Model year": "سنة الصنع",
  "Current odometer (km)": "قراءة العداد الحالية (كم)",
  "VIN (optional)": "رقم الهيكل (اختياري)",
  "Please wait…": "يرجى الانتظار…",
  "Unable to load assigned orders.": "تعذر تحميل الأوامر المسندة.",
  "Unable to start service order.": "تعذر بدء الصيانة.",
  "Assigned Orders": "الأوامر المسندة",
  "Could not load orders": "تعذر تحميل الأوامر",
  "No assigned service orders": "لا توجد أوامر صيانة مسندة",
  "Only orders currently assigned to your account appear here.":
      "تظهر هنا الأوامر المسندة حاليًا إلى حسابك فقط.",
  "View Work Summary": "عرض ملخص العمل",
  "Open Work & Checklist": "فتح العمل وقائمة المهام",
  "Estimate Approved — Ready to Start": "تم اعتماد عرض السعر ويمكن بدء العمل",
  "Awaiting Customer Approval": "بانتظار موافقة العميل",
  "Start Service": "بدء الصيانة",
  "Start Service (Approval Required)": "بدء الصيانة (يتطلب موافقة)",
  "Unable to load order work details.": "تعذر تحميل تفاصيل العمل.",
  "Start Item": "بدء المهمة",
  "Mark Done": "إتمام المهمة",
  "Unable to update checklist item.": "تعذر تحديث المهمة.",
  "Labor minutes must be a non-negative whole number.":
      "أدخل عدد دقائق صحيحًا غير سالب.",
  "Unable to save item notes.": "تعذر حفظ ملاحظات المهمة.",
  "Enter an activity description before adding a work log.":
      "أدخل وصف النشاط قبل تسجيل العمل.",
  "Work log recorded.": "تم تسجيل العمل.",
  "Unable to save work log.": "تعذر حفظ سجل العمل.",
  "Enter a valid positive part quantity.": "أدخل كمية صحيحة أكبر من صفر.",
  "Unable to request part.": "تعذر طلب القطعة.",
  "Unable to issue part.": "تعذر صرف القطعة.",
  "Unable to mark part unavailable.": "تعذر تسجيل عدم توفر القطعة.",
  "Unable to cancel part request.": "تعذر إلغاء طلب القطعة.",
  "Service order resumed (In Service).": "استُؤنفت الصيانة.",
  "Unable to resume service order.": "تعذر استئناف الصيانة.",
  "Service order marked Completed.": "اكتملت الصيانة.",
  "Unable to complete service order.": "تعذر إتمام الصيانة.",
  "Planned": "مخطط",
  "In Progress": "قيد التنفيذ",
  "Done": "تم",
  "Could not load work details": "تعذر تحميل تفاصيل العمل",
  "No service checklist items on this order.": "لا توجد مهام في هذا الأمر.",
  "Notes / Labor": "الملاحظات والعمل",
  "Spare Part": "قطعة غيار",
  "Qty": "الكمية",
  "Request Part": "طلب قطعة",
  "No spare part requests on this order.": "لا توجد طلبات قطع غيار لهذا الأمر.",
  "Mark Unavailable": "تسجيل عدم التوفر",
  "Resume Service": "استئناف الصيانة",
  "Complete Service": "إتمام الصيانة",
  "Complete Service (Finish Checklist & Parts)":
      "إتمام الصيانة (أكمل المهام والقطع أولًا)",
  "Activity Description *": "وصف النشاط *",
  "Diagnostic Result (Optional)": "نتيجة الفحص (اختياري)",
  "Add Work Log": "إضافة سجل عمل",
  "No work logs recorded yet.": "لا توجد أعمال مسجلة بعد.",
  "Labor Minutes (Optional)": "دقائق العمل (اختياري)",
  "Internal Work Notes (Optional)": "ملاحظات داخلية (اختياري)",
  "Save Notes & Labor": "حفظ الملاحظات والعمل",
  "Unable to load admin overview.": "تعذر تحميل ملخص الإدارة.",
  "Unable to evaluate maintenance reminders.": "تعذر تقييم تذكيرات الصيانة.",
  "Admin access required.": "يلزم إذن المسؤول.",
  "Admin": "الإدارة",
  "AutoCare Admin": "إدارة أوتو كير",
  "Loading overview…": "جارٍ تحميل الملخص…",
  "Management": "الإدارة",
  "No active jobs are past their estimated pickup time.":
      "لا توجد أعمال جارية تجاوزت موعد الاستلام.",
  "All active spare parts are above their reorder threshold.":
      "جميع القطع النشطة أعلى من حد إعادة الطلب.",
  "Evaluating...": "جارٍ التقييم…",
  "Evaluate Maintenance Reminders": "تقييم تذكيرات الصيانة",
  "Could not load records. Check your connection.":
      "تعذر تحميل السجلات. تحقق من الاتصال.",
  "Inactive": "غير نشط",
  "Low stock": "مخزون منخفض",
  "Active": "نشط",
  "Edit": "تعديل",
  "Loading records…": "جارٍ تحميل السجلات…",
  "Retry": "إعادة المحاولة",
  "No records yet. Use Add to create one.":
      "لا توجد سجلات. اضغط إضافة لإنشاء سجل.",
  "Changes saved.": "تم حفظ التغييرات.",
  "Record deactivated. History retained.": "تم التعطيل والاحتفاظ بالسجل.",
  "Unable to confirm the save. Refresh the list before retrying.":
      "تعذر تأكيد الحفظ. حدّث القائمة قبل المحاولة مجددًا.",
  "Use at least 8 characters.": "استخدم 8 أحرف على الأقل.",
  "Use at least 3 characters without spaces.":
      "استخدم 3 أحرف على الأقل دون مسافات.",
  "Use 0 to 9999999999.99 with up to two decimal places.":
      "أدخل قيمة بين 0 و9999999999.99 بمنزلتين عشريتين على الأكثر.",
  "Email": "البريد الإلكتروني",
  "Unique password (8–128 characters)": "كلمة مرور فريدة (8 إلى 128 حرفًا)",
  "Phone (optional)": "الهاتف (اختياري)",
  "Specialty (optional)": "التخصص (اختياري)",
  "Your administrator role and access cannot be changed here.":
      "لا يمكن تغيير دورك الإداري أو صلاحياتك هنا.",
  "Role": "الدور",
  "Select a role.": "اختر دورًا.",
  "Name": "الاسم",
  "Standard price (EGP)": "السعر الأساسي (جنيه مصري)",
  "Description (optional)": "الوصف (اختياري)",
  "Interval in km (optional)": "الفاصل بالكيلومترات (اختياري)",
  "Interval in days (optional)": "الفاصل بالأيام (اختياري)",
  "Part code": "رمز القطعة",
  "Unit price (EGP)": "سعر الوحدة (جنيه مصري)",
  "Reorder level": "حد إعادة الطلب",
  "Turn off to deactivate on save.": "أوقف الخيار للتعطيل عند الحفظ.",
  "History will be retained.": "سيُحتفظ بالسجل.",
  "All orders": "كل الأوامر",
  "In service": "قيد الصيانة",
  "Overdue jobs": "الأعمال المتأخرة",
  "Inventory alerts": "تنبيهات المخزون",
  "Jobs by Status": "الأعمال حسب الحالة",
  "No orders yet.": "لا توجد أوامر بعد.",
  "Refreshing": "جارٍ التحديث",
  "Employees & roles": "الموظفون والأدوار",
  "Service types & prices": "الخدمات والأسعار",
  "Parts & reorder levels": "القطع وحدود إعادة الطلب",
  "Administrator": "مسؤول",
  "Service Advisor": "مستشار صيانة",
  "Technician": "فني",
  "Add employee": "إضافة موظف",
  "Edit employee": "تعديل الموظف",
  "Deactivate employee": "تعطيل الموظف",
  "Add part": "إضافة قطعة",
  "Edit part": "تعديل القطعة",
  "Deactivate part": "تعطيل القطعة",
  "Add service type": "إضافة نوع خدمة",
  "Edit service type": "تعديل نوع الخدمة",
  "Deactivate service type": "تعطيل نوع الخدمة",
  "Unable to load estimate editor.": "تعذر تحميل محرر عرض السعر.",
  "Enter part description, valid quantity, and exact price (e.g. 450.00).":
      "أدخل وصف القطعة والكمية والسعر بدقة مثل 450.00.",
  "Add at least one service or part line before publishing.":
      "أضف خدمة أو قطعة واحدة على الأقل قبل النشر.",
  "Estimate changed on the server. Review the latest revision before saving again.":
      "تغيّر عرض السعر. راجع النسخة الأخيرة قبل الحفظ.",
  "Unable to publish estimate.": "تعذر نشر عرض السعر.",
  "This estimate cannot be edited right now because underlying order items could not be matched uniquely.":
      "تعذر تعديل عرض السعر لعدم تطابق بنود الأمر بشكل فريد.",
  "Add Catalogue Service (FR-06)": "إضافة خدمة من الدليل",
  "Service Type": "نوع الخدمة",
  "Add Service Line": "إضافة بند خدمة",
  "Add Estimated Part / Material": "إضافة قطعة أو مادة تقديرية",
  "Part Description": "وصف القطعة",
  "Add Part Line": "إضافة بند قطعة",
  "No lines added yet.": "لم تُضف بنود بعد.",
  "Customer-Facing Notes (Optional)": "ملاحظات للعميل (اختياري)",
  "Publish Estimate": "نشر عرض السعر",
  "Publish Revised Estimate": "نشر عرض السعر المعدل",
  "Unable to load invoice details.": "تعذر تحميل تفاصيل الفاتورة.",
  "Unable to generate invoice.": "تعذر إصدار الفاتورة.",
  "Enter a positive payment amount.": "أدخل مبلغًا أكبر من صفر.",
  "Payment already recorded (idempotent retry confirmed).":
      "تم تسجيل الدفعة سابقًا ولم تتكرر.",
  "Simulated local payment recorded.": "سُجلت دفعة تجريبية محلية.",
  "Unable to record simulated payment. Retry safely.":
      "تعذر تسجيل الدفعة التجريبية. يمكنك إعادة المحاولة بأمان.",
  "Receiver name is required before handover.": "أدخل اسم المستلم قبل التسليم.",
  "Unable to complete vehicle handover.": "تعذر إتمام تسليم المركبة.",
  "Payment is handled by the workshop. Handover requires confirmed settlement.":
      "تتولى الورشة تحصيل المبلغ. يجب تأكيد التسوية قبل التسليم.",
  "Step 1: Generate Invoice": "١. إصدار الفاتورة",
  "Generating...": "جارٍ الإصدار…",
  "Generate Invoice": "إصدار الفاتورة",
  "Services Total": "إجمالي الخدمات",
  "Parts Total": "إجمالي القطع",
  "Discount": "الخصم",
  "Step 2: Record Simulated Local Payment": "٢. تسجيل دفعة محلية تجريبية",
  "Simulated local workshop payment — no external payment gateway or card processing.":
      "دفعة تجريبية محلية دون بوابة دفع أو معالجة بطاقات.",
  "Payment Method": "طريقة الدفع",
  "Recording...": "جارٍ التسجيل…",
  "Record Simulated Payment": "تسجيل دفعة تجريبية",
  "Vehicle Handover Complete": "تم تسليم المركبة",
  "Step 3: Vehicle Handover (Delivered)": "٣. تسليم المركبة",
  "No payment due. Enter receiver name to complete vehicle handover.":
      "لا يوجد مبلغ مستحق. أدخل اسم المستلم لإتمام التسليم.",
  "Invoice is settled. Enter receiver name to complete vehicle handover.":
      "تمت تسوية الفاتورة. أدخل اسم المستلم لإتمام التسليم.",
  "Invoice must be settled (Paid) before completing vehicle handover.":
      "يجب سداد الفاتورة قبل تسليم المركبة.",
  "Receiver Name": "اسم المستلم",
  "Full name of person collecting vehicle": "الاسم الكامل لمستلم المركبة",
  "Completing Handover...": "جارٍ إتمام التسليم…",
  "Complete Handover (Delivered)": "إتمام تسليم المركبة",
  "Unable to load order parts.": "تعذر تحميل قطع الغيار.",
  "Unable to restock part.": "تعذر تحديث المخزون.",
  "Unable to mark part available.": "تعذر تسجيل توفر القطعة.",
  "Order resumed (In Service).": "استُؤنفت الصيانة.",
  "Mark Available": "تسجيل التوفر",
  "CASH": "نقدًا",
  "CARD": "بطاقة",
  "WALLET": "محفظة",
  "UNAVAILABLE": "غير متوفر",
  "AVAILABLE": "متوفر",
  "USED": "مستخدم",
  "REQUESTED": "مطلوب",
  "Unassigned": "لم يُسند",
  "Not assigned": "لم يُسند",
  "No estimate yet": "لم يُحدد بعد",
  "Tomorrow": "غدًا",

  'Today': 'اليوم',
  'Jan': 'يناير',
  'Feb': 'فبراير',
  'Mar': 'مارس',
  'Apr': 'أبريل',
  'May': 'مايو',
  'Jun': 'يونيو',
  'Jul': 'يوليو',
  'Aug': 'أغسطس',
  'Sep': 'سبتمبر',
  'Oct': 'أكتوبر',
  'Nov': 'نوفمبر',
  'Dec': 'ديسمبر',
  'Engine Oil & Filter • Tire Rotation':
      'زيت المحرك والفلتر • تبديل مواضع الإطارات',
  'Oil change': 'تغيير الزيت',
  'Inspection': 'الفحص',
  'Oil and filter change': 'تغيير الزيت والفلتر',
  'Recorded by service advisor': 'سجّلها مستشار الصيانة',
  'CHECKED_IN': 'تم الاستقبال',
  'COMPLETED': 'مكتمل',
  'CONFIRMED': 'مؤكد',
  'PENDING': 'قيد الانتظار',

  'Your estimate is ready for review.': 'عرض السعر جاهز للمراجعة.',
  "AutoCare": "أوتو كير",
  "Home": "الرئيسية",
  "Services": "الخدمات",
  "Vehicles": "المركبات",
  "History": "السجل",
  "Sign Out": "خروج",
  "Demo": "تجربة",
  "Demo data": "بيانات تجريبية",
  "Refresh": "تحديث",
  "Notifications": "الإشعارات",
  "Mark read": "تحديد كمقروء",
  "No notifications yet.": "لا توجد إشعارات حتى الآن.",
  "Loading notifications…": "جارٍ تحميل الإشعارات…",
  "Unable to load notifications.": "تعذر تحميل الإشعارات.",
  "Not signed in.": "يرجى تسجيل الدخول.",
  "Unable to load your live service status.":
      "تعذر تحميل حالة الصيانة الحالية.",
  "Demo Scenarios (Mock Data)": "حالات العرض التجريبي",
  "Switch Customer Home states to preview this pilot pass.":
      "اختر حالة لمعاينة صفحة العميل ببيانات تجريبية.",
  "Return to Live Sign In": "العودة إلى تسجيل الدخول",
  "Service Summary": "ملخص الصيانة",
  "Demo Preview": "معاينة تجريبية",
  "Close": "إغلاق",
  "Close Preview": "إغلاق المعاينة",
  "Request account deletion?": "هل تريد طلب حذف الحساب؟",
  "The workshop will verify your identity and review your account and associated data for deletion. Some service and invoice records may need to be retained. This request does not immediately delete data.": "ستتحقق الورشة من هويتك وتراجع طلب حذف حسابك والبيانات المرتبطة به. قد يلزم الاحتفاظ ببعض سجلات الصيانة والفواتير. لن تُحذف البيانات فور تقديم الطلب.",
  "Cancel": "إلغاء",
  "Send request": "إرسال الطلب",
  "Deletion request received for workshop review.":
      "استلمت الورشة طلب الحذف للمراجعة.",
  "Could not confirm the request. Retry or contact the workshop.":
      "تعذر تأكيد الطلب. حاول مجددًا أو تواصل مع الورشة.",
  "Request account deletion": "طلب حذف الحساب",
  "Odometer": "عداد المسافة",
  "Plate": "اللوحة",
  "Work order": "أمر الصيانة",
  "View Service Details": "عرض تفاصيل الصيانة",
  "This is a sample service order. Sign in to view your own service details.":
      "هذا أمر صيانة تجريبي. سجّل الدخول لعرض تفاصيل صيانة مركبتك.",
  "Appointment details will be built in a later pass. Current booking:":
      "تفاصيل الحجز التجريبي",
  "No active service right now": "لا توجد صيانة جارية",
  "Your vehicle is ready. Schedule your next maintenance visit when needed.":
      "مركبتك جاهزة. يمكنك حجز موعد الصيانة التالي عند الحاجة.",
  "Book Service": "حجز صيانة",
  "The appointment booking flow is planned for the next pass.":
      "سجّل الدخول لحجز موعد صيانة.",
  "You will be able to pick a date, service types, and describe any issue.":
      "اختر موعدًا وخدمات الصيانة وصف المشكلة.",
  "Add your first vehicle": "أضف مركبتك الأولى",
  "Register your vehicle to track workshop progress, view service history, and book appointments.":
      "سجّل مركبتك لمتابعة الصيانة وعرض السجل وحجز المواعيد.",
  "Add Vehicle": "إضافة مركبة",
  "Vehicle registration will be implemented in the next pass.":
      "تواصل مع مستشار الصيانة لتسجيل المركبة.",
  "Required fields: License plate, make, model, and year.":
      "المطلوب رقم اللوحة والشركة والطراز وسنة الصنع.",
  "Optional: VIN and current odometer reading.":
      "اختياري رقم الهيكل وقراءة عداد المسافة.",
  "Cancelled": "ملغي",
  "Vehicle overview": "نظرة على المركبة",
  "Service stages": "مراحل الصيانة",
  "Vehicle illustration": "رسم توضيحي للمركبة",
  "Estimated pickup": "وقت الاستلام المتوقع",
  "No pickup estimate yet": "لم يُحدد وقت الاستلام بعد",
  "Service paused": "الصيانة متوقفة مؤقتًا",
  "Waiting for parts": "بانتظار قطع الغيار",
  "Service complete": "اكتملت الصيانة",
  "Ready for pickup": "جاهزة للاستلام",
  "Handover complete": "اكتمل التسليم",
  "Vehicle delivered": "تم تسليم المركبة",
  "Service status": "حالة الصيانة",
  "Service cancelled": "أُلغيت الصيانة",
  "Check-in complete": "تم استقبال المركبة",
  "Queued for service": "في انتظار الصيانة",
  "Confirmed Appointment": "موعد مؤكد",
  "View Appointment": "عرض الموعد",
  "Loading your vehicle status...": "جارٍ تحميل حالة مركبتك…",
  "Could not load status": "تعذر تحميل الحالة",
  "Try Again": "إعادة المحاولة",
  "Unable to load booking options.": "تعذر تحميل خيارات الحجز.",
  "Select at least one service type.": "اختر خدمة واحدة على الأقل.",
  "Describe the issue or service needed.": "صف المشكلة أو الخدمة المطلوبة.",
  "Unable to book appointment.": "تعذر حجز الموعد.",
  "Book Service Appointment": "حجز موعد صيانة",
  "Choose your vehicle, work and visit time.":
      "اختر مركبتك والخدمات وموعد الزيارة.",
  "Ask your service advisor to register your vehicle before booking an appointment.":
      "اطلب من مستشار الصيانة تسجيل مركبتك قبل الحجز.",
  "Vehicle": "المركبة",
  "Requested services": "الخدمات المطلوبة",
  "Visit date and time": "موعد الزيارة",
  "Date": "التاريخ",
  "Time": "الوقت",
  "Problem description / notes": "وصف المشكلة أو ملاحظات",
  "Booking...": "جارٍ الحجز…",
  "Your Appointments": "مواعيدك",
  "BOOKED": "محجوز",
  "CONVERTED": "تم استقبال المركبة",
  "CANCELLED": "ملغي",
  "Unable to load your vehicles.": "تعذر تحميل مركباتك.",
  "No vehicles are registered to your profile yet. Ask your service advisor to add your vehicle.":
      "لا توجد مركبات مسجلة بحسابك. اطلب من مستشار الصيانة إضافة مركبتك.",
  "Your Vehicles": "مركباتك",
  "View Maintenance History": "عرض سجل الصيانة",
  "Unable to load maintenance history.": "تعذر تحميل سجل الصيانة.",
  "No maintenance history yet.": "لا يوجد سجل صيانة حتى الآن.",
  "Maintenance History": "سجل الصيانة",
  "Past workshop visits and their records.": "زيارات الورشة السابقة وتفاصيلها.",
  "No past service orders recorded for this vehicle.":
      "لا توجد أوامر صيانة سابقة لهذه المركبة.",
  "Final cost": "التكلفة النهائية",
  "View Invoice & Details": "عرض الفاتورة والتفاصيل",
  "Unable to load service details.": "تعذر تحميل تفاصيل الصيانة.",
  "The estimate was updated by your advisor. Showing the latest revision for your review.":
      "عدّل المستشار عرض السعر. راجع النسخة الأخيرة.",
  "Unable to submit your decision. Please try again.":
      "تعذر إرسال قرارك. حاول مجددًا.",
  "Service Details": "تفاصيل الصيانة",
  "Loading service details…": "جارٍ تحميل تفاصيل الصيانة…",
  "Price Estimate": "عرض السعر",
  "No estimate prepared yet": "لم يُجهز عرض السعر بعد",
  "Your service advisor will publish an itemized price estimate once inspection is complete.":
      "سيُرسل مستشار الصيانة عرض سعر مفصلًا بعد الفحص.",
  "Service": "خدمة",
  "Part": "قطعة غيار",
  "Services subtotal": "إجمالي الخدمات",
  "Parts subtotal": "إجمالي قطع الغيار",
  "Estimated Total": "الإجمالي التقديري",
  "Saving…": "جارٍ الحفظ…",
  "Approve Estimate": "قبول عرض السعر",
  "Decline Estimate": "رفض عرض السعر",
  "No payment due": "لا يوجد مبلغ مستحق",
  "Paid": "مدفوعة",
  "Unpaid": "غير مدفوعة",
  "Final Invoice": "الفاتورة النهائية",
  "Invoice Total": "إجمالي الفاتورة",
  "Amount Paid": "المبلغ المدفوع",
  "Remaining Balance": "المبلغ المتبقي",
  "Pending Review": "بانتظار المراجعة",
  "Approved": "مقبول",
  "Declined": "مرفوض",
  "Could not load details": "تعذر تحميل التفاصيل",
  "Pending": "قيد الانتظار",
  "In Service": "قيد الصيانة",
  "Completed": "مكتمل",
  "Delivered": "تم التسليم",
  "Paused": "متوقفة مؤقتًا",
  "Waiting for Parts": "بانتظار قطع الغيار",
  "Not completed": "غير مكتملة",
  "Paused — Waiting for Parts": "الصيانة متوقفة بانتظار قطع الغيار",
  "Cancelled — stopped before completion.": "أُلغيت الصيانة قبل اكتمالها.",
  "Delivered — service complete.": "اكتملت الصيانة وتم التسليم.",
  "Current": "الحالية",
  "Active Service (Known ETA)": "صيانة جارية بموعد استلام",
  "Waiting for Parts (Unknown ETA)": "بانتظار قطع الغيار دون موعد استلام",
  "Cancelled Service": "صيانة ملغاة",
  "Upcoming Appointment": "موعد قادم",
  "Vehicle Ready (No Active Service)": "مركبة جاهزة دون صيانة جارية",
  "No Vehicle Registered": "لا توجد مركبة مسجلة",
  "Loading State": "حالة التحميل",
  "Error State": "حالة الخطأ",
  "Periodic 50,000 km maintenance and brake check":
      "صيانة دورية عند ٥٠ ألف كم وفحص الفرامل",
  "Inspection finished; technician is servicing the front brakes.":
      "اكتمل الفحص ويعمل الفني على صيانة الفرامل الأمامية.",
  "Today, 4:30 PM": "اليوم، 4:30 م",
  "Front brake pad replacement and rotor inspection":
      "تغيير تيل الفرامل الأمامية وفحص الأقراص",
  "Waiting on front ceramic brake pad set (out of stock).":
      "بانتظار وصول تيل الفرامل الأمامية غير المتوفر حاليًا.",
  "AC compressor noise inspection": "فحص صوت ضاغط التكييف",
  "Order closed before completion after the revised estimate was declined.":
      "أُغلق الأمر قبل اكتماله بعد رفض عرض السعر المعدل.",
  "Customer declined the revised repair estimate.":
      "رفض العميل عرض السعر المعدل.",
  "Mon, Dec 14 at 10:00 AM": "الاثنين 14 ديسمبر، 10:00 ص",
  "Engine Oil & Filter, Tire Rotation":
      "زيت المحرك والفلتر، تبديل مواضع الإطارات",
  "Routine 6-month preventive maintenance visit.":
      "زيارة الصيانة الدورية كل ستة أشهر.",
  "Unable to load your latest service status. Check your connection and try again.":
      "تعذر تحميل آخر حالة للصيانة. تحقق من الاتصال وأعد المحاولة.",
  "Your vehicle is checked in and queued for service.":
      "استلمنا مركبتك وهي بانتظار الصيانة.",
  "A technician is actively working on your vehicle.":
      "يعمل الفني على صيانة مركبتك الآن.",
  "Paused while waiting for a required replacement part.":
      "توقفت الصيانة مؤقتًا بانتظار قطعة غيار.",
  "Service is complete and your vehicle is ready for pickup.":
      "اكتملت الصيانة ومركبتك جاهزة للاستلام.",
  "Your vehicle has been delivered.": "تم تسليم مركبتك.",
  "This service order was cancelled before completion.":
      "أُلغي أمر الصيانة قبل اكتماله.",
  "Service order status updated.": "تم تحديث حالة أمر الصيانة.",
  "Your vehicle is now in service.": "بدأ الفني صيانة مركبتك.",
  "Your estimated pickup time has changed. Check your service details.":
      "تغيّر وقت الاستلام المتوقع. راجع تفاصيل الصيانة.",
  "Invalid or expired token": "انتهت صلاحية الجلسة. سجّل الدخول مجددًا.",
  "Session expired": "انتهت الجلسة. سجّل الدخول مجددًا.",
  "Access denied": "ليست لديك صلاحية لهذا الإجراء.",
  "Service progress: Step 1 of 4, Pending.":
      "المرحلة الأولى من أربع، قيد الانتظار.",
  "Service progress: Step 2 of 4, In Service.":
      "المرحلة الثانية من أربع، قيد الصيانة.",
  "Service paused at Step 2 of 4: Waiting for Parts.":
      "توقفت المرحلة الثانية بانتظار قطع الغيار.",
  "Service progress: Step 3 of 4, Completed and ready for pickup.":
      "اكتملت المرحلة الثالثة والمركبة جاهزة للاستلام.",
  "Service progress: Step 4 of 4, Delivered.":
      "اكتملت المراحل الأربع وتم تسليم المركبة.",
  "Service cancelled. Stopped before completion.":
      "أُلغيت الصيانة قبل اكتمالها.",
};

final _templates = <RegExp, String>{
  RegExp(r"^Signed in as (.+?) • Center TZ: (.+?)$"):
      "المستخدم {0} • توقيت المركز {1}",
  RegExp(r"^Signed in as (.+?)$"): "المستخدم {0}",
  RegExp(r"^Service center time \((.+?)\)$"): "توقيت المركز ({0})",
  RegExp(r"^Pickup Estimate \((.+?), Optional\)$"):
      "موعد الاستلام المتوقع ({0}، اختياري)",
  RegExp(r"^Pickup Estimate • (.+?)$"): "موعد الاستلام • {0}",
  RegExp(r"^Assign Technician • (.+?)$"): "إسناد فني • {0}",
  RegExp(r"^Assign (.+?) to (.+?)$"): "إسناد {0} إلى {1}",
  RegExp(r"^Assigned (.+?) to (.+?)\.$"): "تم إسناد {0} إلى {1}.",
  RegExp(r"^Pickup: (.+?)$"): "الاستلام — {0}",
  RegExp(r"^Technician: (.+?)$"): "الفني — {0}",
  RegExp(r"^Odometer cannot be less than (.+?) km\.$"):
      "يجب ألا تقل القراءة عن {0} كم.",
  RegExp(r"^Odometer \(km\) • minimum (.+?)$"):
      "عداد المسافة (كم) • الحد الأدنى {0}",
  RegExp(r"^Enter at least (.+?) km\.$"): "أدخل {0} كم على الأقل.",
  RegExp(r"^Use at most (.+?) characters\.$"): "استخدم {0} حرفًا على الأكثر.",
  RegExp(r"^Enter a whole number from (.+?) to 4294967295\.$"):
      "أدخل عددًا صحيحًا بين {0} و4294967295.",
  RegExp(r"^Owner: (.+?)$"): "المالك — {0}",
  RegExp(
    r"^Deactivate (.+?)\? Sign-in and new intake will stop\. Workshop records will remain\.$",
  ): "هل تريد تعطيل {0}؟ سيتوقف تسجيل الدخول والاستقبال الجديد مع بقاء سجلات الورشة.",
  RegExp(r"^Created (.+?) \(Pending\) for (.+?)$"):
      "تم إنشاء {0} للعميل {1} وهو قيد الانتظار",
  RegExp(r"^Created (.+?) \(Pending\)$"): "تم إنشاء {0} وهو قيد الانتظار",
  RegExp(r"^Cancelled (.+?)\. Used parts were retained\.$"):
      "أُلغي {0} مع الاحتفاظ بالقطع المستخدمة.",
  RegExp(r"^Cancelled (.+?)\.$"): "أُلغي {0}.",
  RegExp(r"^(.+?) pickup updated to (.+?)\.$"):
      "تغيّر موعد استلام {0} إلى {1}.",
  RegExp(r"^(.+?) pickup estimate cleared\.$"):
      "أُزيل موعد الاستلام المتوقع للأمر {0}.",
  RegExp(r"^(.+?) started \(In Service\)\.$"): "بدأت صيانة {0}.",
  RegExp(r"^Inventory Alerts \((.+?)\)$"): "تنبيهات المخزون ({0})",
  RegExp(r"^Overdue Jobs \((.+?)\)$"): "الأعمال المتأخرة ({0})",
  RegExp(r"^Evaluated (.+?) rules — (.+?) due reminders flagged\.$"):
      "تم فحص {0} قاعدة وتحديد {1} تذكير مستحق.",
  RegExp(r"^Every (.+?) km$"): "كل {0} كم",
  RegExp(r"^Every (.+?) days$"): "كل {0} يومًا",
  RegExp(r"^On hand: (.+?)\. Use restock to add stock\.$"):
      "المتاح {0}. استخدم إعادة التوريد لزيادة المخزون.",
  RegExp(r"^On hand  (.+?)$"): "المتاح {0}",
  RegExp(r"^Reorder at  (.+?)$"): "حد الطلب {0}",
  RegExp(r"^• (.+?) \((.+?)\): stock (.+?) / reorder (.+?)$"):
      "• {0} ({1}) — المخزون {2} / حد الطلب {3}",
  RegExp(r"^• (.+?) \((.+?)\) — (.+?) • (.+?)$"): "• {0} ({1}) — {2} • {3}",
  RegExp(r"^Service Checklist \((.+?)\)$"): "قائمة المهام ({0})",
  RegExp(r"^Order Work Logs \((.+?)\)$"): "سجل أعمال الأمر ({0})",
  RegExp(r"^Spare Parts \((.+?)\)$"): "قطع الغيار ({0})",
  RegExp(r"^Work • (.+?)$"): "العمل • {0}",
  RegExp(r"^Diagnostic: (.+?)$"): "نتيجة الفحص — {0}",
  RegExp(r"^Current status: (.+?) \(preserved\)$"):
      "الحالة الحالية — {0} (دون تغيير)",
  RegExp(r"^Qty (.+?) • (.+?) min labor$"): "الكمية {0} • {1} دقيقة عمل",
  RegExp(r"^Qty (.+?)$"): "الكمية {0}",
  RegExp(r"^(.+?) \(Stock: (.+?)\)$"): "{0} (المخزون {1})",
  RegExp(r"^Status: (.+?) • Qty (.+?) \(Used (.+?)\) • Stock: (.+?)$"):
      "الحالة {0} • الكمية {1} (المستخدم {2}) • المخزون {3}",
  RegExp(r"^(.+?) • Qty (.+?) \(Used (.+?)\) • Stock: (.+?)$"):
      "{0} • الكمية {1} (المستخدم {2}) • المخزون {3}",
  RegExp(r"^Issue Full \((.+?)\)$"): "صرف الكمية كاملة ({0})",
  RegExp(r"^Saved labor & notes for (.+?)\.$"):
      "تم حفظ العمل والملاحظات للمهمة {0}.",
  RegExp(
    r"^Requested (.+?) \(out of stock\)\. Order paused: Waiting for Parts\.$",
  ): "طُلبت قطعة غير متوفرة ({0}). توقفت الصيانة بانتظار القطع.",
  RegExp(r"^Requested (.+?) \(Available\)\.$"): "تم طلب {0} وهي متوفرة.",
  RegExp(r"^Issued (.+?)\.$"): "تم صرف {0}.",
  RegExp(r"^Marked (.+?) unavailable\. Order paused \(Waiting for Parts\)\.$"):
      "تم تسجيل عدم توفر {0}. توقفت الصيانة بانتظار القطع.",
  RegExp(r"^Cancelled part request for (.+?)\.$"): "أُلغي طلب {0}.",
  RegExp(r"^Parts • (.+?)$"): "قطع الغيار • {0}",
  RegExp(r"^Restock \+(.+?)$"): "توريد +{0}",
  RegExp(r"^Restocked (.+?) \(\+(.+?)\)\. Current stock: (.+?)\.$"):
      "تم توريد {0} (+{1}). المخزون الحالي {2}.",
  RegExp(r"^Estimate • (.+?)$"): "عرض السعر • {0}",
  RegExp(r"^Unit Price \((.+?)\)$"): "سعر الوحدة ({0})",
  RegExp(r"^Published Revision v(.+?) \((.+?)\)\.$"): "نُشرت النسخة {0} ({1}).",
  RegExp(r"^SERVICE • Qty (.+?)$"): "خدمة • الكمية {0}",
  RegExp(r"^PART • Qty (.+?)$"): "قطعة • الكمية {0}",
  RegExp(r"^Invoice & Handover • (.+?)$"): "الفاتورة والتسليم • {0}",
  RegExp(r"^Invoice (.+?) generated\.$"): "صدرت الفاتورة {0}.",
  RegExp(r"^Final Cost: (.+?)$"): "التكلفة النهائية — {0}",
  RegExp(r"^Recorded Local Payments \((.+?)\)$"):
      "الدفعات المحلية المسجلة ({0})",
  RegExp(r"^Amount \((.+?)\)$"): "المبلغ ({0})",
  RegExp(r"^Delivered to: (.+?)$"): "المستلم — {0}",
  RegExp(r"^Vehicle delivered to (.+?)\.$"): "سُلّمت المركبة إلى {0}.",
  RegExp(r"^Handover time: (.+?)$"): "وقت التسليم — {0}",
  RegExp(r"^Expires (.+?) at (.+?)\.$"): "ينتهي في {0} الساعة {1}.",
  RegExp(
    r"^Creates one invoice strictly from the order's persisted actual final cost \(discount fixed at 0\.00\)\.$",
  ): "تصدر فاتورة واحدة بالتكلفة النهائية المسجلة للأمر دون خصم.",
};
String? staffCopy(String value) {
  for (final template in _templates.entries) {
    final match = template.key.firstMatch(value);
    if (match == null) continue;
    return template.value.replaceAllMapped(RegExp(r'\{(\d+)\}'), (m) {
      final data = match[int.parse(m[1]!) + 1]!;
      if (RegExp(r'^(SO|INV|APT)-').hasMatch(data)) return '\u2066$data\u2069';
      return _ar[data] ?? data;
    });
  }
  return null;
}
