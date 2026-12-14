import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';

import '../firebase_options.dart';

/// Lightweight, platform-independent representation of a signed-in FrozenGuard user.
class AppAuthUser {
  const AppAuthUser({
    required this.uid,
    this.email,
    this.displayName,
    this.photoUrl,
  });

  final String uid;
  final String? email;
  final String? displayName;
  final String? photoUrl;

  factory AppAuthUser.fromFirebaseUser(User user) {
    return AppAuthUser(
      uid: user.uid,
      email: user.email,
      displayName: user.displayName,
      photoUrl: user.photoURL,
    );
  }

  String get friendlyLabel {
    if (displayName != null && displayName!.trim().isNotEmpty) {
      return displayName!.trim();
    }
    if (email != null && email!.trim().isNotEmpty) {
      return email!.trim();
    }
    return 'Operator';
  }
}

abstract class AuthGateway {
  Stream<AppAuthUser?> get authStateChanges;
  AppAuthUser? get currentUser;

  Future<AppAuthUser?> signInWithEmail({
    required String email,
    required String password,
  });

  Future<AppAuthUser?> registerWithEmail({
    required String email,
    required String password,
    String? displayName,
  });

  Future<AppAuthUser?> signInWithGoogle();

  Future<void> sendPasswordResetEmail(String email);

  Future<void> signOut();
}

/// Production Firebase Authentication service supporting:
/// 1. Email & Password Sign-In / Registration / Password Reset
/// 2. Google Sign-In (`google_sign_in` 7.x on Android/iOS + `signInWithPopup` on Web)
class FirebaseAuthService implements AuthGateway {
  FirebaseAuthService({FirebaseAuth? auth})
    : _auth = auth ?? FirebaseAuth.instance;

  final FirebaseAuth _auth;
  static Future<void>? _googleInitFuture;

  Future<void> _ensureGoogleSignInInitialized() {
    if (kIsWeb) return Future<void>.value();
    return _googleInitFuture ??= GoogleSignIn.instance.initialize(
      serverClientId: defaultTargetPlatform == TargetPlatform.android
          ? DefaultFirebaseOptions.webClientId
          : null,
    );
  }

  @override
  Stream<AppAuthUser?> get authStateChanges => _auth.authStateChanges().map(
    (user) => user == null ? null : AppAuthUser.fromFirebaseUser(user),
  );

  @override
  AppAuthUser? get currentUser {
    final user = _auth.currentUser;
    return user == null ? null : AppAuthUser.fromFirebaseUser(user);
  }

  @override
  Future<AppAuthUser?> signInWithEmail({
    required String email,
    required String password,
  }) async {
    final credential = await _auth.signInWithEmailAndPassword(
      email: email.trim(),
      password: password,
    );
    final user = credential.user;
    return user == null ? null : AppAuthUser.fromFirebaseUser(user);
  }

  @override
  Future<AppAuthUser?> registerWithEmail({
    required String email,
    required String password,
    String? displayName,
  }) async {
    final credential = await _auth.createUserWithEmailAndPassword(
      email: email.trim(),
      password: password,
    );
    User? user = credential.user;
    if (user != null && displayName != null && displayName.trim().isNotEmpty) {
      await user.updateDisplayName(displayName.trim());
      await user.reload();
      user = _auth.currentUser ?? user;
    }
    return user == null ? null : AppAuthUser.fromFirebaseUser(user);
  }

  @override
  Future<AppAuthUser?> signInWithGoogle() async {
    if (kIsWeb) {
      // Web uses Firebase popup to avoid DWDS hangs and manual web client ID tags
      final provider = GoogleAuthProvider();
      final credential = await _auth.signInWithPopup(provider);
      final user = credential.user;
      return user == null ? null : AppAuthUser.fromFirebaseUser(user);
    }

    if (defaultTargetPlatform != TargetPlatform.android &&
        defaultTargetPlatform != TargetPlatform.iOS) {
      throw FirebaseAuthException(
        code: 'unsupported-platform',
        message:
            'Google Sign-In is supported on Android, iOS, and Web. Use Email/Password on desktop.',
      );
    }

    await _ensureGoogleSignInInitialized();
    final GoogleSignInAccount googleUser =
        await GoogleSignIn.instance.authenticate();
    final GoogleSignInAuthentication googleAuth = googleUser.authentication;

    final AuthCredential credential = GoogleAuthProvider.credential(
      idToken: googleAuth.idToken,
    );

    final userCredential = await _auth.signInWithCredential(credential);
    final user = userCredential.user;
    return user == null ? null : AppAuthUser.fromFirebaseUser(user);
  }

  @override
  Future<void> sendPasswordResetEmail(String email) async {
    await _auth.sendPasswordResetEmail(email: email.trim());
  }

  @override
  Future<void> signOut() async {
    if (!kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.android ||
            defaultTargetPlatform == TargetPlatform.iOS)) {
      try {
        await _ensureGoogleSignInInitialized();
        await GoogleSignIn.instance.signOut();
      } catch (e) {
        debugPrint('GoogleSignIn signOut warning: $e');
      }
    }
    await _auth.signOut();
  }
}
