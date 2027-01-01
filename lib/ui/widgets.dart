import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../sms/message_repository.dart';
import 'format.dart';
import 'highlight.dart';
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
              prefixIcon: const Icon(Icons.search, size: kFieldIconSize),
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

/// How far a delivered message can be trusted, as its [TrustLabel] says it.
/// Blue is only for senders the user can trust: a checked message can still
/// be a scam, so it must not look as safe as they do.
enum TrustLevel {
  /// The sender is saved in the phone's contacts.
  knownContact(Icons.verified_user, kTrustedColor),

  /// The sender is on a list of trusted senders.
  trustedSender(Icons.verified, kTrustedColor),

  /// The sender is unknown, but the message passed the checks.
  checked(Icons.done, kQuietTextColor),

  /// Nothing is known about the sender.
  unknownSender(Icons.help_outline, kQuietTextColor);

  const TrustLevel(this._icon, this._color);

  final IconData _icon;
  final Color _color;

  String _text(Strings strings) => switch (this) {
    knownContact => strings.knownContact,
    trustedSender => strings.trustedSender,
    checked => strings.checkedMessage,
    unknownSender => strings.unknownSender,
  };
}

/// The trust label of a message: an icon and a few words. Each [TrustLevel]
/// has its own icon and words, so it does not rely on colour alone.
class TrustLabel extends StatelessWidget {
  /// Creates the label for [level].
  const TrustLabel(this.level, {super.key});

  /// What the label says.
  final TrustLevel level;

  @override
  Widget build(BuildContext context) {
    // With the phone's largest text the label may not fit: it then gets a
    // little smaller, so that no word of it is ever cut off.
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(level._icon, color: level._color, size: 22),
          const SizedBox(width: 5),
          Text(
            level._text(Strings.of(context)),
            style: TextStyle(
              fontSize: kMinTextSize,
              fontWeight: FontWeight.bold,
              color: level._color,
            ),
          ),
        ],
      ),
    );
  }
}

/// A rounded white panel that floats over a list on a soft shadow.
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
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: shape,
            border: Border.all(color: kHairlineColor),
          ),
          child: Material(type: MaterialType.transparency, child: child),
        ),
      ),
    );
  }
}

/// A round floating button that answers a tap anywhere in its circle.
class GlassIconButton extends StatelessWidget {
  /// The back button of a screen.
  GlassIconButton.back({super.key})
    : child = BackButton(
        color: kTextColor,
        style: IconButton.styleFrom(fixedSize: const Size.square(64)),
      );

  /// A round floating button showing [icon], read and shown as [label].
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

/// The search button of a list: a magnifier and [label] on a panel.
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
  const ContactAvatar({
    super.key,
    required this.contactName,
    this.size = 60,
    this.icon,
  });

  /// Saved contact name, or null.
  final String? contactName;

  /// Shown on blue instead of a letter, such as a dial pad for a typed
  /// number; null shows the letter or the person.
  final IconData? icon;

  /// Width and height.
  final double size;

  @override
  Widget build(BuildContext context) {
    final name = contactName;
    final icon = this.icon;
    final known = icon != null || (name != null && name.isNotEmpty);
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
        child: icon != null
            ? Icon(icon, size: size * 0.55, color: Colors.white)
            : known
            ? Text(
                name!.characters.first,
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

/// What a list shows when it has nothing in it: a large grey icon and a
/// sentence saying why, in the middle of the space.
class EmptyState extends StatelessWidget {
  /// Creates the empty state showing [icon] and [message].
  const EmptyState({super.key, required this.icon, required this.message});

  /// A picture of what is missing; decorative.
  final IconData icon;

  /// Says that nothing is here, and why.
  final String message;

  @override
  Widget build(BuildContext context) => Center(
    // Scrolls when the keyboard or a small phone leaves too little room.
    child: SingleChildScrollView(
      primary: false,
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ExcludeSemantics(child: Icon(icon, size: 72, color: kQuietTextColor)),
          const SizedBox(height: 16),
          Text(
            message,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: kBodyTextSize,
              height: 1.35,
              color: kQuietTextColor,
            ),
          ),
        ],
      ),
    ),
  );
}

/// How a [MessageBanner] looks: a problem, or something to know.
enum BannerTone {
  /// Something went wrong or was refused: dark red on light red.
  error,

  /// Something worth knowing: blue on light blue.
  info,
}

