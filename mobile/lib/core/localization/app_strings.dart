import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

@immutable
class AppStrings {
  const AppStrings(this.locale);

  final Locale locale;
  static const supportedLocales = <Locale>[
    Locale('en'),
    Locale('hi'),
    Locale('kn'),
    Locale('te'),
    Locale('ta'),
    Locale('ml'),
    Locale('mr'),
    Locale('bn'),
    Locale('gu'),
    Locale('pa'),
    Locale('ur'),
    Locale('es'),
    Locale('fr'),
  ];
  static const delegates = <LocalizationsDelegate<dynamic>>[
    _AppStringsDelegate(),
    ...GlobalMaterialLocalizations.delegates,
  ];

  static const _copy = <String, List<String>>{
    'home': [
      'Home',
      'होम',
      'ಮುಖಪುಟ',
      'హోమ్',
      'முகப்பு',
      'ഹോം',
      'मुख्यपृष्ठ',
      'হোম',
      'હોમ',
      'ਮੁੱਖ',
      'ہوم',
      'Inicio',
      'Accueil',
    ],
    'talk': [
      'Talk',
      'बात करें',
      'ಮಾತನಾಡಿ',
      'మాట్లాడండి',
      'பேசுங்கள்',
      'സംസാരിക്കുക',
      'बोला',
      'কথা বলুন',
      'વાત કરો',
      'ਗੱਲ ਕਰੋ',
      'بات کریں',
      'Hablar',
      'Parler',
    ],
    'memories': [
      'Memories',
      'यादें',
      'ನೆನಪುಗಳು',
      'జ్ఞాపకాలు',
      'நினைவுகள்',
      'ഓർമ്മകൾ',
      'आठवणी',
      'স্মৃতি',
      'યાદો',
      'ਯਾਦਾਂ',
      'یادیں',
      'Recuerdos',
      'Souvenirs',
    ],
    'settings': [
      'Settings',
      'सेटिंग्स',
      'ಸೆಟ್ಟಿಂಗ್‌ಗಳು',
      'సెట్టింగ్‌లు',
      'அமைப்புகள்',
      'ക്രമീകരണങ്ങൾ',
      'सेटिंग्ज',
      'সেটিংস',
      'સેટિંગ્સ',
      'ਸੈਟਿੰਗਾਂ',
      'ترتیبات',
      'Ajustes',
      'Réglages',
    ],
    'touch': [
      'Touch to Speak',
      'बोलने के लिए छुएँ',
      'ಮಾತನಾಡಲು ಸ್ಪರ್ಶಿಸಿ',
      'మాట్లాడటానికి తాకండి',
      'பேசத் தொடத் தட்டுங்கள்',
      'സംസാരിക്കാൻ തൊടുക',
      'बोलण्यासाठी स्पर्श करा',
      'কথা বলতে স্পর্শ করুন',
      'બોલવા માટે સ્પર્શ કરો',
      'ਬੋਲਣ ਲਈ ਛੂਹੋ',
      'بات کرنے کے لیے چھوئیں',
      'Toca para hablar',
      'Touchez pour parler',
    ],
    'thinking': [
      'Smriti is thinking…',
      'स्मृति सोच रही है…',
      'ಸ್ಮೃತಿ ಯೋಚಿಸುತ್ತಿದೆ…',
      'స్మృతి ఆలోచిస్తోంది…',
      'ஸ்மிருதி யோசிக்கிறது…',
      'സ്മൃതി ചിന്തിക്കുന്നു…',
      'स्मृती विचार करत आहे…',
      'স্মৃতি ভাবছে…',
      'સ્મૃતિ વિચારી રહી છે…',
      'ਸਮ੍ਰਿਤੀ ਸੋਚ ਰਹੀ ਹੈ…',
      'سمرتی سوچ رہی ہے…',
      'Smriti está pensando…',
      'Smriti réfléchit…',
    ],
    'listening': [
      'Listening…',
      'सुन रही है…',
      'ಕೇಳುತ್ತಿದೆ…',
      'వింటోంది…',
      'கேட்கிறது…',
      'കേൾക്കുന്നു…',
      'ऐकत आहे…',
      'শুনছে…',
      'સાંભળી રહી છે…',
      'ਸੁਣ ਰਹੀ ਹੈ…',
      'سن رہی ہے…',
      'Escuchando…',
      'À l’écoute…',
    ],
    'today': [
      'Today',
      'आज',
      'ಇಂದು',
      'ఈరోజు',
      'இன்று',
      'ഇന്ന്',
      'आज',
      'আজ',
      'આજે',
      'ਅੱਜ',
      'آج',
      'Hoy',
      'Aujourd’hui',
    ],
    'chat': [
      'Chat',
      'चैट',
      'ಚಾಟ್',
      'చాట్',
      'அரட்டை',
      'ചാറ്റ്',
      'गप्पा',
      'চ্যাট',
      'ચેટ',
      'ਚੈਟ',
      'چیٹ',
      'Chat',
      'Discussion'
    ],
    'contacts': [
      'My Contacts',
      'मेरे संपर्क',
      'ನನ್ನ ಸಂಪರ್ಕಗಳು',
      'నా పరిచయాలు',
      'என் தொடர்புகள்',
      'എന്റെ കോൺടാക്റ്റുകൾ',
      'माझे संपर्क',
      'আমার পরিচিতি',
      'મારા સંપર્કો',
      'ਮੇਰੇ ਸੰਪਰਕ',
      'میرے رابطے',
      'Mis contactos',
      'Mes contacts'
    ],
    'calendar': [
      'Calendar',
      'कैलेंडर',
      'ಕ್ಯಾಲೆಂಡರ್',
      'క్యాలెండర్',
      'நாட்காட்டி',
      'കലണ്ടർ',
      'दिनदर्शिका',
      'ক্যালেন্ডার',
      'કૅલેન્ડર',
      'ਕੈਲੰਡਰ',
      'کیلنڈر',
      'Calendario',
      'Calendrier'
    ],
    'reminders': [
      'Reminders',
      'रिमाइंडर',
      'ಜ್ಞಾಪನೆಗಳು',
      'రిమైండర్లు',
      'நினைவூட்டல்கள்',
      'ഓർമ്മപ്പെടുത്തലുകൾ',
      'स्मरणपत्रे',
      'অনুস্মারক',
      'રીમાઇન્ડર',
      'ਯਾਦ-ਦਿਹਾਨੀਆਂ',
      'یاددہانیاں',
      'Recordatorios',
      'Rappels'
    ],
    'photos': [
      'Photo Album',
      'फ़ोटो',
      'ಫೋಟೋಗಳು',
      'ఫోటోలు',
      'புகைப்படங்கள்',
      'ഫോട്ടോകൾ',
      'फोटो',
      'ছবি',
      'ફોટા',
      'ਤਸਵੀਰਾਂ',
      'تصاویر',
      'Fotos',
      'Photos'
    ],
  };

  String get(String key) {
    final values = _copy[key];
    final index = supportedLocales.indexWhere(
      (item) => item.languageCode == locale.languageCode,
    );
    return values == null ? key : values[index < 0 ? 0 : index];
  }

  static AppStrings of(BuildContext context) =>
      Localizations.of<AppStrings>(context, AppStrings)!;
}

class _AppStringsDelegate extends LocalizationsDelegate<AppStrings> {
  const _AppStringsDelegate();

  @override
  bool isSupported(Locale locale) => AppStrings.supportedLocales.any(
        (item) => item.languageCode == locale.languageCode,
      );
  @override
  Future<AppStrings> load(Locale locale) =>
      SynchronousFuture(AppStrings(locale));
  @override
  bool shouldReload(_AppStringsDelegate old) => false;
}
