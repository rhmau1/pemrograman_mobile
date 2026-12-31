/// Converts an ISO 3166-1 alpha-2 country code (e.g. `ID`, `US`, `JP`)
/// into its corresponding Unicode flag emoji (e.g. `🇮🇩`, `🇺🇸`, `🇯🇵`).
String countryCodeToFlagEmoji(String? isoCountryCode) {
  if (isoCountryCode == null) return '';
  final normalized = isoCountryCode.trim().toUpperCase();
  if (normalized.length != 2) return '';

  final first = normalized.codeUnitAt(0);
  final second = normalized.codeUnitAt(1);
  if (first < 0x41 || first > 0x5A || second < 0x41 || second > 0x5A) {
    return '';
  }

  const regionalIndicatorOffset = 0x1F1E6 - 0x41;
  return String.fromCharCodes([
    first + regionalIndicatorOffset,
    second + regionalIndicatorOffset,
  ]);
}
