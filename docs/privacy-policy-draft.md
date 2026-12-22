# Scamurai Privacy Policy Draft

This draft covers the original Scamurai 1.0.0 bundle (version code 1) used for Technion course Internal Testing. Review it against the build configuration and retention behavior before using it for a later release. Scamurai screens incoming SMS on your Android device while it is your default SMS app. The original release has no Scamurai account, backend for message processing, or developer analytics.

## Information Scamurai uses

- **SMS and phone numbers.** Scamurai reads message text, sender or recipient, timestamps, and delivery status to show conversations and send SMS. When a text arrives, Scamurai checks it against rules and a blocklist bundled with the app. Scamurai does not visit links in a message to classify it. When you send a text, Android sends it through your mobile carrier to the number you choose.
- **Contacts.** If you grant Contacts access, Scamurai looks up names and numbers on the device for contact search and conversation labels. It also uses saved-contact status to decide whether to let a message through. You can revoke Contacts access in Android settings.
- **Notifications.** When notifications are enabled, Scamurai can display the sender and text of an incoming SMS that passed the filter. What appears on the lock screen depends on your Android notification settings.

## Storage, backup, and deletion

Safe messages and outgoing texts are kept in Android’s SMS storage. Android manages backup and restore for that storage separately. Scamurai keeps an app-private record of messages it blocks and messages it could not classify or save to the SMS store. This record can include the full text, sender, timestamp, and filter result. Its file is excluded from Scamurai’s Android cloud backup and Android-to-Android transfer. The release does not provide a screen to review or automatically expire these records.

To remove Scamurai’s private copy, clear Scamurai’s app storage in Android settings or uninstall the app. To remove texts kept in Android’s SMS storage, use a messaging app with message deletion. Clearing Scamurai’s app storage and changing the default SMS app are separate actions. Google Play and your carrier handle their own service data under their respective privacy policies.

## Contact

Privacy questions and requests can be sent to [privacy contact to be confirmed].

## Confirm before publication

- Confirm the legal name of the app operator, a monitored privacy contact, the effective date, and the public URL for the policy. The copyright notice alone does not establish who operates the Play listing.
- Confirm whether the course or team will collect screenshots, device logs, or feedback separately. Document any data collected through that process and who receives it.
- Confirm that the current app-private retention and deletion behavior is acceptable. A retention period, recovery screen, or per-message deletion would require a product decision because it changes what happens to filtered texts, including legitimate texts caught by mistake.
