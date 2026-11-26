/// The handshake between the App team and the Filter team.
///
/// This file is the only thing the two teams share. Change it only when both
/// team leads agree at standup.
library;

/// An incoming SMS, as the filter sees it.
class Sms {
  /// Creates an SMS to pass to [SmsFilter.decide].
  const Sms({
    required this.sender,
    required this.body,
    required this.timestamp,
    required this.isContact,
  });

  /// Phone number or alphanumeric sender ID, exactly as received.
  final String sender;

  /// Full message text.
  final String body;

  /// When the message was received.
  final DateTime timestamp;

  /// True when [sender] is a saved contact on the phone.
  final bool isContact;
}

/// What the filter decided about an [Sms].
enum Verdict {
  /// Show it normally.
  safe,

  /// Not sure (e.g. an unknown link). Blocked like [malicious]; a later
  /// check may release it to the inbox (HLD T-3.4, T-3.5).
  suspicious,

  /// Blocked: never shown, never notified, never saved to the phone's
  /// message store. Kept only in SafeSMS's hidden store.
  malicious,
}

/// Decides whether an SMS is a scam.
///
/// Must return within the 1-second budget, also when the app is closed, so it
/// stays synchronous and offline.
abstract interface class SmsFilter {
  /// Returns the [Verdict] for [sms].
  Verdict decide(Sms sms);
}
