import 'package:flutter/services.dart';

/// Formats card number by inserting spaces every 4 digits
class CardNumberFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    // Remove all non-digit characters
    final digits = newValue.text.replaceAll(RegExp(r'\D'), '');

    // Limit to 16 digits
    final limitedDigits = digits.length > 16 ? digits.substring(0, 16) : digits;

    // Group by 4 digits with spaces
    final formatted = _groupDigits(limitedDigits);

    return TextEditingValue(
      text: formatted,
      selection: TextSelection.collapsed(offset: formatted.length),
    );
  }

  String _groupDigits(String digits) {
    if (digits.isEmpty) return '';
    return digits.replaceAllMapped(
      RegExp(r'.{1,4}'),
      (match) => '${match.group(0)} ',
    ).trimRight();
  }
}
