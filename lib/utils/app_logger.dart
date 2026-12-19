import 'package:matrix/matrix.dart';

/// Centrale logger voor Plusly.
///
/// Gebruikt dezelfde [Logs]-singleton als de Matrix-SDK, zodat alle regels
/// op één plek samenkomen en eenvoudig in tests opgevangen kunnen worden.
/// Gebruik deze logger in plaats van een lege `catch`: fouten worden zo
/// zichtbaar in de logs zonder de gebruiker onnodig een melding te tonen.
class AppLogger {
  const AppLogger._();

  static void debug(
    String message, [
    Object? error,
    StackTrace? stackTrace,
  ]) => Logs().d(message, error, stackTrace);

  static void info(String message) => Logs().i(message);

  static void warning(
    String message, [
    Object? error,
    StackTrace? stackTrace,
  ]) => Logs().w(message, error, stackTrace);

  static void error(
    String message,
    Object error, [
    StackTrace? stackTrace,
  ]) => Logs().e(message, error, stackTrace);
}