/// A rounded box with an icon and a sentence, for something the user must
/// notice: an error, or a short note. A screen reader announces it when it
/// appears.
class MessageBanner extends StatelessWidget {
  /// Creates the banner saying [message].
  const MessageBanner({
    super.key,
    required this.message,
    this.tone = BannerTone.info,
  });

  /// What to say.
  final String message;

  /// Error or information.
  final BannerTone tone;

  @override
  Widget build(BuildContext context) {
    final error = tone == BannerTone.error;
    final color = error ? kErrorColor : kPrimaryColor;
    return Semantics(
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: error ? kErrorBackgroundColor : kInfoBackgroundColor,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: color, width: 1.5),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(error ? Icons.error : Icons.info, color: color, size: 30),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                message,
                style: TextStyle(
                  fontSize: kBodyTextSize,
                  height: 1.35,
                  fontWeight: FontWeight.bold,
                  color: color,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A bold heading over a group of list rows, such as search results.
class SectionHeading extends StatelessWidget {
  /// Creates the heading saying [text].
  const SectionHeading(this.text, {super.key});

  /// The heading.
  final String text;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    color: kSectionHeadingColor,
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
    child: Semantics(
      header: true,
      child: Text(
        text,
        style: const TextStyle(
          fontSize: kMinTextSize,
          fontWeight: FontWeight.bold,
          color: kTextColor,
        ),
      ),
    ),
  );
}

/// The top of a screen: a large title on the white page, with an optional
/// round glass back button before it and a control after it, such as the
/// search button.
class LargeTitleHeader extends StatelessWidget {
  /// Creates the header saying [title].
  const LargeTitleHeader({
    super.key,
    required this.title,
    this.showBack = false,
    this.trailing,
  });

  /// The screen's name, read as a heading.
  final String title;

  /// Shows a back button at the reading start.
  final bool showBack;

  /// Shown at the reading end, or nothing.
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final trailing = this.trailing;
    return Padding(
      padding: EdgeInsetsDirectional.fromSTEB(showBack ? 14 : 20, 14, 16, 8),
      child: Row(
        children: [
          if (showBack) ...[GlassIconButton.back(), const SizedBox(width: 14)],
          Expanded(
            child: Semantics(
              header: true,
              // A screen reader says this name when the screen opens.
              namesRoute: true,
              // With large text the title shrinks instead of breaking a word.
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: AlignmentDirectional.centerStart,
                child: Text(
                  title,
                  style: Theme.of(context).textTheme.headlineMedium,
                ),
              ),
            ),
          ),
          if (trailing != null) ...[const SizedBox(width: 4), trailing],
        ],
      ),
    );
  }
}

/// A name with a time or date across from it. Where there is no room for
/// both, such as with very large text on a small phone, the time goes under
/// the name.
class TitleWithTime extends StatelessWidget {
  /// Creates the line.
  const TitleWithTime({super.key, required this.title, required this.time});

  /// Usually a [SenderName].
  final Widget title;

  /// When, usually a [Text] of [kMinTextSize].
  final Widget time;

  @override
  Widget build(BuildContext context) {
    // The longest date, such as 23.12.26, and a little of the name.
    const letters = 8.5;
    final letter = MediaQuery.textScalerOf(context).scale(kMinTextSize);
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < letter * letters) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [title, time],
          );
        }
        return Row(
          children: [
            Expanded(
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: title,
              ),
            ),
            const SizedBox(width: 6),
            time,
          ],
        );
      },
    );
  }
}

/// A row about one person: their picture, then [title] and the lines under
/// it. The line under the row starts at the text, so the pictures stand in
/// a clean column. Tapping it calls [onTap].
class PersonRow extends StatelessWidget {
  /// Creates the row.
  const PersonRow({
    super.key,
    required this.avatar,
    required this.title,
    this.trailing,
    this.lines = const [],
    required this.onTap,
  });

  /// Usually a [ContactAvatar].
  final Widget avatar;

  /// The name or number, usually a [SenderName].
  final Widget title;

  /// Shown across from [title], such as the time; or nothing.
  final Widget? trailing;

  /// Shown under [title].
  final List<Widget> lines;

