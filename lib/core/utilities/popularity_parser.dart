import 'package:intl/intl.dart';

/// Parses and formats popularity quantities supporting plain integers
/// (e.g. `1250000`, `1,250,000`) and shorthand suffixes (`1.25M`, `500K`, `2B`).
/// Numbers are always stored in full as integers.
class PopularityParser {
  PopularityParser._();

  static final RegExp _pattern = RegExp(
    r'^\s*([+-]?\d+(?:\.\d+)?)\s*([kKmMbB]?)\s*$',
  );

  static final NumberFormat _fullFormatter = NumberFormat('#,##0', 'en_US');

  /// Parses [input] into a full integer value, or returns `null` if invalid.
  static int? tryParse(String? input) {
    if (input == null) return null;
    final cleaned = input.replaceAll(',', '').trim();
    if (cleaned.isEmpty) return null;

    final match = _pattern.firstMatch(cleaned);
    if (match == null) return null;

    final base = double.tryParse(match.group(1)!);
    if (base == null || !base.isFinite) return null;

    final suffix = match.group(2)!.toUpperCase();
    final multiplier = switch (suffix) {
      'K' => 1000.0,
      'M' => 1000000.0,
      'B' => 1000000000.0,
      _ => 1.0,
    };

    return (base * multiplier).round();
  }

  static int parse(String input) {
    final result = tryParse(input);
    if (result == null) {
      throw FormatException('Invalid popularity quantity: "$input"');
    }
    return result;
  }

  /// Formats a full integer with commas, e.g. `1,250,000`.
  static String formatFull(int value) => _fullFormatter.format(value);

  /// Formats a compact human-readable label, e.g. `1.25M`, `500K`, `850`.
  static String formatCompact(int value) {
    final abs = value.abs();
    final sign = value < 0 ? '-' : '';
    if (abs >= 1000000000) {
      return '$sign${_trimDecimal(abs / 1000000000)}B';
    }
    if (abs >= 1000000) {
      return '$sign${_trimDecimal(abs / 1000000)}M';
    }
    if (abs >= 1000) {
      return '$sign${_trimDecimal(abs / 1000)}K';
    }
    return '$value';
  }

  static String _trimDecimal(double n) {
    final fixed = n.toStringAsFixed(2);
    return fixed
        .replaceFirst(RegExp(r'0+$'), '')
        .replaceFirst(RegExp(r'\.$'), '');
  }
}
