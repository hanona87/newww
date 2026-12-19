class AppStrings {
  const AppStrings(this.languageCode);

  final String languageCode;

  bool get isArabic => languageCode == 'ar';

  String get appTitle => isArabic ? 'مساعد الرؤية' : 'VisionAssist';
  String get assist => isArabic ? 'المساعدة المباشرة' : 'Live Assist';
  String get enroll => isArabic ? 'إضافة صورة' : 'Enroll';
  String get library => isArabic ? 'مكتبة التعرف' : 'Library';
  String get testLab => isArabic ? 'مختبر الاختبار' : 'Test Lab';
  String get language => isArabic ? 'English' : 'العربية';
  String get prototypeWarning => isArabic
      ? 'نموذج أولي غير معتمد للملاحة الآمنة.'
      : 'Prototype only; not a certified mobility aid.';
  String get modelMissing => isArabic
      ? 'ملف النموذج غير مثبت. أضف حزمة الذكاء الاصطناعي المعتمدة.'
      : 'Detector model is not installed. Add the verified AI artifact package.';
  String get cameraStart => isArabic ? 'تشغيل الكاميرا' : 'Start camera';
  String get stopCamera => isArabic ? 'إيقاف الكاميرا' : 'Stop camera';
  String get assistStart => isArabic ? 'بدء المساعدة' : 'Start assist';
  String get assistStop => isArabic ? 'إيقاف المساعدة' : 'Stop assist';
  String get pickPhoto => isArabic ? 'اختيار صورة' : 'Choose photo';
  String get pickPhotos => isArabic ? 'اختيار صور' : 'Choose photos';
  String get takePhoto => isArabic ? 'التقاط صورة' : 'Take photo';
  String get name => isArabic ? 'الاسم' : 'Name';
  String get person => isArabic ? 'شخص' : 'Person';
  String get object => isArabic ? 'غرض' : 'Object';
  String get consent => isArabic
      ? 'أؤكد موافقة الشخص على تخزين صورته محليًا.'
      : 'I confirm the person consented to local photo storage.';
  String get save => isArabic ? 'حفظ محليًا' : 'Save locally';
  String get saveBuildEmbedding => isArabic
      ? 'حفظ وإنشاء التضمين'
      : 'Save & build embedding';
  String get emptyLibrary =>
      isArabic ? 'لا توجد عناصر محفوظة.' : 'No enrolled items yet.';
  String get delete => isArabic ? 'حذف' : 'Delete';
  String get connectMock => isArabic ? 'اتصال المحاكاة' : 'Connect mock device';
  String get disconnectMock =>
      isArabic ? 'قطع الاتصال التجريبي' : 'Disconnect mock device';
  String get nearSensor => isArabic ? 'محاكاة مسافة ٤٠ سم' : 'Simulate 40 cm';
  String get farSensor => isArabic ? 'محاكاة مسافة ٨٠ سم' : 'Simulate 80 cm';
  String get vibration => isArabic ? 'اختبار الاهتزاز' : 'Test vibration';
  String get speakArabic => isArabic ? 'نطق عربي' : 'Speak Arabic';
  String get speakEnglish => isArabic ? 'نطق إنجليزي' : 'Speak English';
  String get simulated => isArabic ? 'محاكاة فقط' : 'Simulation only';
  String get noDetection => isArabic ? 'لم يُرصد شيء' : 'No detections';
  String get analyzeFrame => isArabic ? 'تحليل الإطار' : 'Analyze frame';
  String get modelReady => isArabic ? 'النموذج جاهز' : 'Model ready';
  String get loadDetector => isArabic ? 'تحميل كاشف الأجسام' : 'Load detector';
  String get obstacleDistance =>
      isArabic ? 'محاكاة مسافة العائق' : 'Simulated obstacle distance';
  String get lastAnnouncement => isArabic ? 'آخر إعلان' : 'Last announcement';
  String get sessionSaved => isArabic ? 'تم حفظ الحدث' : 'Event saved';
  String get settings => isArabic ? 'الإعدادات' : 'Settings';
  String get accessibility => isArabic ? 'إمكانية الوصول' : 'Accessibility';
  String get highContrast => isArabic ? 'تباين عالٍ' : 'High contrast';
  String get speechRate => isArabic ? 'سرعة النطق' : 'Speech rate';
  String get speechPitch => isArabic ? 'حدة الصوت' : 'Speech pitch';
  String get aiSettings =>
      isArabic ? 'إعدادات الذكاء الاصطناعي' : 'AI settings';
  String get detectionConfidence =>
      isArabic ? 'ثقة الكشف' : 'Detection confidence';
  String get nmsIou => isArabic ? 'عتبة NMS IoU' : 'NMS IoU threshold';
  String get personSimilarity =>
      isArabic ? 'تشابه الأشخاص' : 'Person similarity';
  String get objectSimilarity =>
      isArabic ? 'تشابه الأغراض' : 'Object similarity';
  String get warningDistance => isArabic ? 'مسافة التحذير' : 'Warning distance';
  String get criticalDistance => isArabic ? 'مسافة الخطر' : 'Critical distance';
  String get vibrationIntensity =>
      isArabic ? 'شدة الاهتزاز' : 'Vibration intensity';
  String get speechDebounce =>
      isArabic ? 'فترة تكرار الكلام' : 'Speech debounce';
  String get frameInterval =>
      isArabic ? 'تحليل كل إطار رقم N' : 'Analyze every Nth frame';
  String get clearPathSpeech =>
      isArabic ? 'إعلان المسار الخالي' : 'Announce clear path';
  String get experimentalOffByDefault => isArabic
      ? 'تجريبي، متوقف افتراضيًا'
      : 'Experimental; disabled by default';
  String get deviceStatus => isArabic ? 'حالة الجهاز' : 'Device status';
  String get bluetoothFirmwareLater => isArabic
      ? 'اقتران Bluetooth غير متاح حتى وصول العتاد والبرمجيات الثابتة.'
      : 'Bluetooth pairing is disabled until hardware and firmware arrive.';
  String get mockConnected =>
      isArabic ? 'جهاز تجريبي متصل' : 'Mock device connected';
  String get deviceConnected => isArabic ? 'جهاز متصل' : 'Device connected';
  String get deviceDisconnected => isArabic ? 'غير متصل' : 'Disconnected';
  String get deviceError => isArabic ? 'خطأ في الجهاز' : 'Device error';
  String get privacy => isArabic ? 'الخصوصية' : 'Privacy';
  String get activityLogging => isArabic ? 'تسجيل النشاط' : 'Activity logging';
  String get activityLoggingHint => isArabic
      ? 'يحفظ أحداث المساعدة محليًا للمراجعة. تُستثنى الصور والأسماء دائمًا.'
      : 'Stores assist events locally for review. Images and names are always excluded.';
  String get logs => isArabic ? 'السجلات' : 'Logs';
  String get clearGallery => isArabic ? 'مسح مكتبة التعرف' : 'Clear gallery';
  String get clearLogs =>
      isArabic ? 'مسح السجلات والاختبارات' : 'Clear logs and test reports';
  String get about => isArabic ? 'حول التطبيق' : 'About';
  String get modelVersion => isArabic ? 'إصدار النموذج' : 'Model version';
  String get modelNotInstalled =>
      isArabic ? 'لا يوجد نموذج مثبت' : 'No verified model installed';
  String get safetyNotice => isArabic
      ? 'نموذج تعليمي أولي غير معتمد. لا تعتمد عليه وحده للتنقل أو عبور الطريق.'
      : 'Educational prototype, not certified. Never rely on it alone for navigation or road crossing.';
  String get onboardingTitle =>
      isArabic ? 'مرحبًا بك في مساعد الرؤية' : 'Welcome to VisionAssist';
  String get onboardingPrivacy => isArabic
      ? 'تعمل الصور والنماذج محليًا. لا تُرفع صور الوجوه أو بيانات المكتبة إلى السحابة.'
      : 'Photos and models stay local. Face photos and gallery data are never uploaded.';
  String get cameraPermission =>
      isArabic ? 'إذن الكاميرا' : 'Camera permission';
  String get cameraPermissionContext => isArabic
      ? 'سيُطلب الإذن عند تشغيل الكاميرا فقط.'
      : 'Permission is requested only when you start the camera.';
  String get mockOnly => isArabic
      ? 'المختبر يحاكي الجهاز ولا يتصل بعتاد حقيقي.'
      : 'The lab simulates a device; no real hardware is connected.';
  String get nextToLive =>
      isArabic ? 'المتابعة إلى المساعدة المباشرة' : 'Continue to Live Assist';
  String get importModel =>
      isArabic ? 'استيراد حزمة Colab المعتمدة' : 'Import verified Colab ZIP';
  String get replaceModel =>
      isArabic ? 'استبدال النموذج' : 'Replace model';
  String get modelMissingCTA => isArabic
      ? 'النموذج غير مثبت. استورد حزمة اجتازت اختبار التكافؤ.'
      : 'Model missing. Import a parity-verified artifact ZIP.';
  String get repeatLast =>
      isArabic ? 'إعادة آخر إعلان' : 'Repeat last announcement';
  String get accuracy => isArabic ? 'الدقة' : 'Accuracy';
  String get testImages => isArabic ? 'صور الاختبار' : 'Test images';
  String get runEvaluation => isArabic ? 'تشغيل التقييم' : 'Run evaluation';
  String get exportReport => isArabic ? 'تصدير التقرير' : 'Export report';
  String get safeDistance => isArabic ? 'مسافة آمنة' : 'Safe distance';
  String get warning => isArabic ? 'تحذير' : 'Warning';
  String get critical => isArabic ? 'خطر' : 'Critical';
  String get testCaseExpected => isArabic ? 'الفئة المتوقعة' : 'Expected class';
  String get addTestImages =>
      isArabic ? 'إضافة صور اختبار مصنفة' : 'Add labeled test images';
}