  /// Called when the row is tapped.
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final trailing = this.trailing;
    return TappableRow(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsetsDirectional.only(start: 16),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(padding: const EdgeInsets.only(top: 14), child: avatar),
            const SizedBox(width: 14),
            Expanded(
              child: Container(
                padding: const EdgeInsetsDirectional.fromSTEB(0, 12, 16, 14),
                decoration: const BoxDecoration(
                  border: Border(bottom: BorderSide(color: kHairlineColor)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (trailing == null)
                      title
                    else
                      TitleWithTime(title: title, time: trailing),
                    ...lines,
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The one big button of a first-run screen: full width, extra tall, with
/// extra large text, floating on a soft shadow.
class HeroButton extends StatelessWidget {
  /// Creates the button saying [label].
  const HeroButton({super.key, required this.label, required this.onPressed});

  /// What the button does.
  final String label;

  /// Called when tapped; null shows it greyed out.
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(kHeroButtonHeight / 2),
      boxShadow: onPressed == null ? null : kFloatShadow,
    ),
    child: SizedBox(
      height: kHeroButtonHeight,
      child: FilledButton(
        onPressed: onPressed,
        style: FilledButton.styleFrom(
          shape: const StadiumBorder(),
          textStyle: const TextStyle(
            fontSize: kHeroButtonTextSize,
            fontWeight: FontWeight.bold,
          ),
        ),
        child: Text(label, textAlign: TextAlign.center),
      ),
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

/// A row that opens another screen: a blue icon, [title], the lines under
/// it, and an arrow. A screen reader hears it as one button.
class NavigationRow extends StatelessWidget {
  /// Creates the row. [compact] is for a row over a list of something else.
  const NavigationRow({
    super.key,
    required this.icon,
    required this.title,
    required this.onTap,
    this.lines = const [],
    this.compact = false,
  });

  /// Decorative: the title says what the row opens.
  final IconData icon;

  /// What the row opens.
  final String title;

  /// Called when the row is tapped.
  final VoidCallback onTap;

  /// Shown under the title.
  final List<Widget> lines;

  /// Lower, with a slightly smaller title.
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return TappableRow(
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(minHeight: 64),
        padding: EdgeInsets.symmetric(
          horizontal: 20,
          vertical: compact ? 8 : 20,
        ),
        child: Row(
          children: [
            Icon(icon, size: kFieldIconSize, color: kPrimaryColor),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: compact ? text.titleSmall : text.titleMedium,
                  ),
                  for (final line in lines) ...[
                    const SizedBox(height: 4),
                    line,
                  ],
                ],
              ),
            ),
            const Icon(
              Icons.chevron_right,
              size: kFieldIconSize,
              color: kQuietTextColor,
            ),
          ],
        ),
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
    if (!isPhoneNumber(address)) {
      return Text(address, style: textStyle, overflow: TextOverflow.ellipsis);
    }
    // Every digit counts, so a number that does not fit gets a little
    // smaller instead of losing its end.
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: AlignmentDirectional.centerStart,
      child: Text(
        address,
        style: textStyle,
        maxLines: 1,
        textDirection: TextDirection.ltr,
      ),
    );
  }
}

/// White that fades out at the bottom, so messages scroll away under the
/// floating header instead of being cut off. Touches go through the white to
/// the messages under it; only [child] takes them.
class HeaderFade extends StatelessWidget {
  /// Puts [child] on white that fades out at its bottom.
  const HeaderFade({super.key, required this.child});

  /// The header.
  final Widget child;

  @override
  Widget build(BuildContext context) => Stack(
    children: [
      const Positioned.fill(
        child: IgnorePointer(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Colors.white, Colors.white, Color(0x00FFFFFF)],
                stops: [0, 0.72, 1],
              ),
            ),
          ),
        ),
      ),
      child,
    ],
  );
}

/// The part of a message from [start] to [end] that opens [uri].
@immutable
class MessageLink {
  /// Creates the link.
  const MessageLink(this.start, this.end, this.uri);

  /// Where it begins in the text.
  final int start;

  /// Where it ends in the text.
  final int end;

  /// Where it goes.
  final Uri uri;
}

/// The name of a website, large and whole, so that the user can see where a
/// link goes.
class WebsiteName extends StatelessWidget {
  /// Creates the text for [host].
  const WebsiteName(this.host, {super.key});

  /// Such as `www.example.com`.
  final String host;

  @override
  Widget build(BuildContext context) => Text(
    host,
    textDirection: TextDirection.ltr,
    style: const TextStyle(
      fontSize: kLargeInputTextSize,
      fontWeight: FontWeight.bold,
      color: kTextColor,
    ),
  );
}

/// [MergeSemantics] unless there is something inside, such as a link, that a
/// screen reader must be able to reach by itself.
class MergeSemanticsIf extends StatelessWidget {
  /// Merges [child] when [merge] is true.
  const MergeSemanticsIf(this.merge, {super.key, required this.child});

