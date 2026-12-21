import 'package:flutter/material.dart';
import 'package:safesms/sms/message_repository.dart';
import 'package:safesms/ui/format.dart';
import 'package:safesms/ui/strings.dart';
import 'package:safesms/ui/widgets.dart';

/// Colours of one design direction.
class Palette {
  /// Creates the palette.
  const Palette({
    required this.page,
    required this.ink,
    required this.brand,
    required this.action,
    required this.onAction,
    required this.known,
    required this.incoming,
    required this.sent,
    required this.onSent,
  });

  /// Behind everything.
  final Color page;

  /// Text.
  final Color ink;

  /// The app's own colour.
  final Color brand;

  /// Fill of the buttons that do something, and the text on them.
  final Color action, onAction;

  /// The "Known contact" label.
  final Color known;

  /// Behind an incoming message.
  final Color incoming;

  /// Behind a sent message, and the text on it.
  final Color sent, onSent;
}

/// The three looks proposed for issue #134.
enum Direction {
  /// Close to the app today; every button that acts is yellow.
  sunflower(
    Palette(
      page: Colors.white,
      ink: Color(0xFF14192B),
      brand: Color(0xFF12326E),
      action: Color(0xFFFFC933),
      onAction: Color(0xFF14192B),
      known: Color(0xFF0B6B2E),
      incoming: Color(0xFFE6ECF7),
      sent: Color(0xFF12326E),
      onSent: Colors.white,
    ),
  ),

  /// One large card per person; its edge shows whether they are known.
  cards(
    Palette(
      page: Color(0xFFD5E8E4),
      ink: Color(0xFF0D2624),
      brand: Color(0xFF07524C),
      action: Color(0xFF07524C),
      onAction: Colors.white,
      known: Color(0xFF07663F),
      incoming: Colors.white,
      sent: Color(0xFF07524C),
      onSent: Colors.white,
    ),
  ),

  /// No bubbles: each message runs the full width, like a letter.
  letters(
    Palette(
      page: Colors.white,
      ink: Color(0xFF23122B),
      brand: Color(0xFF5B1F69),
      action: Color(0xFF5B1F69),
      onAction: Colors.white,
      known: Color(0xFF0B6B2E),
      incoming: Colors.white,
      sent: Color(0xFFF1E4F5),
      onSent: Color(0xFF23122B),
    ),
  );

  const Direction(this.palette);

  /// The direction's colours.
  final Palette palette;

  /// The direction's theme. [fontFallback] is only for screenshots taken off
  /// the phone, which have no system fonts.
  ThemeData theme({List<String>? fontFallback}) {
    final p = palette;
    TextStyle text(double size, {bool bold = false}) => TextStyle(
      fontSize: size,
      height: 1.35,
      color: p.ink,
      fontWeight: bold ? FontWeight.bold : FontWeight.normal,
      fontFamily: 'Roboto', // Android's own font; nothing to bundle.
      fontFamilyFallback: fontFallback,
    );
    final reading = this == Direction.letters ? 24.0 : 22.0;
    final button = text(22, bold: true).copyWith(color: p.onAction);
    return ThemeData(
      fontFamilyFallback: fontFallback,
      colorScheme: ColorScheme.fromSeed(
        seedColor: p.brand,
      ).copyWith(primary: p.brand, surface: p.page, onSurface: p.ink),
      scaffoldBackgroundColor: p.page,
      actionIconTheme: ActionIconThemeData(
        backButtonIconBuilder: (_) => const Icon(Icons.arrow_back, size: 36),
      ),
      textTheme: TextTheme(
        headlineMedium: text(34, bold: true),
        titleLarge: text(28, bold: true),
        titleMedium: text(this == Direction.sunflower ? 24 : 27, bold: true),
        bodyLarge: text(reading),
        bodyMedium: text(22),
        bodySmall: text(20),
        labelLarge: button,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: p.action,
          foregroundColor: p.onAction,
          minimumSize: const Size(64, 64),
          padding: const EdgeInsets.symmetric(horizontal: 18),
          textStyle: button,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(switch (this) {
              Direction.sunflower => 32,
              Direction.cards => 20,
              Direction.letters => 6,
            }),
          ),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: Colors.white,
        hintStyle: text(22).copyWith(color: const Color(0xFF505050)),
        contentPadding: const EdgeInsets.all(16),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(
            this == Direction.letters ? 6 : 20,
          ),
          borderSide: BorderSide(color: p.brand, width: 2),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(
            this == Direction.letters ? 6 : 20,
          ),
          borderSide: BorderSide(color: p.brand, width: 3),
        ),
      ),
    );
  }
}

