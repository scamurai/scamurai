import 'package:flutter/material.dart';

import 'format.dart';
import 'strings.dart';
import 'theme.dart';

/// A large search field with a close button beside it, on a light panel.
/// Used by the inbox and conversation searches.
class SearchField extends StatelessWidget {
  /// Creates the field.
  const SearchField({
    super.key,
    required this.controller,
    required this.hint,
    required this.closeLabel,
    required this.onChanged,
    required this.onClose,
    this.autofocus = true,
  });

  /// Holds the typed text.
  final TextEditingController controller;

  /// Shown in the empty field.
  final String hint;

  /// Tooltip and screen-reader label of the close button.
  final String closeLabel;

  /// Called with the text on every change.
  final ValueChanged<String> onChanged;

  /// Called when the close button is tapped.
  final VoidCallback onClose;

  /// Opens the keyboard at once.
  final bool autofocus;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: TextField(
            controller: controller,
            autofocus: autofocus,
            textInputAction: TextInputAction.search,
            style: const TextStyle(fontSize: kBodyTextSize),
            decoration: InputDecoration(
              hintText: hint,
              prefixIcon: const Icon(Icons.search, size: 30),
              filled: true,
              fillColor: Colors.white,
            ),
            onChanged: onChanged,
          ),
        ),
        const SizedBox(width: 8),
        IconButton(
          icon: const Icon(Icons.close, size: 34),
          tooltip: closeLabel,
          constraints: const BoxConstraints(minWidth: 64, minHeight: 64),
          onPressed: onClose,
        ),
      ],
    );
  }
}

/// Background of the search panels.
const Color kSearchPanelColor = Color(0xFFF1F4FA);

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

/// A list row that opens something when tapped. A screen reader hears the
/// whole row as one button (all its texts together), not text by text.
class TappableRow extends StatelessWidget {
  /// Creates a row showing [child] that calls [onTap].
  const TappableRow({super.key, required this.onTap, required this.child});

  /// Called when the row is tapped.
  final VoidCallback onTap;

  /// The row's content.
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return MergeSemantics(
      child: Semantics(
        button: true,
        child: InkWell(onTap: onTap, child: child),
      ),
    );
  }
}

/// The spinning circle shown while something loads, announced as "loading"
/// by a screen reader.
class LoadingIndicator extends StatelessWidget {
  /// Creates the indicator.
  const LoadingIndicator({super.key});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: CircularProgressIndicator(
        semanticsLabel: Strings.of(context).loading,
      ),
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