  /// Whether a screen reader reads [child] as one item.
  final bool merge;

  /// What to read.
  final Widget child;

  @override
  Widget build(BuildContext context) =>
      merge ? MergeSemantics(child: child) : child;
}

/// Text with [links] in blue and underlined, which open on a tap.
class _LinkedText extends StatefulWidget {
  const _LinkedText(
    this.text, {
    required this.links,
    required this.onOpen,
    required this.style,
  });

  final String text;
  final List<MessageLink> links;
  final void Function(Uri uri)? onOpen;
  final TextStyle style;

  @override
  State<_LinkedText> createState() => _LinkedTextState();
}

class _LinkedTextState extends State<_LinkedText> {
  var _taps = <TapGestureRecognizer>[];

  void _disposeTaps() {
    for (final tap in _taps) {
      tap.dispose();
    }
  }

  @override
  void initState() {
    super.initState();
    _createTaps();
  }

  @override
  void didUpdateWidget(_LinkedText old) {
    super.didUpdateWidget(old);
    _disposeTaps();
    _createTaps();
  }

  void _createTaps() => _taps = [
    for (final link in widget.links)
      TapGestureRecognizer()..onTap = () => widget.onOpen?.call(link.uri),
  ];

  @override
  void dispose() {
    _disposeTaps();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final text = widget.text;
    final spans = <TextSpan>[];
    var at = 0;
    for (final (i, link) in widget.links.indexed) {
      spans
        ..add(TextSpan(text: text.substring(at, link.start)))
        ..add(
          TextSpan(
            text: text.substring(link.start, link.end),
            recognizer: _taps[i],
            style: const TextStyle(
              color: kPrimaryColor,
              decoration: TextDecoration.underline,
              decorationColor: kPrimaryColor,
            ),
          ),
        );
      at = link.end;
    }
    spans.add(TextSpan(text: text.substring(at)));
    return Text.rich(TextSpan(children: spans), style: widget.style);
  }
}

/// One thing that will happen: an icon, a bold [title] and a sentence. Read
/// as one by a screen reader. For a short list of such things.
class InfoPoint extends StatelessWidget {
  /// Creates the point.
  const InfoPoint({
    super.key,
    required this.icon,
    required this.title,
    required this.text,
  });

  /// Decorative: [title] says the same.
  final IconData icon;

  /// When it happens, in a few words.
  final String title;

  /// What happens then.
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 18),
    child: MergeSemantics(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: kFieldIconSize, color: kPrimaryColor),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: Theme.of(context).textTheme.titleSmall),
                Text(text),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

/// The text of a message, whole and plain, before it is sent or shown
/// elsewhere. Its links cannot be tapped. [MessageBubble] is for a message
/// that was already sent or received.
class QuotedText extends StatelessWidget {
  /// Creates the box with [text].
  const QuotedText(this.text, {super.key});

  /// Shown letter for letter.
  final String text;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
    decoration: BoxDecoration(
      color: kIncomingBubbleColor,
      borderRadius: BorderRadius.circular(20),
    ),
    child: Text(text),
  );
}

/// A full-width light blue button, for an action beside a [FilledButton] that
/// matters more.
class SoftButton extends StatelessWidget {
  /// Creates the button. It is grey when [onPressed] is null.
  const SoftButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onPressed,
  });

  /// Decorative: [label] says the same.
  final IconData icon;

  /// What the button does.
  final String label;

  /// Called when the button is tapped.
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: double.infinity,
    child: FilledButton.icon(
      style: FilledButton.styleFrom(
        backgroundColor: kInfoBackgroundColor,
        foregroundColor: kPrimaryColor,
      ),
      icon: Icon(icon, size: kFieldIconSize),
      label: Text(label),
      onPressed: onPressed,
    ),
  );
}

/// The day of the messages under it, once for each day of a conversation.
class DayHeading extends StatelessWidget {
  /// Creates the line for the day of [time].
  const DayHeading(this.time, {super.key});

  /// Any time on that day.
  final DateTime time;

  @override
  Widget build(BuildContext context) {
    final strings = Strings.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
      child: Center(
        child: Semantics(
          // By itself, not as a part of the message under it.
          container: true,
          header: true,
          child: Text(
            formatDay(time, today: strings.today, yesterday: strings.yesterday),
            style: const TextStyle(
              fontSize: kMinTextSize,
              fontWeight: FontWeight.bold,
              color: kQuietTextColor,
            ),
          ),
        ),
      ),
    );
  }
}

