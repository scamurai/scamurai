// Shows the guardian screens of issue #229 with made-up contacts:
//   flutter run -t tool/design/guardian.dart
// Not part of the app: nothing in lib/ imports this folder. Nothing is saved
// or sent.
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:safesms/contacts/contacts_repository.dart';
import 'package:safesms/sms/message_repository.dart';
import 'package:safesms/ui/guardian_screens.dart';
import 'package:safesms/ui/strings.dart';
import 'package:safesms/ui/theme.dart';
import 'package:safesms/ui/widgets.dart';

void main() => runApp(const GuardianPreview());

const _language = String.fromEnvironment('LANG', defaultValue: 'he');

/// The guardian screens, one leading to the next as in the app.
class GuardianPreview extends StatelessWidget {
  /// Creates the app.
  const GuardianPreview({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: buildSafeSmsTheme(),
    locale: const Locale(_language),
    supportedLocales: const [Locale('he'), Locale('ar')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    home: const _Start(),
  );
}

class _Start extends StatefulWidget {
  const _Start();

  @override
  State<_Start> createState() => _StartState();
}

class _StartState extends State<_Start> {
  Contact? _guardian;

  Future<T?> _open<T>(Widget screen) =>
      Navigator.of(context).push(MaterialPageRoute<T>(builder: (_) => screen));

  void _openSetting() => _open<void>(
    GuardianScreen(
      guardian: _guardian,
      contacts: FakeContactsRepository(),
      onPicked: (contact) => _open<void>(
        GuardianConfirmScreen(
          guardian: contact,
          onYes: () {
            setState(() => _guardian = contact);
            Navigator.of(context).popUntil((route) => route.isFirst);
            _openSetting();
          },
        ),
      ),
      onRemove: () {
        setState(() => _guardian = null);
        Navigator.of(context).pop();
      },
    ),
  );

  void _openHidden() {
    final strings = Strings.of(context);
    final guardian =
        _guardian ?? const Contact(name: 'דנה', number: '050-000-0201');
    const sender = '+972500000888';
    const body = 'החבילה שלך ממתינה לתשלום: https://post.example/pay';
    _open<void>(
      Scaffold(
        body: SafeArea(
          child: Column(
            children: [
              const LargeTitleHeader(
                title: '\u2066$sender\u2069',
                showBack: true,
              ),
              Expanded(
                child: ListView(
                  children: [
                    MessageBubble(
                      message: Message(
                        id: 'hidden',
                        address: sender,
                        body: body,
                        timestamp: DateTime.now(),
                        isIncoming: true,
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                      child: AskGuardianButton(
                        guardian: guardian,
                        onPressed: () => _open<void>(
                          AskGuardianScreen(
                            guardian: guardian,
                            text:
                                'החבילה שלך ממתינה לתשלום: post[.]example/pay',
                            onYes: () {
                              Navigator.of(context).pop();
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    strings.askGuardianDone(guardian.name),
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                      child: FilledButton.icon(
                        icon: const Icon(Icons.move_to_inbox),
                        label: Text(strings.releaseMessage),
                        onPressed: () {},
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: ListView(
        children: [
          LargeTitleHeader(title: Strings.of(context).settings),
          NavigationRow(
            icon: Icons.family_restroom,
            title: Strings.of(context).guardianSetting,
            onTap: _openSetting,
          ),
          const Divider(height: 1),
          NavigationRow(
            icon: Icons.report_outlined,
            title: Strings.of(context).spamFolder,
            onTap: _openHidden,
          ),
        ],
      ),
    ),
  );
}