/// The inbox in one [direction], on sample [messages]. Search is drawn but
/// does nothing: only the look is being chosen here.
class DesignInbox extends StatelessWidget {
  /// Creates the inbox.
  const DesignInbox({
    super.key,
    required this.direction,
    required this.messages,
  });

  /// The look.
  final Direction direction;

  /// Every message of every conversation.
  final List<Message> messages;

  @override
  Widget build(BuildContext context) {
    final latest = <String, Message>{};
    for (final m in messages) {
      final shown = latest[m.address];
      if (shown == null || m.timestamp.isAfter(shown.timestamp)) {
        latest[m.address] = m;
      }
    }
    final rows = latest.values.toList()
      ..sort((a, b) => b.timestamp.compareTo(a.timestamp));
    final strings = Strings.of(context);
    void open(Message m) => Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => DesignConversation(
          direction: direction,
          messages: [
            for (final each in messages)
              if (each.address == m.address) each,
          ],
        ),
      ),
    );
    final newMessage = FilledButton.icon(
      onPressed: () {},
      icon: const Icon(Icons.edit, size: 28),
      label: Text(strings.newMessage),
    );
    final sunflower = direction == Direction.sunflower;
    return Scaffold(
      appBar: _bar(
        context,
        direction,
        Text(
          strings.inboxTitle,
          style: Theme.of(context).textTheme.headlineMedium?.copyWith(
            color: sunflower ? Colors.white : direction.palette.brand,
          ),
        ),
      ),
      body: ListView.builder(
        padding: EdgeInsets.only(bottom: sunflower ? 96 : 12),
        itemCount: rows.length,
        itemBuilder: (context, i) => switch (direction) {
          Direction.sunflower => _SunflowerRow(rows[i], () => open(rows[i])),
          Direction.cards => _CardRow(rows[i], () => open(rows[i])),
          Direction.letters => _LetterRow(rows[i], () => open(rows[i])),
        },
      ),
      floatingActionButton: sunflower ? newMessage : null,
      // A fixed bar never covers the last message, as a floating button can.
      bottomNavigationBar: sunflower
          ? null
          : SafeArea(
              minimum: const EdgeInsets.all(12),
              child: SizedBox(height: 68, child: newMessage),
            ),
    );
  }
}

PreferredSizeWidget _bar(
  BuildContext context,
  Direction direction,
  Widget title, {
  double height = 80,
}) {
  final p = direction.palette;
  final onColour = direction == Direction.sunflower;
  return AppBar(
    toolbarHeight: height,
    backgroundColor: onColour ? p.brand : p.page,
    foregroundColor: onColour ? Colors.white : p.brand,
    surfaceTintColor: Colors.transparent,
    centerTitle: onColour,
    title: title,
    shape: direction == Direction.letters
        ? Border(bottom: BorderSide(color: p.brand, width: 4))
        : null,
    actions: [
      IconButton(
        icon: const Icon(Icons.search, size: 36),
        tooltip: Strings.of(context).searchAll,
        constraints: const BoxConstraints(minWidth: 64, minHeight: 64),
        onPressed: () {},
      ),
    ],
  );
}

String _preview(BuildContext context, Message m) =>
    m.isIncoming ? m.body : '${Strings.of(context).youPrefix}${m.body}';

/// The time of [message], as the inbox shows it.
class _Time extends StatelessWidget {
  const _Time(this.message);

  final Message message;

  @override
  Widget build(BuildContext context) => Text(
    formatMessageTime(
      message.timestamp,
      yesterday: Strings.of(context).yesterday,
    ),
    style: Theme.of(context).textTheme.bodySmall,
  );
}

