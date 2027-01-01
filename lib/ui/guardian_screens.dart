import 'package:flutter/material.dart';

import '../contacts/contacts_repository.dart';
import 'strings.dart';
import 'theme.dart';
import 'trust_sender_bar.dart';
import 'widgets.dart';

/// The screens of the guardian: one person from the contacts who helps the
/// user when a message looks suspicious.
///
/// This file is only the layout (#229). It stores nothing and sends nothing:
/// the screens get what to show, and say what the user tapped. The user never
/// sees the word "guardian", only the person's name.

/// Settings: picks the guardian, or shows who it is and lets the user stop.
class GuardianScreen extends StatelessWidget {
  /// Creates the screen. Without a [guardian] it shows the contacts.
  const GuardianScreen({
    super.key,
    required this.guardian,
    required this.contacts,
    required this.onPicked,
    required this.onRemove,
    this.error,
  });

  /// Who was picked, or null.
  final Contact? guardian;

  /// Where contacts are searched.
  final ContactsRepository contacts;

  /// Called with the contact the user tapped. Nothing is agreed yet: open
  /// [GuardianConfirmScreen].
  final ValueChanged<Contact> onPicked;

  /// Called after the user said yes to stopping.
  final VoidCallback onRemove;

  /// Shown above everything when saving failed.
  final String? error;

  @override
  Widget build(BuildContext context) {
    final guardian = this.guardian;
    final error = this.error;
    return _Page(
      title: Strings.of(context).guardianSetting,
      child: guardian == null
          ? _GuardianPicker(contacts: contacts, onPicked: onPicked)
          : ListView(
              padding: _padding,
              children: [
                if (error != null) _Error(error),
                _Person(guardian),
                const SizedBox(height: 24),
                _WhatIsSent(guardian),
                const SizedBox(height: 24),
                SoftButton(
                  icon: Icons.person_remove,
                  label: Strings.of(context).guardianRemove,
                  onPressed: () => _remove(context, guardian),
                ),
              ],
            ),
    );
  }

  Future<void> _remove(BuildContext context, Contact guardian) async {
    final strings = Strings.of(context);
    final agreed = await askYesNo(
      context,
      question: strings.guardianRemoveQuestion,
      explanation: strings.guardianRemoveExplanation(guardian.name),
      yes: strings.guardianRemoveConfirm,
    );
    if (agreed) onRemove();
  }
}

/// Says who will be the guardian and what will be sent to them, and asks.
class GuardianConfirmScreen extends StatelessWidget {
  /// Creates the question about [guardian].
  const GuardianConfirmScreen({
    super.key,
    required this.guardian,
    required this.onYes,
    this.error,
  });

  /// The contact the user tapped.
  final Contact guardian;

  /// Called on a yes. Null while it is being saved. "Cancel" closes the
  /// screen.
  final VoidCallback? onYes;

  /// Shown above everything when it failed.
  final String? error;

  @override
  Widget build(BuildContext context) {
    final strings = Strings.of(context);
    final error = this.error;
    return _Page(
      title: strings.guardianQuestion,
      child: ListView(
        padding: _padding,
        children: [
          if (error != null) _Error(error),
          _Person(guardian),
          const SizedBox(height: 24),
          _WhatIsSent(guardian, withFirst: true),
          const SizedBox(height: 24),
          _YesOrCancel(yes: strings.guardianConfirm, onYes: onYes),
        ],
      ),
    );
  }
}

/// The button on a hidden message that opens [AskGuardianScreen]. Put it
/// above "move back to messages": asking comes before releasing.
class AskGuardianButton extends StatelessWidget {
  /// Creates the button that asks [guardian].
  const AskGuardianButton({
    super.key,
    required this.guardian,
    required this.onPressed,
  });

  /// Whom to ask. Show the button only when there is one.
  final Contact guardian;

  /// Called when the button is tapped.
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => SoftButton(
    icon: Icons.contact_support,
    label: Strings.of(context).askGuardian(guardian.name),
    onPressed: onPressed,
  );
}

/// Shows exactly what will be sent to the guardian, and asks.
class AskGuardianScreen extends StatelessWidget {
  /// Creates the question about sending [text] to [guardian].
  const AskGuardianScreen({
    super.key,
    required this.guardian,
    required this.text,
    required this.onYes,
    this.error,
  });

  /// Who gets it.
  final Contact guardian;

  /// The SMS as it will be sent, letter for letter, with its links already
  /// made untappable.
  final String text;

  /// Called on a yes. Null while it is being sent. "Cancel" closes the
  /// screen.
  final VoidCallback? onYes;

  /// Shown above everything when sending failed.
  final String? error;

  @override
  Widget build(BuildContext context) {
    final strings = Strings.of(context);
    final error = this.error;
    return _Page(
      title: strings.askGuardianQuestion,
      child: ListView(
        padding: _padding,
        children: [
          if (error != null) _Error(error),
          _Person(guardian),
          const SizedBox(height: 24),
          Text(strings.askGuardianOnlyThis),
          const SizedBox(height: 12),
          QuotedText(text),
          const SizedBox(height: 16),
          Text(strings.askGuardianNote),
          const SizedBox(height: 24),
          _YesOrCancel(yes: strings.askGuardianConfirm, onYes: onYes),
        ],
      ),
    );
  }
}

