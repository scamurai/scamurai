import 'sms_filter.dart';

/// Stand-in filter for the App team until the real one lands (Mon 30 Nov).
///
/// Any message whose body contains "SCAM" is malicious; everything else is
/// safe.
class FakeSmsFilter implements SmsFilter {
  /// Creates the fake filter.
  const FakeSmsFilter();

  @override
  Verdict decide(Sms sms) =>
      sms.body.contains('SCAM') ? Verdict.malicious : Verdict.safe;
}
