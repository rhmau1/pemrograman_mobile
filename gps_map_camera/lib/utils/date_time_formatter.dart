import 'package:intl/intl.dart';

/// Formats date/time values according to the PRD watermark specification.
///
/// Example output: `Wednesday, 11/11/2026 03:56 PM GMT +07:00`
class WatermarkDateFormatter {
  WatermarkDateFormatter._();

  static final DateFormat _dateTimeFormat = DateFormat(
    'EEEE, dd/MM/yyyy hh:mm a',
    'en_US',
  );

  static String format(DateTime dateTime) {
    final base = _dateTimeFormat.format(dateTime);
    final offset = formatGmtOffset(dateTime.timeZoneOffset);
    return '$base $offset';
  }

  static String formatGmtOffset(Duration offset) {
    final sign = offset.isNegative ? '-' : '+';
    final totalMinutes = offset.inMinutes.abs();
    final hours = (totalMinutes ~/ 60).toString().padLeft(2, '0');
    final minutes = (totalMinutes % 60).toString().padLeft(2, '0');
    return 'GMT $sign$hours:$minutes';
  }

  /// EXIF timestamp format: `yyyy:MM:dd HH:mm:ss`.
  static String formatExifTimestamp(DateTime dateTime) {
    final y = dateTime.year.toString().padLeft(4, '0');
    final m = dateTime.month.toString().padLeft(2, '0');
    final d = dateTime.day.toString().padLeft(2, '0');
    final hh = dateTime.hour.toString().padLeft(2, '0');
    final mm = dateTime.minute.toString().padLeft(2, '0');
    final ss = dateTime.second.toString().padLeft(2, '0');
    return '$y:$m:$d $hh:$mm:$ss';
  }

  static String formatExifGpsDate(DateTime utcDateTime) {
    final y = utcDateTime.year.toString().padLeft(4, '0');
    final m = utcDateTime.month.toString().padLeft(2, '0');
    final d = utcDateTime.day.toString().padLeft(2, '0');
    return '$y:$m:$d';
  }

  static String formatExifGpsTime(DateTime utcDateTime) {
    final hh = utcDateTime.hour.toString().padLeft(2, '0');
    final mm = utcDateTime.minute.toString().padLeft(2, '0');
    final ss = utcDateTime.second.toString().padLeft(2, '0');
    return '$hh:$mm:$ss';
  }
}
