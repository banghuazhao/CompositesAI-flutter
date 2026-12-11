/// A numeric output from a calculator report attached to a user turn.
class ChatCalculatorQuantity {
  const ChatCalculatorQuantity({
    required this.label,
    required this.value,
    required this.unit,
  });

  final String label;
  final String value;
  final String unit;

  Map<String, String> toJson() => {
        'label': label,
        'value': value,
        'unit': unit,
      };

  static List<ChatCalculatorQuantity> listFromJson(Object? payload) {
    if (payload is! List) return const [];
    return List.unmodifiable([
      for (final entry in payload)
        if (entry
            case {
              'label': final String label,
              'value': final String value,
              'unit': final String unit,
            }
            when label.trim().isNotEmpty &&
                double.tryParse(value)?.isFinite == true)
          ChatCalculatorQuantity(label: label, value: value, unit: unit),
    ]);
  }
}
