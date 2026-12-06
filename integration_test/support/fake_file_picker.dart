import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';

export 'package:file_picker/file_picker.dart' show FilePickerPlatform;

/// Headless [FilePickerPlatform] for widget tests: it never opens a native dialog.
///
/// - `pickFile` / `pickFiles` return [pickResult] (build one with [pickedFile]); `null`
///   models the user cancelling the open dialog.
/// - `saveFile` writes the bytes to [savePath] and returns its `file:` Uri, like the
///   desktop picker of file_picker 13; `null` models cancelling the save dialog.
///
/// Both members log their call count so a test can assert the screen actually
/// reached the OS seam. Register it with
/// `FilePickerPlatform.instance = FakeFilePicker(...)` (each test file runs in
/// its own isolate, so it does not leak).
class FakeFilePicker extends FilePickerPlatform {
  FakeFilePicker({this.pickResult, this.savePath});

  List<PlatformFile>? pickResult;
  String? savePath;

  int pickCalls = 0;
  int saveCalls = 0;

  @override
  Future<PlatformFile?> pickFile({
    String? dialogTitle,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    Function(FilePickerStatus)? onFileLoading,
    int compressionQuality = 0,
    AndroidOptions androidOptions = const AndroidOptions(),
    DarwinOptions darwinOptions = const DarwinOptions(),
    WindowsOptions windowsOptions = const WindowsOptions(),
    LinuxOptions linuxOptions = const LinuxOptions(),
    WebOptions webOptions = const WebOptions(),
  }) async {
    pickCalls++;
    final files = pickResult;
    return files == null || files.isEmpty ? null : files.first;
  }

  @override
  Future<List<PlatformFile>> pickFiles({
    String? dialogTitle,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    Function(FilePickerStatus)? onFileLoading,
    int compressionQuality = 0,
    AndroidOptions androidOptions = const AndroidOptions(),
    DarwinOptions darwinOptions = const DarwinOptions(),
    WindowsOptions windowsOptions = const WindowsOptions(),
    LinuxOptions linuxOptions = const LinuxOptions(),
    WebOptions webOptions = const WebOptions(),
  }) async {
    pickCalls++;
    return pickResult ?? const [];
  }

  @override
  Future<Uri?> saveFile({
    required String fileName,
    required Uint8List bytes,
    required String mimeType,
    String? dialogTitle,
    String? initialDirectory,
    Function(FilePickerStatus)? onFileSaving,
    WindowsOptions windowsOptions = const WindowsOptions(),
    LinuxOptions linuxOptions = const LinuxOptions(),
    WebOptions webOptions = const WebOptions(),
  }) async {
    saveCalls++;
    final path = savePath;
    if (path == null) return null;
    await File(path).writeAsBytes(bytes);
    return Uri.file(path);
  }
}

/// A single in-memory picked file, what the real picker hands back.
List<PlatformFile> pickedFile(String name, Uint8List bytes) => [_MemoryFile(name, bytes)];

final class _MemoryFile extends PlatformFile {
  _MemoryFile(this.name, this._bytes);

  @override
  final String name;
  final Uint8List _bytes;

  @override
  Uri get uri => Uri.parse('memory:$name');

  @override
  Never get xFile => throw UnimplementedError('las pruebas leen con readAsBytes');

  @override
  int? lengthSync() => _bytes.length;

  @override
  Future<int?> length() async => _bytes.length;

  @override
  Future<Uint8List> readAsBytes() async => _bytes;

  @override
  Stream<Uint8List> readAsByteStream() => Stream.value(_bytes);
}
