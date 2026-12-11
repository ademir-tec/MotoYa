enum AppMode { passenger, driver }

/// Peruvian mobile numbers have 9 digits and start with 9.
bool isValidPeruMobile(String digits) => RegExp(r'^9\d{8}$').hasMatch(digits);

/// Rules for the name drivers see (RN-75): 3 to 20 characters, no phone
/// numbers and no links. Offensive-word filtering happens on the server,
/// where the list can change without shipping a new app version.
String? validateName(String raw) {
  final alias = raw.trim();
  if (alias.length < 3) return 'Usa al menos 3 caracteres';
  if (alias.length > 20) return 'Usa como máximo 20 caracteres';
  if (!RegExp(r'^[\p{L}\p{N} _.-]+$', unicode: true).hasMatch(alias)) {
    return 'Usa solo letras, números, espacios, puntos o guiones';
  }
  if (RegExp(r'\d{6,}').hasMatch(alias.replaceAll(RegExp(r'[\s.-]'), ''))) {
    return 'No incluyas números de teléfono';
  }
  if (RegExp(
    r'(https?|www\.|\.com|\.pe)',
    caseSensitive: false,
  ).hasMatch(alias)) {
    return 'No incluyas enlaces';
  }
  return null;
}

/// Rules for the unique alias (RN-75): 3 to 20 characters written together,
/// starting with a letter; letters without accents, numbers, "_" and ".".
String? validateUsername(String raw) {
  final username = raw.trim();
  if (username.length < 3) return 'Usa al menos 3 caracteres';
  if (username.length > 20) return 'Usa como máximo 20 caracteres';
  if (username.contains(' ')) return 'Escríbelo todo junto, sin espacios';
  if (!RegExp(r'^[A-Za-z]').hasMatch(username)) {
    return 'Empieza con una letra';
  }
  if (!RegExp(r'^[A-Za-z0-9_.]+$').hasMatch(username)) {
    return 'Usa solo letras sin tilde, números, "_" o "."';
  }
  if (RegExp(r'\d{6,}').hasMatch(username)) {
    return 'No incluyas números de teléfono';
  }
  return null;
}

/// Two aliases are the same one whatever their capital letters.
String usernameKey(String username) => username.trim().toLowerCase();