/// The "Known contact" label in [color].
class _Known extends StatelessWidget {
  const _Known(this.color);

  final Color color;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(Icons.verified_user, color: color, size: 22),
      const SizedBox(width: 6),
      Flexible(
        child: Text(
          Strings.of(context).knownContact,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
            color: color,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
    ],
  );
}

/// Name and time, the label, and the start of the message.
class _RowText extends StatelessWidget {
  const _RowText(this.message, this.palette);

  final Message message;
  final Palette palette;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Row(
        children: [
          Expanded(
            // Keeps a phone number, which reads left-to-right, on the side
            // where names start.
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: SenderName(
                address: message.address,
                contactName: message.contactName,
              ),
            ),
          ),
          const SizedBox(width: 8),
          _Time(message),
        ],
      ),
      if (message.contactName != null) _Known(palette.known),
      const SizedBox(height: 4),
      Text(
        _preview(context, message),
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: Theme.of(context).textTheme.bodyMedium,
      ),
    ],
  );
}

class _SunflowerRow extends StatelessWidget {
  const _SunflowerRow(this.message, this.onTap);

  final Message message;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = Direction.sunflower.palette;
    final name = message.contactName;
    return TappableRow(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: const BoxDecoration(
          border: Border(bottom: BorderSide(color: Color(0xFFB4BED2))),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ExcludeSemantics(
              child: CircleAvatar(
                radius: 30,
                backgroundColor: name == null
                    ? const Color(0xFF59617A)
                    : p.brand,
                foregroundColor: Colors.white,
                child: name == null
                    ? const Icon(Icons.person, size: 34)
                    : Text(
                        name.characters.first,
                        style: Theme.of(
                          context,
                        ).textTheme.titleLarge?.copyWith(color: Colors.white),
                      ),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(child: _RowText(message, p)),
          ],
        ),
      ),
    );
  }
}

class _CardRow extends StatelessWidget {
  const _CardRow(this.message, this.onTap);

  final Message message;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = Direction.cards.palette;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        clipBehavior: Clip.antiAlias,
        child: TappableRow(
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
            decoration: BoxDecoration(
              border: BorderDirectional(
                start: BorderSide(
                  color: message.contactName == null
                      ? const Color(0xFF7D8B89)
                      : p.known,
                  width: 12,
                ),
              ),
            ),
            child: _RowText(message, p),
          ),
        ),
      ),
    );
  }
}

class _LetterRow extends StatelessWidget {
  const _LetterRow(this.message, this.onTap);

  final Message message;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = Direction.letters.palette;
    final name = message.contactName;
    return TappableRow(
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: p.brand)),
        ),
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ExcludeSemantics(
                child: Container(
                  width: 76,
                  margin: const EdgeInsets.only(bottom: 4),
                  alignment: Alignment.center,
                  color: name == null ? const Color(0xFFE4E0E6) : p.brand,
                  child: name == null
                      ? Icon(Icons.person, size: 40, color: p.ink)
                      : Text(
                          name.characters.first,
                          style: Theme.of(context).textTheme.headlineMedium
                              ?.copyWith(color: Colors.white),
                        ),
                ),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 10, 14, 14),
                  child: _RowText(message, p),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// One conversation in one [direction]. Sending adds the message on screen.
class DesignConversation extends StatefulWidget {
  /// Creates the conversation showing [messages], oldest first.
  const DesignConversation({
    super.key,
    required this.direction,
    required this.messages,
  });

  /// The look.
  final Direction direction;

  /// The conversation; must not be empty.
  final List<Message> messages;

  @override
  State<DesignConversation> createState() => _DesignConversationState();
}

class _DesignConversationState extends State<DesignConversation> {
  late final _messages = [...widget.messages];
  final _reply = TextEditingController();

  @override
  void dispose() {
    _reply.dispose();
    super.dispose();
  }

