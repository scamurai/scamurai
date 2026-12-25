# Send test between two Android emulators (T-4.2.1, issue #86)

**Result: pass in both directions**, 14 Dec 2026.

## Setup

| | |
|---|---|
| App | SafeSMS debug APK (`com.safesms.app`, 0.1.0) built from `develop` at `bbc9e81`, default SMS app on both emulators |
| Emulator | Android Emulator 36.5.10 on Windows 11 |
| System image | `system-images;android-29;google_apis;x86_64` (Android 10, API 29, the app's minSdk) |
| Emulator A | AVD `SMS29_A`, Pixel 3a, console port 5554, number +1 555-521-5554 |
| Emulator B | AVD `SMS29_B`, Pixel 3a, console port 5556, number +1 555-521-5556 |

Both were started with `-no-snapshot`.

## Result

Messages were written and sent inside SafeSMS.

| Direction | Typed recipient | Sender | Receiver | Arrival |
|---|---|---|---|---|
| A to B, "Test 86 A to B" | `5556` | Shown in the conversation, no "not sent" box, SMS store `type=2` (sent) | Arrived from +15555215554, shown in the SafeSMS inbox and conversation | about 1.4 s |
| B to A, "Test 86 B to A" | `5554` | Shown in the conversation, no "not sent" box, SMS store `type=2` (sent) | Arrived from +15555215556, shown in the SafeSMS inbox and conversation | about 4.5 s |

Arrival is the difference between the two emulators' SMS store timestamps.

SMS store rows (`content://sms`) after the test:

```
A (emulator-5554)
address=5556,          type=2, body=Test 86 A to B, date=1797236933904
address=+15555215556,  type=1, body=Test 86 B to A, date=1797237219070

B (emulator-5556)
address=+15555215554,  type=1, body=Test 86 A to B, date=1797236935286
address=+15555215554,  type=2, body=Test 86 B to A, date=1797237214536
```

## How to repeat it

1. Create two AVDs from an **Android 10 (API 29)** image and start them on
   console ports 5554 and 5556.
2. Install SafeSMS on both and make it the default SMS app.
3. On A, tap "new message", type `5556` (B's console port), write and send.
4. On B, open the conversation and reply.

## What does not work, and why

These cost several failed runs, so they are written down:

- **Android 15 and 17 images (API 35, 37) cannot send SMS to each other**
  on emulator 36.5.10. The sender reports "sent" and nothing arrives.
  Google's own Messages app fails the same way, with the port number, the
  full number, and separate `-phone-number` values. These images use the
  emulator's newer "modem simulator"; the Android 10 image uses the classic
  emulator modem, which passes SMS between emulators by console port.
- **The console ports must be in 5554-5584.** On other ports (6450, 6452)
  the emulators boot but SMS between them never arrives.
- **Windows can reserve those ports.** If the emulators cannot open
  5554/5556, check `netsh int ipv4 show excludedportrange protocol=tcp`.
  A restart of the PC moved the reserved range away.
- Receiving alone can be checked on any image with the emulator console
  (`adb emu sms send <number> <text>`).

## Observation

On A, the message sent to `5556` and the reply received from
`+15555215556` showed as two separate conversations. On B the reply joined
the existing conversation. This only happens with emulator numbers (a short
port number that comes back as a full number), not with real phone numbers,
so it is noted here and not treated as a defect.