/// One message. Incoming messages sit on the reading-start side (right in
/// Hebrew), sent messages on the other side, like other messaging apps.
class MessageBubble extends StatelessWidget {
  /// Creates a bubble for [message].
  const MessageBubble({
    super.key,
    required this.message,
    this.onRetry,
    this.hasTail = true,
    this.highlight,
    this.isCurrentResult = false,
    this.showDay = true,
    this.links = const [],
    this.onOpenLink,
  });

  /// The message to show.
  final Message message;

  /// Shows the day before the time. False under a [DayHeading].
  final bool showDay;

  /// The parts of the text that open a website. Not while [highlight] marks
  /// something in it.
  final List<MessageLink> links;

  /// Called with the address of a tapped link.
  final void Function(Uri uri)? onOpenLink;

  /// Sends a [Message.failed] message again; null hides the button.
  final Future<void> Function(Message message)? onRetry;

  /// Draws the small tail at the bottom corner, on the last message in a
  /// row from one side.
  final bool hasTail;

  /// Searched text to mark in yellow wherever it appears; null marks none.
  final String? highlight;

  /// True for the search result being shown: the bubble gets a thick frame.
  final bool isCurrentResult;

  @override
  Widget build(BuildContext context) {
    final incoming = message.isIncoming;
    final strings = Strings.of(context);
    final background = incoming ? kIncomingBubbleColor : kPrimaryColor;
    final foreground = incoming ? kTextColor : Colors.white;
    return Align(
      alignment: incoming
          ? AlignmentDirectional.centerStart
          : AlignmentDirectional.centerEnd,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: MediaQuery.sizeOf(context).width * 0.85,
        ),
        child: Container(
          margin: EdgeInsets.fromLTRB(16, 3, 16, hasTail ? 12 : 3),
          child: CustomPaint(
            painter: _BubblePainter(
              color: background,
              tailOnRight: hasTail
                  ? incoming ==
                        (Directionality.of(context) == TextDirection.rtl)
                  : null,
              frame: isCurrentResult ? kSearchCurrentColor : null,
            ),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(18, 11, 18, 11),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Plain text: selectable text opened a copy / share menu on a
                  // long press, which confused seniors and cost time to build.
                  // A screen reader hears the text and its time as one item,
                  // and "me:" before a message the user sent (sighted users
                  // tell the two sides apart by colour and position). With a
                  // link they stay apart, so that the link can be opened.
                  MergeSemanticsIf(
                    links.isEmpty,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _body(
                          semanticsLabel: incoming
                              ? null
                              : '${strings.youPrefix}${message.body}',
                          style: TextStyle(
                            fontSize: kBodyTextSize,
                            height: 1.35,
                            color: foreground,
                          ),
                        ),
                        Text(
                          showDay
                              ? _timeLabel(message.timestamp, strings)
                              : formatClock(message.timestamp),
                          style: TextStyle(
                            fontSize: kMinTextSize,
                            color: incoming ? kIncomingTimeColor : foreground,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (message.failed) ...[
                    const SizedBox(height: 6),
                    _NotSent(message: message, onRetry: onRetry),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A rounded bubble with an optional small tail at a bottom corner, and an
/// optional thick frame.
class _BubblePainter extends CustomPainter {
  const _BubblePainter({
    required this.color,
    required this.tailOnRight,
    this.frame,
  });

  final Color color;

  /// Null draws no tail.
  final bool? tailOnRight;

  /// Colour of the frame round the search result shown; null draws none.
  final Color? frame;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = color;
    final shape = RRect.fromRectAndRadius(
      Offset.zero & size,
      const Radius.circular(24),
    );
    canvas.drawRRect(shape, paint);
    final onRight = tailOnRight;
    if (onRight != null) _paintTail(canvas, size, paint, onRight: onRight);
    // Last, so that the tail leaves no gap in it.
    final frame = this.frame;
    if (frame != null) {
      canvas.drawRRect(
        shape.deflate(2),
        Paint()
          ..color = frame
          ..style = PaintingStyle.stroke
          ..strokeWidth = 4,
      );
    }
  }

  void _paintTail(
    Canvas canvas,
    Size size,
    Paint paint, {
    required bool onRight,
  }) {
    canvas.save();
    if (!onRight) {
      canvas
        ..translate(size.width, 0)
        ..scale(-1, 1);
    }
    final w = size.width, h = size.height;
    canvas.drawPath(
      Path()
        ..moveTo(w, h - 24)
        ..quadraticBezierTo(w, h - 6, w + 7, h + 1)
        ..quadraticBezierTo(w - 8, h + 2, w - 18, h - 6)
        ..close(),
      paint,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_BubblePainter old) =>
      old.color != color ||
      old.tailOnRight != tailOnRight ||
      old.frame != frame;
}

extension on MessageBubble {
  /// The message text, with every match of [highlight] in black on yellow.
  Widget _body({String? semanticsLabel, required TextStyle style}) {
    final marked = highlightSpan(message.body, highlight);
    if (marked == null && links.isNotEmpty) {
      return _LinkedText(
        message.body,
        links: links,
        onOpen: onOpenLink,
        style: style,
      );
    }
    if (marked == null) {
      return Text(message.body, semanticsLabel: semanticsLabel, style: style);
    }
    return Text.rich(marked, semanticsLabel: semanticsLabel, style: style);
  }
}

/// White box under a sent message that did not go out: "not sent" in dark
/// red (with an icon, so it does not rely on colour alone) and a large
/// "send again" button that resends the same message.
class _NotSent extends StatefulWidget {
  const _NotSent({required this.message, required this.onRetry});

  final Message message;
  final Future<void> Function(Message message)? onRetry;

  @override
  State<_NotSent> createState() => _NotSentState();
}

class _NotSentState extends State<_NotSent> {
  bool _busy = false;

  Future<void> _retry() async {
    final onRetry = widget.onRetry;
    if (onRetry == null || _busy) return;
    setState(() => _busy = true);
    try {
      await onRetry(widget.message);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              Strings.of(context).sendFailed,
              style: const TextStyle(fontSize: kBodyTextSize),
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    const red = kErrorColor;
    final strings = Strings.of(context);
    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.error, color: red, size: 24),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  strings.notSent,
                  style: const TextStyle(
                    fontSize: kMinTextSize,
                    fontWeight: FontWeight.bold,
                    color: red,
                  ),
                ),
              ),
            ],
          ),
          if (widget.onRetry != null) ...[
            const SizedBox(height: 8),
            FilledButton.icon(
              onPressed: _busy ? null : _retry,
              icon: const Icon(Icons.refresh, size: 28),
              label: Text(strings.tryAgain),
            ),
          ],
        ],
      ),
    );
  }
}

/// `HH:mm` for today, otherwise the day followed by `HH:mm`.
String _timeLabel(DateTime time, Strings strings) {
  final day = formatMessageTime(time, yesterday: strings.yesterday);
  final clock = formatClock(time);
  return day == clock ? clock : '$day $clock';
}

/// A large text field and send button. Clears itself after a successful send.
class ReplyBox extends StatefulWidget {
  /// Creates the reply box; [onSend] gets the trimmed text.
  const ReplyBox({super.key, required this.onSend});

