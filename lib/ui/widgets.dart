import 'package:flutter/material.dart';

import 'format.dart';
import 'strings.dart';
import 'theme.dart';

/// The green "Known contact" label, the MVP's only trust label.
class KnownContactLabel extends StatelessWidget {
  /// Creates the label.
  const KnownContactLabel({super.key, this.onDark = false});

  /// Use white text, for showing the label on the app bar.
  final bool onDark;

  @override
  Widget build(BuildContext context) {
    final color = onDark ? Colors.white : kTrustedColor;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.verified_user, color: color, size: 22),
        const SizedBox(width: 6),
        Text(
          Strings.of(context).knownContact,
          style: TextStyle(
            fontSize: kMinTextSize,
            fontWeight: FontWeight.bold,
            color: color,
          ),
        ),
      ],
    );
  }
}

/// A contact name, or a phone number laid out left-to-right.
class SenderName extends StatelessWidget {
  /// Shows [contactName] if set, otherwise [address].
  const SenderName({
    super.key,
    required this.address,
    required this.contactName,
    this.style,
  });

  /// Phone number or sender ID.
  final String address;

  /// Saved contact name, or null.
  final String? contactName;

  /// Text style; defaults to the theme's titleMedium.
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    final name = contactName;
    final textStyle = style ?? Theme.of(context).textTheme.titleMedium;
    if (name != null) {
      return Text(name, style: textStyle, overflow: TextOverflow.ellipsis);
    }
    return Text(
      address,
      style: textStyle,
      overflow: TextOverflow.ellipsis,
      textDirection: isPhoneNumber(address) ? TextDirection.ltr : null,
    );
  }
}
