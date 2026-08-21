enum AuthProviderType {
  guest,
  email,
  google,
}

class AuthSession {
  final AuthProviderType provider;
  final String? email;

  const AuthSession.guest() : provider = AuthProviderType.guest, email = null;
  const AuthSession.email(this.email) : provider = AuthProviderType.email;
  const AuthSession.google({this.email}) : provider = AuthProviderType.google;

  bool get isGuest => provider == AuthProviderType.guest;

  String get label {
    switch (provider) {
      case AuthProviderType.guest:
        return 'Invitado';
      case AuthProviderType.email:
        return 'Email';
      case AuthProviderType.google:
        return 'Google';
    }
  }
}
