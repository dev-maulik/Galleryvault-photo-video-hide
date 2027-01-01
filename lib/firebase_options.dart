import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;

/// Explicit Firebase configuration derived from android/app/google-services.json
/// and ios/Runner/GoogleService-Info.plist for project `gallery-vault-2b178`.
class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform {
    if (kIsWeb) {
      throw UnsupportedError(
        'DefaultFirebaseOptions are not configured for web.',
      );
    }
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return android;
      case TargetPlatform.iOS:
        return ios;
      default:
        throw UnsupportedError(
          'DefaultFirebaseOptions are not supported for this platform.',
        );
    }
  }

  static const FirebaseOptions android = FirebaseOptions(
    apiKey: 'AIzaSyDT-hJUNwTJIJrhXgeTfks_fjTNtOwiEQE',
    appId: '1:541062515729:android:78bae7bead88d0a305f5b0',
    messagingSenderId: '541062515729',
    projectId: 'gallery-vault-2b178',
    storageBucket: 'gallery-vault-2b178.firebasestorage.app',
  );

  static const FirebaseOptions ios = FirebaseOptions(
    apiKey: 'AIzaSyAkZEaeW0-CXlWu6dSs6WltnTO4yum1AuA',
    appId: '1:541062515729:ios:a5d0ce2fbd7ab5cb05f5b0',
    messagingSenderId: '541062515729',
    projectId: 'gallery-vault-2b178',
    storageBucket: 'gallery-vault-2b178.firebasestorage.app',
    iosBundleId: 'com.hiddenbox.galleryvault',
  );
}