const _padding = EdgeInsets.fromLTRB(20, 8, 20, 24);

class _Page extends StatelessWidget {
  const _Page({required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Column(
        children: [
          LargeTitleHeader(title: title, showBack: true),
          Expanded(child: child),
        ],
      ),
    ),
  );
}

/// The contacts, with a search field. Everything scrolls together, so that
/// the field and the names also fit above the keyboard on a small phone.
class _GuardianPicker extends StatefulWidget {
  const _GuardianPicker({required this.contacts, required this.onPicked});

  final ContactsRepository contacts;
  final ValueChanged<Contact> onPicked;

  @override
  State<_GuardianPicker> createState() => _GuardianPickerState();
}

class _GuardianPickerState extends State<_GuardianPicker> {
  List<Contact>? _results;
  int _searchId = 0;

  @override
  void initState() {
    super.initState();
    _search('');
  }

  Future<void> _search(String query) async {
    final id = ++_searchId;
    final results = await widget.contacts.search(query);
    // Ignore answers to older searches that arrive late.
    if (!mounted || id != _searchId) return;
    setState(() => _results = results);
  }

  @override
  Widget build(BuildContext context) {
    final strings = Strings.of(context);
    final results = _results;
    return CustomScrollView(
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
          sliver: SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(strings.guardianExplanation),
                const SizedBox(height: 16),
                TextField(
                  onChanged: _search,
                  decoration: InputDecoration(
                    labelText: strings.guardianSearch,
                    prefixIcon: const Icon(Icons.search, size: kFieldIconSize),
                  ),
                ),
              ],
            ),
          ),
        ),
        if (results == null)
          const SliverToBoxAdapter(child: LoadingIndicator())
        else if (results.isEmpty)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Text(strings.noContactsFound, textAlign: TextAlign.center),
            ),
          )
        else
          SliverList.builder(
            itemCount: results.length,
            itemBuilder: (context, index) {
              final contact = results[index];
              return PersonRow(
                avatar: ContactAvatar(
                  contactName: contact.name,
                  size: kSmallAvatarSize,
                ),
                title: Text(
                  contact.name,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                lines: [_Number(contact.number)],
                onTap: () => widget.onPicked(contact),
              );
            },
          ),
      ],
    );
  }
}

/// A phone number, left-to-right.
class _Number extends StatelessWidget {
  const _Number(this.number);

  final String number;

  @override
  Widget build(BuildContext context) => FittedBox(
    // Very large text shrinks a little instead of breaking the number.
    fit: BoxFit.scaleDown,
    child: Text(
      number,
      textDirection: TextDirection.ltr,
      style: Theme.of(context).textTheme.bodySmall,
    ),
  );
}

/// Who it is about: picture, name and number, read as one.
class _Person extends StatelessWidget {
  const _Person(this.contact);

  final Contact contact;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: Row(
      children: [
        ContactAvatar(contactName: contact.name),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(contact.name, style: Theme.of(context).textTheme.titleLarge),
              _Number(contact.number),
            ],
          ),
        ),
      ],
    ),
  );
}

/// What is sent to the guardian, and when.
class _WhatIsSent extends StatelessWidget {
  const _WhatIsSent(this.guardian, {this.withFirst = false});

  final Contact guardian;

  /// Also says what is sent at once, before there is a guardian.
  final bool withFirst;

  @override
  Widget build(BuildContext context) {
    final strings = Strings.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text(
            strings.guardianGets(guardian.name),
            style: Theme.of(context).textTheme.titleMedium,
          ),
        ),
        const SizedBox(height: 16),
        if (withFirst)
          InfoPoint(
            icon: Icons.waving_hand,
            title: strings.guardianGetsFirst,
            text: strings.guardianGetsFirstText,
          ),
        InfoPoint(
          icon: Icons.shield,
          title: strings.guardianGetsAlert,
          text: strings.guardianGetsAlertText,
        ),
        InfoPoint(
          icon: Icons.contact_support,
          title: strings.guardianGetsQuestion,
          text: strings.guardianGetsQuestionText,
        ),
        MessageBanner(message: strings.guardianPrivacy),
      ],
    );
  }
}

class _YesOrCancel extends StatelessWidget {
  const _YesOrCancel({required this.yes, required this.onYes});

  final String yes;
  final VoidCallback? onYes;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      FilledButton(onPressed: onYes, child: Text(yes)),
      const SizedBox(height: 12),
      TextButton(
        onPressed: () => Navigator.maybePop(context),
        child: Text(Strings.of(context).cancel),
      ),
    ],
  );
}

class _Error extends StatelessWidget {
  const _Error(this.message);

  final String message;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 20),
    child: MessageBanner(message: message, tone: BannerTone.error),
  );
}