  void _send() {
    final text = _reply.text.trim();
    if (text.isEmpty) return;
    _reply.clear();
    setState(
      () => _messages.add(
        Message(
          id: 'sent-${_messages.length}',
          address: _messages.first.address,
          body: text,
          timestamp: DateTime.now(),
          isIncoming: false,
          contactName: _messages.first.contactName,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final direction = widget.direction;
    final p = direction.palette;
    final first = _messages.first;
    final strings = Strings.of(context);
    final onColour = direction == Direction.sunflower;
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: _bar(
        context,
        direction,
        Column(
          crossAxisAlignment: onColour
              ? CrossAxisAlignment.center
              : CrossAxisAlignment.start,
          children: [
            SenderName(
              address: first.address,
              contactName: first.contactName,
              style: text.titleLarge?.copyWith(
                color: onColour ? Colors.white : p.brand,
              ),
            ),
            if (first.contactName != null)
              _Known(onColour ? Colors.white : p.known),
          ],
        ),
        height: 100,
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: ListView.builder(
                reverse: true,
                padding: direction == Direction.letters
                    ? EdgeInsets.zero
                    : const EdgeInsets.symmetric(vertical: 10),
                itemCount: _messages.length,
                itemBuilder: (context, i) {
                  final m = _messages[_messages.length - 1 - i];
                  return direction == Direction.letters
                      ? _Letter(m)
                      : _Bubble(m, direction);
                },
              ),
            ),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                border: Border(top: BorderSide(color: p.brand, width: 2)),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: TextField(
                      controller: _reply,
                      minLines: 1,
                      maxLines: 4,
                      style: text.bodyMedium,
                      decoration: InputDecoration(hintText: strings.replyHint),
                    ),
                  ),
                  const SizedBox(width: 10),
                  FilledButton.icon(
                    onPressed: _send,
                    icon: const Icon(Icons.send, size: 28),
                    label: Text(strings.send),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble(this.message, this.direction);

  final Message message;
  final Direction direction;

  @override
  Widget build(BuildContext context) {
    final p = direction.palette;
    final text = Theme.of(context).textTheme;
    final color = message.isIncoming ? p.ink : p.onSent;
    const round = Radius.circular(22);
    // In the cards direction, the square corner points at who wrote it.
    final corner = direction == Direction.cards ? Radius.zero : round;
    return Align(
      alignment: message.isIncoming
          ? AlignmentDirectional.centerStart
          : AlignmentDirectional.centerEnd,
      child: Container(
        constraints: BoxConstraints(
          maxWidth: MediaQuery.sizeOf(context).width * 0.85,
        ),
        margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
        decoration: BoxDecoration(
          color: message.isIncoming ? p.incoming : p.sent,
          borderRadius: BorderRadiusDirectional.only(
            topStart: message.isIncoming ? corner : round,
            topEnd: message.isIncoming ? round : corner,
            bottomStart: round,
            bottomEnd: round,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(message.body, style: text.bodyLarge?.copyWith(color: color)),
            Text(
              formatClock(message.timestamp),
              style: text.bodySmall?.copyWith(color: color),
            ),
          ],
        ),
      ),
    );
  }
}

/// A message across the full width, headed by who wrote it and when.
class _Letter extends StatelessWidget {
  const _Letter(this.message);

  final Message message;

  @override
  Widget build(BuildContext context) {
    final p = Direction.letters.palette;
    final text = Theme.of(context).textTheme;
    final me = Strings.of(context).youPrefix.replaceAll(':', '').trim();
    final heading = text.bodySmall?.copyWith(
      color: p.brand,
      fontWeight: FontWeight.bold,
    );
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(18, 12, 18, 16),
      decoration: BoxDecoration(
        color: message.isIncoming ? p.incoming : p.sent,
        border: const Border(bottom: BorderSide(color: Color(0xFFBBA6C1))),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: message.isIncoming
                    ? SenderName(
                        address: message.address,
                        contactName: message.contactName,
                        style: heading,
                      )
                    : Text(me, style: heading),
              ),
              Text(formatClock(message.timestamp), style: text.bodySmall),
            ],
          ),
          const SizedBox(height: 4),
          Text(message.body, style: text.bodyLarge),
        ],
      ),
    );
  }
}
