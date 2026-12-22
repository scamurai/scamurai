import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:safesms/sms/message_repository.dart';
import 'package:safesms/ui/format.dart';
import 'package:safesms/ui/strings.dart';
import 'package:safesms/ui/widgets.dart';

import 'directions.dart';

/// Quieter text: times. 6.4:1 on white.
const _quiet = Color(0xFF5C5C64);

/// The soft shadow under everything that floats.
const _float = [
  BoxShadow(color: Color(0x1F1B2440), blurRadius: 20, offset: Offset(0, 6)),
  BoxShadow(color: Color(0x141B2440), blurRadius: 3, offset: Offset(0, 1)),
];

/// The inbox of [Direction.floating]: the title with search across from it,
/// a plain list, and "new message" floating over the list at the bottom,
/// under the title.
class FloatingInbox extends StatelessWidget {
  /// Creates the inbox showing [rows], the newest message of each sender.
  const FloatingInbox({super.key, required this.rows, required this.onOpen});

  /// The newest message of each conversation, newest first.
  final List<Message> rows;

  /// Opens the conversation of a tapped row.
  final void Function(Message latest) onOpen;

  @override
  Widget build(BuildContext context) {
    final strings = Strings.of(context);
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(20, 14, 16, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Semantics(
                      header: true,
                      child: Text(
                        strings.inboxTitle,
                        style: Theme.of(context).textTheme.headlineMedium,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  _SearchPill(label: strings.searchAll, onTap: () {}),
                ],
              ),
            ),
            Expanded(
              child: ListView(
                // Room to scroll the last row clear of the button.
                padding: const EdgeInsets.only(bottom: 100),
                children: [for (final m in rows) _Row(m, () => onOpen(m))],
              ),
            ),
          ],
        ),
      ),
      floatingActionButtonLocation: FloatingActionButtonLocation.startFloat,
      floatingActionButton: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(34),
          boxShadow: _float,
        ),
        child: FilledButton.icon(
          onPressed: () {},
          icon: const Icon(Icons.edit_outlined, size: 28),
          label: Text(strings.newMessage),
        ),
      ),
    );
  }
}

/// White that fades out at the bottom, so messages scroll away under the
/// floating header instead of being cut off.
class _Fade extends StatelessWidget {
  const _Fade({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: const BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Colors.white, Colors.white, Color(0x00FFFFFF)],
        stops: [0, 0.72, 1],
      ),
    ),
    child: child,
  );
}

/// Frosted glass: what scrolls behind it shows through, blurred.
class _Glass extends StatelessWidget {
  const _Glass({required this.radius, required this.child});

  final double radius;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final shape = BorderRadius.circular(radius);
    return DecoratedBox(
      decoration: BoxDecoration(borderRadius: shape, boxShadow: _float),
      child: ClipRRect(
        borderRadius: shape,
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
          child: DecoratedBox(
            decoration: BoxDecoration(
              // Mostly white, so text on the glass keeps its contrast.
              color: Colors.white.withValues(alpha: 0.86),
              borderRadius: shape,
              border: Border.all(color: const Color(0xFFD5D6DE)),
            ),
            child: Material(type: MaterialType.transparency, child: child),
          ),
        ),
      ),
    );
  }
}

class _RoundButton extends StatelessWidget {
  const _RoundButton({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => _Glass(
    radius: 30,
    child: IconButton(
      icon: Icon(
        icon,
        size: 32,
        color: Theme.of(context).colorScheme.onSurface,
      ),
      tooltip: label,
      constraints: const BoxConstraints.tightFor(width: 60, height: 60),
      onPressed: onTap,
    ),
  );
}

/// The search button: an icon and the word, on glass.
class _SearchPill extends StatelessWidget {
  const _SearchPill({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => _Glass(
    radius: 32,
    child: TappableRow(
      onTap: onTap,
      child: Container(
        height: 60,
        padding: const EdgeInsets.symmetric(horizontal: 18),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.search, size: 30),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodyMedium,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// The sender's first letter, or a person for anyone who is not a contact.
class _Avatar extends StatelessWidget {
  const _Avatar(this.name, {this.size = 60});

  final String? name;
  final double size;

  @override
  Widget build(BuildContext context) {
    final name = this.name;
    // Decorative: the name next to it already says who it is.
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
            colors: name == null
                ? const [Color(0xFF9A9CA8), Color(0xFF6D6F7C)]
                : const [Color(0xFF7791CF), Color(0xFF4A56A3)],
          ),
        ),
        child: name == null
            ? Icon(Icons.person, size: size * 0.62, color: Colors.white)
            : Text(
                name.characters.first,
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                  color: Colors.white,
                  height: 1.1,
                ),
              ),
      ),
    );
  }
}

/// The "Known contact" label.
class _Known extends StatelessWidget {
  const _Known();

  @override
  Widget build(BuildContext context) {
    final blue = Theme.of(context).colorScheme.primary;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.verified_user, color: blue, size: 22),
        const SizedBox(width: 5),
        Flexible(
          child: Text(
            Strings.of(context).knownContact,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: blue,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
      ],
    );
  }
}

/// One conversation in the list. The line under it starts at the text, so
/// the pictures stand in a clean column.
class _Row extends StatelessWidget {
  const _Row(this.message, this.onTap);

