import 'dart:ui' show ImageFilter;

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

/// The "Known contact" label, the MVP's only trust label.
class KnownContactLabel extends StatelessWidget {
  /// Creates the label.
  const KnownContactLabel({super.key});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Icon(Icons.verified_user, color: kTrustedColor, size: 22),
        const SizedBox(width: 5),
        Flexible(
          child: Text(
            Strings.of(context).knownContact,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: kMinTextSize,
              fontWeight: FontWeight.bold,
              color: kTrustedColor,
            ),
          ),
        ),
      ],
    );
  }
}

/// Frosted glass that floats over a list: what scrolls behind it shows
/// through, blurred.
class GlassPanel extends StatelessWidget {
  /// Creates the panel with corners of [radius] around [child].
  const GlassPanel({super.key, required this.radius, required this.child});

  /// Corner radius.
  final double radius;

  /// The panel's content.
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final shape = BorderRadius.circular(radius);
    return DecoratedBox(
      decoration: BoxDecoration(borderRadius: shape, boxShadow: kFloatShadow),
      child: ClipRRect(
        borderRadius: shape,
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
          child: DecoratedBox(
            decoration: BoxDecoration(
              // Mostly white, so text on the glass keeps its contrast.
              color: Colors.white.withValues(alpha: 0.86),
              borderRadius: shape,
              border: Border.all(color: kHairlineColor),
            ),
            child: Material(type: MaterialType.transparency, child: child),
          ),
        ),
      ),
    );
  }
}

/// A round glass button holding [child], an icon button such as
/// [BackButton] or [GlassIconButton.icon].
class GlassIconButton extends StatelessWidget {
  /// Wraps [child] in round glass.
  const GlassIconButton({super.key, required this.child});

  /// A round glass button showing [icon], read and shown as [label].
  GlassIconButton.icon({
    super.key,
    required IconData icon,
    required String label,
    required VoidCallback? onPressed,
  }) : child = IconButton(
         icon: Icon(icon, size: 32, color: kTextColor),
         tooltip: label,
         constraints: const BoxConstraints.tightFor(width: 64, height: 64),
         onPressed: onPressed,
       );

  /// The button.
  final Widget child;

  @override
  Widget build(BuildContext context) => GlassPanel(
    radius: 32,
    child: SizedBox.square(dimension: 64, child: Center(child: child)),
  );
}

/// The search button of a list: a magnifier and [label] on glass.
class SearchPill extends StatelessWidget {
  /// Creates the button.
  const SearchPill({super.key, required this.label, required this.onTap});

  /// The word shown, also read by a screen reader.
  final String label;

  /// Opens the search.
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => GlassPanel(
    radius: 32,
    child: TappableRow(
      onTap: onTap,
      child: Container(
        height: 64,
        padding: const EdgeInsets.symmetric(horizontal: 18),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.search, size: 30, color: kTextColor),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: kBodyTextSize,
                  color: kTextColor,
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// The first letter of a contact's name on blue, or a person on grey for
/// anyone who is not a contact. Decorative: the name beside it says who.
class ContactAvatar extends StatelessWidget {
  /// Creates the picture for [contactName], [size] across.
  const ContactAvatar({super.key, required this.contactName, this.size = 60});

  /// Saved contact name, or null.
  final String? contactName;

  /// Width and height.
  final double size;

  @override
  Widget build(BuildContext context) {
    final name = contactName;
    final known = name != null && name.isNotEmpty;
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: known
                ? const [Color(0xFF7791CF), Color(0xFF4A56A3)]
                : const [Color(0xFF9A9CA8), Color(0xFF6D6F7C)],
          ),
        ),
        child: known
            ? Text(
                name.characters.first,
                style: TextStyle(
                  fontSize: size * 0.45,
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                  height: 1.1,
                ),
              )
            : Icon(Icons.person, size: size * 0.62, color: Colors.white),
      ),
    );
  }
}

/// A large rounded button floating over a list, such as "new message".
class FloatingPillButton extends StatelessWidget {
  /// Creates the button showing [icon] and [label].
  const FloatingPillButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onPressed,
  });

  /// Shown before [label].
  final IconData icon;

  /// What the button does.
  final String label;

  /// Called when tapped.
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(kButtonRadius),
      boxShadow: kFloatShadow,
    ),
    child: FilledButton.icon(
      onPressed: onPressed,
      icon: Icon(icon, size: 28),
      label: Text(label),
    ),
  );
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
