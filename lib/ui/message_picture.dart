import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../sms/message_repository.dart';
import 'format.dart';
import 'strings.dart';
import 'theme.dart';
import 'widgets.dart';

/// The words that stand for [message] in the inbox: its text or, without any,
/// what it has instead, such as "Picture".
String messageText(Message message, Strings strings) {
  if (message.body.isNotEmpty) return message.body;
  if (message.pictures.isNotEmpty) return strings.picture;
  return message.hasOtherFile ? strings.otherFile : '';
}

/// The pictures of [message], as wide as its bubble, and [bubble] under them.
/// Only [bubble] for a message without files, and only the time under a
/// picture that came without words.
class MessageWithPictures extends StatelessWidget {
  /// Creates the message.
  const MessageWithPictures({
    super.key,
    required this.message,
    required this.repository,
    required this.bubble,
  });

  /// The message whose pictures to show.
  final Message message;

  /// Where the pictures are read from.
  final MessageRepository repository;

  /// Builds the bubble of the message it gets, which always has a text.
  final Widget Function(Message message) bubble;

  @override
  Widget build(BuildContext context) {
    final message = this.message;
    if (message.pictures.isEmpty && !message.hasOtherFile) {
      return bubble(message);
    }
    final strings = Strings.of(context);
    final hasBubble = message.body.isNotEmpty || message.hasOtherFile;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final id in message.pictures)
          _Picture(MmsPicture(repository, id), incoming: message.isIncoming),
        if (hasBubble)
          bubble(
            Message(
              id: message.id,
              address: message.address,
              // Say it also when there is a text or a picture to look at.
              body: [
                message.body,
                if (message.hasOtherFile)
                  message.body.isEmpty
                      ? strings.otherFile
                      : '(${strings.otherFile})',
              ].where((line) => line.isNotEmpty).join('\n'),
              timestamp: message.timestamp,
              isIncoming: message.isIncoming,
              contactName: message.contactName,
              failed: message.failed,
            ),
          )
        else
          _Time(message),
      ],
    );
  }
}

/// When a picture without words came, where its bubble would show it.
class _Time extends StatelessWidget {
  const _Time(this.message);

  final Message message;

  @override
  Widget build(BuildContext context) {
    final time = message.timestamp;
    final day = formatMessageTime(
      time,
      yesterday: Strings.of(context).yesterday,
    );
    final clock = formatClock(time);
    return Align(
      alignment: message.isIncoming
          ? AlignmentDirectional.centerStart
          : AlignmentDirectional.centerEnd,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(34, 3, 34, 12),
        child: Text(
          day == clock ? clock : '$day $clock',
          style: const TextStyle(
            fontSize: kMinTextSize,
            color: kIncomingTimeColor,
          ),
        ),
      ),
    );
  }
}

class _Picture extends StatelessWidget {
  const _Picture(this.picture, {required this.incoming});

  final MmsPicture picture;
  final bool incoming;

  @override
  Widget build(BuildContext context) {
    final strings = Strings.of(context);
    final screen = MediaQuery.sizeOf(context);
    // The same width as a bubble, and low enough that a tall picture is whole
    // when the conversation opens, between the header and the reply box.
    final width = screen.width * 0.85 - 32;
    final pixels = (width * MediaQuery.devicePixelRatioOf(context)).round();
    return Align(
      alignment: incoming
          ? AlignmentDirectional.centerStart
          : AlignmentDirectional.centerEnd,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 3, 16, 3),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: width,
            maxHeight: screen.height * 0.45,
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(24),
            child: Image(
              // Decoded at the size it is shown: a photo can be far larger.
              image: ResizeImage(
                picture,
                width: pixels,
                policy: ResizeImagePolicy.fit,
              ),
              semanticLabel: strings.picture,
              frameBuilder: (context, child, frame, _) => frame == null
                  ? SizedBox(
                      width: width,
                      height: width * 0.75,
                      child: const ColoredBox(
                        color: kIncomingBubbleColor,
                        child: LoadingIndicator(),
                      ),
                    )
                  : child,
              errorBuilder: (context, _, _) => ColoredBox(
                color: kIncomingBubbleColor,
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Text(strings.pictureFailed),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The picture with [id] in [repository], for Flutter's picture cache, so that
/// scrolling back to it does not read it again.
@immutable
class MmsPicture extends ImageProvider<MmsPicture> {
  /// Creates the picture.
  const MmsPicture(this.repository, this.id);

  /// Where it is read from.
  final MessageRepository repository;

  /// One of [Message.pictures].
  final String id;

  @override
  Future<MmsPicture> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture(this);

  @override
  ImageStreamCompleter loadImage(MmsPicture key, ImageDecoderCallback decode) =>
      MultiFrameImageStreamCompleter(codec: _load(decode), scale: 1);

  Future<ui.Codec> _load(ImageDecoderCallback decode) async {
    final bytes = await repository.picture(id);
    if (bytes == null || bytes.isEmpty) {
      throw StateError('The picture is gone');
    }
    return decode(await ui.ImmutableBuffer.fromUint8List(bytes));
  }

  @override
  bool operator ==(Object other) =>
      other is MmsPicture && other.repository == repository && other.id == id;

  @override
  int get hashCode => Object.hash(repository, id);
}