  final Message message;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final strings = Strings.of(context);
    final text = Theme.of(context).textTheme;
    return TappableRow(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsetsDirectional.only(start: 16),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 14),
              child: _Avatar(message.contactName),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Container(
                padding: const EdgeInsetsDirectional.fromSTEB(0, 12, 16, 14),
                decoration: const BoxDecoration(
                  border: Border(bottom: BorderSide(color: Color(0xFFD5D6DE))),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Align(
                            alignment: AlignmentDirectional.centerStart,
                            child: SenderName(
                              address: message.address,
                              contactName: message.contactName,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          formatMessageTime(
                            message.timestamp,
                            yesterday: strings.yesterday,
                          ),
                          style: text.bodySmall?.copyWith(color: _quiet),
                        ),
                      ],
                    ),
                    if (message.contactName != null) const _Known(),
                    const SizedBox(height: 2),
                    Text(
                      message.isIncoming
                          ? message.body
                          : '${strings.youPrefix}${message.body}',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: text.bodyMedium?.copyWith(color: _quiet),
                    ),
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

/// The conversation of [Direction.floating]: messages run under a floating
/// header and above a floating reply box.
class FloatingConversation extends StatelessWidget {
  /// Creates the conversation showing [messages], oldest first.
  const FloatingConversation({
    super.key,
    required this.messages,
    required this.reply,
    required this.onSend,
  });

  /// The conversation; must not be empty.
  final List<Message> messages;

  /// The text being written.
  final TextEditingController reply;

  /// Sends [reply].
  final VoidCallback onSend;

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Colors.white,
    body: SafeArea(
      child: Column(
        children: [
          Expanded(
            child: Stack(
              children: [
                ListView.builder(
                  reverse: true,
                  padding: const EdgeInsets.only(top: 190, bottom: 8),
                  itemCount: messages.length,
                  itemBuilder: (context, i) {
                    final at = messages.length - 1 - i;
                    // Only the last message in a row from one side points.
                    final last =
                        i == 0 ||
                        messages[at + 1].isIncoming != messages[at].isIncoming;
                    return _Bubble(messages[at], hasTail: last);
                  },
                ),
                Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  child: _Fade(child: _Header(messages.first)),
                ),
              ],
            ),
          ),
          _ReplyBox(controller: reply, onSend: onSend),
        ],
      ),
    ),
  );
}

class _Header extends StatelessWidget {
  const _Header(this.message);

  final Message message;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(14, 12, 14, 26),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _RoundButton(
          icon: Icons.arrow_back,
          label: MaterialLocalizations.of(context).backButtonTooltip,
          onTap: () => Navigator.of(context).pop(),
        ),
        Expanded(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _Avatar(message.contactName, size: 72),
              // The name's card overlaps the picture, as one badge.
              Transform.translate(
                offset: const Offset(0, -10),
                child: _Glass(
                  radius: 24,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(18, 4, 18, 6),
                    child: Column(
                      children: [
                        SenderName(
                          address: message.address,
                          contactName: message.contactName,
                        ),
                        if (message.contactName != null) const _Known(),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        _RoundButton(
          icon: Icons.search,
          label: Strings.of(context).search,
          onTap: () {},
        ),
      ],
    ),
  );
}

class _Bubble extends StatelessWidget {
  const _Bubble(this.message, {required this.hasTail});

  final Message message;
  final bool hasTail;

  @override
  Widget build(BuildContext context) {
    final p = Direction.floating.palette;
    final text = Theme.of(context).textTheme;
    final incoming = message.isIncoming;
    final rtl = Directionality.of(context) == TextDirection.rtl;
    return Align(
      alignment: incoming
          ? AlignmentDirectional.centerStart
          : AlignmentDirectional.centerEnd,
      child: Container(
        constraints: BoxConstraints(
          maxWidth: MediaQuery.sizeOf(context).width * 0.84,
        ),
        margin: EdgeInsets.fromLTRB(16, 3, 16, hasTail ? 12 : 3),
        child: CustomPaint(
          painter: _BubblePainter(
            color: incoming ? p.incoming : p.sent,
            tailOnRight: hasTail ? incoming == rtl : null,
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 11, 18, 11),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  message.body,
                  style: text.bodyLarge?.copyWith(
                    color: incoming ? p.ink : p.onSent,
                  ),
                ),
                Text(
                  formatClock(message.timestamp),
                  style: text.bodySmall?.copyWith(
                    color: incoming ? const Color(0xFF4A4A52) : p.onSent,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A rounded bubble with an optional small tail at a bottom corner.
class _BubblePainter extends CustomPainter {
  const _BubblePainter({required this.color, required this.tailOnRight});

  final Color color;

  /// Null draws no tail.
  final bool? tailOnRight;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = color;
    canvas.drawRRect(
      RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(24)),
      paint,
    );
    final onRight = tailOnRight;
    if (onRight == null) return;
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
  }

  @override
  bool shouldRepaint(_BubblePainter old) =>
      old.color != color || old.tailOnRight != tailOnRight;
}

class _ReplyBox extends StatelessWidget {
  const _ReplyBox({required this.controller, required this.onSend});

  final TextEditingController controller;
  final VoidCallback onSend;

  @override
  Widget build(BuildContext context) {
    final strings = Strings.of(context);
    return Container(
      margin: const EdgeInsets.fromLTRB(14, 6, 14, 14),
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(36),
        border: Border.all(color: const Color(0xFF8A8A93)),
        boxShadow: _float,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          // At the reading start: the right, in Hebrew and Arabic.
          // Only there when there is something to send.
          ValueListenableBuilder(
            valueListenable: controller,
            builder: (context, value, _) => value.text.trim().isEmpty
                // As tall as the button, so the box does not jump.
                ? const SizedBox(height: 64)
                : FilledButton.icon(
                    onPressed: onSend,
                    icon: const Icon(Icons.arrow_upward, size: 26),
                    label: Text(strings.send),
                  ),
          ),
          Expanded(
            child: TextField(
              controller: controller,
              minLines: 1,
              maxLines: 4,
              style: Theme.of(context).textTheme.bodyMedium,
              decoration: InputDecoration(
                hintText: strings.replyHint,
                filled: false,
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
