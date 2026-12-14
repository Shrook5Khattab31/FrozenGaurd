import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;

/// Platform-specific Firebase options generated for `frozenguard-egypt-247`.
class DefaultFirebaseOptions {
  static const String webClientId =
      '281298037837-7tphtcuosibh4o9u230f70gof3njnifq.apps.googleusercontent.com';

  static FirebaseOptions get currentPlatform {
    if (kIsWeb) {
      return web;
    }
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return android;
      case TargetPlatform.windows:
      case TargetPlatform.linux:
      case TargetPlatform.macOS:
        return web;
      case TargetPlatform.iOS:
        throw UnsupportedError(
          'DefaultFirebaseOptions have not been configured for iOS.',
        );
      default:
        throw UnsupportedError(
          'DefaultFirebaseOptions are not supported for this platform.',
        );
    }
  }

  static const FirebaseOptions web = FirebaseOptions(
    apiKey: 'AIzaSyB6yuAMcNAiTMN0IMXnlU3PddhBddse48E',
    appId: '1:281298037837:web:098b69e189fa680f8a0004',
    messagingSenderId: '281298037837',
    projectId: 'frozenguard-egypt-247',
    authDomain: 'frozenguard-egypt-247.firebaseapp.com',
    storageBucket: 'frozenguard-egypt-247.firebasestorage.app',
  );

  static const FirebaseOptions android = FirebaseOptions(
    apiKey: 'AIzaSyCrnXCy1DVS3CkOkhBEszwToNo6yRpIAkw',
    appId: '1:281298037837:android:8685a8fff4c5f1178a0004',
    messagingSenderId: '281298037837',
    projectId: 'frozenguard-egypt-247',
    storageBucket: 'frozenguard-egypt-247.firebasestorage.app',
  );
}
