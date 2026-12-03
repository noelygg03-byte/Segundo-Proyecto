import 'package:intl/intl.dart';

final euroFormat = NumberFormat.currency(locale: 'es_ES', symbol: '€');
final dateFormat = DateFormat('d MMM yyyy', 'es_ES');
String euro(int cents) => euroFormat.format(cents / 100);
String dateLabel(String value) => dateFormat.format(DateTime.parse(value));
