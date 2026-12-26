# Third-party licenses and attributions

The [MIT License](LICENSE) covers Scamurai’s original software and associated documentation. The components below retain the upstream notices and licenses. The resolved versions are recorded in [pubspec.lock](pubspec.lock) and in the Android release dependency inventory supplied with the APK.

## Flutter and Dart

| Component | License and notice |
|---|---|
| Flutter 3.44.0 framework, `flutter_localizations`, and `flutter_test` | BSD-3-Clause. [Flutter license](https://github.com/flutter/flutter/blob/3.44.0/LICENSE). `flutter_test` is development-only. |
| Flutter engine, Android embedding, and `sky_engine` | The Flutter engine has its own dependency notices. Keep the generated `assets/flutter_assets/NOTICES.Z` in the APK and distribute the readable Flutter notices from the submission package. [Flutter licensing FAQ](https://docs.flutter.dev/resources/faq#which-software-licenses-apply-to-flutter-and-its-dependencies). |
| [`cryptography` 2.9.0](https://pub.dev/packages/cryptography/versions/2.9.0/license) | Apache-2.0. Verifies signed list updates using Ed25519. |
| `ffi` 2.2.0, `typed_data` 1.4.0 | BSD-3-Clause, Dart project authors. Transitive dependencies of `cryptography`. |
| [`crypto` 3.0.8](https://pub.dev/packages/crypto/versions/3.0.8/license) | BSD-3-Clause, by the Dart team. Hashes the PIN. |
| `async`, `boolean_selector`, `characters`, `collection`, `flutter_lints`, `intl`, `leak_tracker`, `leak_tracker_flutter_testing`, `leak_tracker_testing`, `lints`, `matcher`, `meta`, `path`, `source_span`, `stack_trace`, `stream_channel`, `string_scanner`, `term_glyph`, `test_api`, `vm_service` | BSD-3-Clause. Each pinned package supplies its own copyright notice in its package `LICENSE`. |
| [`vector_math` 2.2.0](https://pub.dev/packages/vector_math/versions/2.2.0/license) | BSD-3-Clause with a zlib notice for included code. Preserve both notices. |
| [`clock` 1.1.2](https://pub.dev/packages/clock/versions/1.1.2/license), [`fake_async` 1.3.3](https://pub.dev/packages/fake_async/versions/1.3.3/license), [`material_color_utilities` 0.13.0](https://pub.dev/packages/material_color_utilities/versions/0.13.0/license) | Apache-2.0 with package-specific attribution. |

The generated Flutter engine notices include an MPL-2.0 notice for Dart’s fallback root certificates. The pinned Dart build enables that target on Linux, Windows, and Fuchsia. The Android artifact retains the upstream notice bundle. [Dart build rules](https://github.com/dart-lang/sdk/blob/98116461144f4429ab873f8497023a5ec3b08127/runtime/bin/BUILD.gn#L584-L590)

## Android release dependencies

The Flutter embedding resolves AndroidX Activity, Annotation, Arch Core, Collection, Concurrent, Core, CustomView, ExifInterface, Fragment, Interpolator, Lifecycle, Loader, ProfileInstaller, SavedState, Startup, Tracing, VersionedParcelable, ViewPager, and Window components. It also resolves Kotlin standard libraries, Kotlin coroutines, JetBrains annotations, JSpecify, ReLinker, and Guava ListenableFuture. These artifacts use [Apache-2.0](https://www.apache.org/licenses/LICENSE-2.0.html). The submission package contains the exact Maven coordinates, the Apache-2.0 text, and applicable upstream notices.

## Data

The non-Latin website endings in `lib/filter/link_finder.dart` come from IANA's list of top-level domains, taken from the npm package [`tlds` 1.261.0](https://www.npmjs.com/package/tlds/v/1.261.0) (MIT).

## Assets

- **Offline scam blocklist**. The [filter source table](lib/filter/README.md#blocklist-sources) records the source, confidence level and license status for each hostname. Only hostnames are bundled.
- **Material Icons**, copyright 2019 Google LLC. The font is from [Flutter 3.44.0’s pinned fonts archive](https://storage.googleapis.com/flutter_infra_release/flutter/fonts/3012db47f3130e62f7cc0beabff968a33cbec8d8/fonts.zip), whose `MaterialIcons_LICENSE.txt` specifies [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). Flutter subsets the font in the release APK. The submission package carries the upstream font license.
- **Flutter launcher artwork and Android template**. The stock launcher PNGs in `android/app/src/main/res/mipmap-*/` match the Flutter Android template and retain the [Flutter template notice](docs/licenses/flutter-template.txt). The Flutter name and logo are subject to [Google’s Flutter brand guidelines](https://docs.flutter.dev/brand).

## Hostname reputation server

[`tldts` and `tldts-core`](https://github.com/remusao/tldts) 7.6.10 determine
the registrable domain for registration checks. Both are MIT-licensed,
copyright © 2017 Thomas Parisot and 2018 Rémi Berson. The packages include
their license notices. Versions are pinned in [server/package-lock.json](server/package-lock.json).

## Build and CI tools

| Tool | License |
|---|---|
| [Gradle 9.1.0](https://github.com/gradle/gradle/blob/v9.1.0/LICENSE), [Android Gradle Plugin 9.0.1](https://developer.android.com/build/releases/agp-9-0-0-release-notes), [Kotlin Gradle plugin 2.3.20](https://github.com/JetBrains/kotlin/tree/v2.3.20/license) | Apache-2.0 |
| [`actions/checkout@v5`](https://github.com/actions/checkout/blob/v5/LICENSE) | MIT |
| [`actions/setup-node@v4`](https://github.com/actions/setup-node/blob/v4/LICENSE) | MIT |
| [`subosito/flutter-action@v2`](https://github.com/subosito/flutter-action/blob/v2/LICENSE) | MIT |
| [`actions/setup-java@v4`](https://github.com/actions/setup-java/blob/v4/LICENSE), [`actions/upload-artifact@v4`](https://github.com/actions/upload-artifact/blob/v4/LICENSE), [`actions/download-artifact@v4`](https://github.com/actions/download-artifact/blob/v4/LICENSE) | MIT |
| [`reactivecircus/android-emulator-runner@v2`](https://github.com/ReactiveCircus/android-emulator-runner/blob/v2/LICENSE) | Apache-2.0 |

## Scam-call research

| Component | License and notice |
| --- | --- |
| Synthetic transcripts by Pitipat Gumphusiri and Tuul Triyason | MIT at the [pinned GitHub source](https://github.com/BothBosu/Synthetic-Data-for-Scam-Detection-Leveraging-LLMs-to-Train-Deep-Learning-Models/tree/c27b7220cf709dedb5a9f4e6b816854d744dae41). The notebook downloads only synthetic data. The committed ASR cache includes source excerpts and machine transcriptions. [Retained MIT notice](research/experiment/data/LICENSE-transcripts-MIT.txt). |
| NumPy 2.3.5, pandas 2.3.3, SciPy 1.18.1 and scikit-learn 1.7.2 | BSD-3-Clause. Used by the offline experiment. |
| ipykernel 7.1.0 and nbconvert 7.17.1 | BSD-3-Clause. Notebook execution tools. |
| Piper LibriTTS-R and Whisper tiny.en | The source archive used these models to generate the ASR cache. [Piper model card and training-data attribution](https://huggingface.co/rhasspy/piper-voices/blob/main/en/en_US/libritts_r/medium/MODEL_CARD) and [Whisper MIT license](https://github.com/openai/whisper/blob/main/LICENSE). |

## Adding dependencies or copied material

Record new dependencies and copied material here and retain their original notices. For directly selected code and packages, use MIT, BSD, or Apache-2.0 unless the team approves another license. [Fossify Messages](https://github.com/FossifyOrg/Messages/blob/main/LICENSE) is GPL-3.0 and is a reference only.
