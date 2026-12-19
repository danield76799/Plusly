import 'package:matrix/matrix.dart';

/// Houdt bij welke berichten de gebruiker in de selectiemodus heeft gekozen.
///
/// De lijst blijft op chronologische volgorde staan, zodat acties die op de
/// geselecteerde events werken (kopiëren, doorsturen, verwijderen) steeds
/// dezelfde volgorde zien, ongeacht in welke volgorde er getikt is.
class ChatSelectionController {
  final List<Event> _events = [];

  /// Alleen-lezen weergave voor widgets buiten de controller.
  List<Event> get events => List.unmodifiable(_events);

  bool get isActive => _events.isNotEmpty;
  int get length => _events.length;

  bool contains(Event event) => _events.contains(event);

  /// Voegt een event toe of verwijdert het als het al geselecteerd was.
  void toggle(Event event) {
    if (_events.contains(event)) {
      _events.remove(event);
    } else {
      _events.add(event);
    }
    _sortChronologically();
  }

  void remove(Event event) => _events.remove(event);

  void add(Event event) {
    if (_events.contains(event)) return;
    _events.add(event);
    _sortChronologically();
  }

  void clear() => _events.clear();

  List<Event> snapshot() => List<Event>.of(_events);

  void _sortChronologically() {
    _events.sort((a, b) => a.originServerTs.compareTo(b.originServerTs));
  }
}
