/// Form validators shared by both apps. Messages in Spanish (Chile).
abstract final class KuuValidators {
  static final _email = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

  static String? email(String? v) {
    final s = v?.trim() ?? '';
    if (s.isEmpty) return 'Ingresa tu correo';
    if (!_email.hasMatch(s)) return 'Correo no válido';
    return null;
  }

  static String? password(String? v) {
    if (v == null || v.isEmpty) return 'Ingresa tu contraseña';
    return null;
  }

  static String? Function(String?) confirm(String Function() original) =>
      (v) => v == original() ? null : 'Las contraseñas no coinciden';

  static String? required(String? v, [String field = 'este campo']) =>
      (v?.trim().isEmpty ?? true) ? 'Completa $field' : null;
}
