import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:flutter/foundation.dart' show kIsWeb;

class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform {
    if (kIsWeb) {
      return web;
    }
    throw UnsupportedError(
      'DefaultFirebaseOptions are currently configured for Web only.',
    );
  }

  static const FirebaseOptions web = FirebaseOptions(
    apiKey: 'AIzaSyDLLVFsEtXGBbShpU63E68N8LuGtFPAjKo',
    appId: '1:793980264330:web:932f94d811aeba10ab7273',
    messagingSenderId: '793980264330',
    projectId: 'shoproll-38fd4',
    authDomain: 'shoproll-38fd4.firebaseapp.com',
    storageBucket: 'shoproll-38fd4.firebasestorage.app',
  );
}