  /// Sends the text. If it throws, the text stays in the box.
  final Future<void> Function(String text) onSend;

  @override
  State<ReplyBox> createState() => _ReplyBoxState();
}

class _ReplyBoxState extends State<ReplyBox> {
  final _controller = TextEditingController();
  bool _sending = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final text = _controller.text.trim();
    if (text.isEmpty || _sending) return;
    setState(() => _sending = true);
    try {
      await widget.onSend(text);
      _controller.clear();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              Strings.of(context).sendFailed,
              style: const TextStyle(fontSize: kBodyTextSize),
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = Strings.of(context);
    return Container(
      margin: const EdgeInsets.fromLTRB(14, 6, 14, 14),
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(36),
        border: Border.all(color: kReplyBorderColor),
        boxShadow: kFloatShadow,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          // At the reading start: the right, in Hebrew and Arabic. Only
          // there when there is something to send.
          ValueListenableBuilder(
            valueListenable: _controller,
            builder: (context, value, _) => value.text.trim().isEmpty
                // As tall as the button, so the box does not jump.
                ? const SizedBox(height: 64)
                : FilledButton.icon(
                    onPressed: _sending ? null : _send,
                    icon: const Icon(Icons.arrow_upward, size: 26),
                    label: Text(strings.send),
                  ),
          ),
          Expanded(
            child: TextField(
              controller: _controller,
              minLines: 1,
              maxLines: 4,
              textInputAction: TextInputAction.newline,
              style: const TextStyle(fontSize: kBodyTextSize),
              decoration: InputDecoration(
                hintText: strings.replyHint,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
