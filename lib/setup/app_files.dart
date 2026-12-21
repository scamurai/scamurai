import 'dart:io';

/// The app's own files folder on Android, where the background engine keeps
/// its files (`filesDir` in `SmsBackgroundEngine.kt`).
///
/// The screens have no channel that gives this path. On Android,
/// [Directory.systemTemp] is the app's cache folder, and the files folder is
/// next to it.
Directory appFilesDirectory() =>
    Directory('${Directory.systemTemp.parent.path}/files');
