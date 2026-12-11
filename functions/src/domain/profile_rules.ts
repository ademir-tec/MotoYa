

// RN-75: the passenger's name and unique alias. The app runs the same
// checks to answer fast; these are the ones that count.

/** Aliases nobody can take: they would look like the company. */
export const reservedUsernames = new Set([
  'motoya',
  'soporte',
  'support',
  'admin',
  'administrador',
  'administracion',
  'moderador',
  'ayuda',
  'oficial',
]);

/**
 * Words a name cannot contain. Short on purpose: support can suspend what
 * slips through (RN-42). Compared word by word, without accents, so
 * "Computadora" does not match "puta".
 */
export const offensiveWords = new Set([
  'puta',
  'puto',
  'mierda',
  'cojudo',
  'cojuda',
  'conchatumadre',
  'ctm',
  'pendejo',
  'pendeja',
  'huevon',
  'huevona',
  'cabron',
  'maricon',
  'verga',
  'pinga',
  'carajo',
]);

/** Avatar ids are short lowercase names like "llama" (RN-73). */
export const avatarPattern = /^[a-z][a-z0-9_]{1,23}$/;

export function withoutAccents(text: string): string {
  return text.normalize('NFD').replace(/\p{M}/gu, '');
}

/** Two aliases are the same one whatever their capital letters. */
export function usernameKey(username: string): string {
  return username.trim().toLowerCase();
}

/** Why [raw] cannot be a name, or null when it can. */
export function nameProblem(raw: string): string | null {
  const name = raw.trim();
  if (name.length < 3) return 'Usa al menos 3 caracteres';
  if (name.length > 20) return 'Usa como máximo 20 caracteres';
  if (!/^[\p{L}\p{N} _.-]+$/u.test(name)) {
    return 'Usa solo letras, números, espacios, puntos o guiones';
  }
  if (/\d{6,}/.test(name.replace(/[\s.-]/g, ''))) {
    return 'No incluyas números de teléfono';
  }
  if (/(https?|www\.|\.com|\.pe)/i.test(name)) return 'No incluyas enlaces';
  const words = withoutAccents(name).toLowerCase().split(/[^a-z0-9]+/);
  if (words.some((w) => offensiveWords.has(w))) {
    return 'Ese nombre no está permitido';
  }
  return null;
}

/** Why [raw] cannot be an alias, or null when it can. */
export function usernameProblem(raw: string): string | null {
  const username = raw.trim();
  if (username.length < 3) return 'Usa al menos 3 caracteres';
  if (username.length > 20) return 'Usa como máximo 20 caracteres';
  if (username.includes(' ')) return 'Escríbelo todo junto, sin espacios';
  if (!/^[A-Za-z]/.test(username)) return 'Empieza con una letra';
  if (!/^[A-Za-z0-9_.]+$/.test(username)) {
    return 'Usa solo letras sin tilde, números, "_" o "."';
  }
  if (/\d{6,}/.test(username)) return 'No incluyas números de teléfono';
  const key = usernameKey(username);
  if (reservedUsernames.has(key) || offensiveWords.has(key)) {
    return 'Ese alias no está permitido';
  }
  return null;
}

export function isAvatarId(id: unknown): id is string {
  return typeof id === 'string' && avatarPattern.test(id);
}
