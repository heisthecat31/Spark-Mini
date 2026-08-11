import 'dart:ffi' as ffi;
import 'dart:io';
import 'package:ffi/ffi.dart';

// Typedefs for C functions
typedef TapeCreateC = ffi.Uint64 Function(ffi.Pointer<Utf8> path, ffi.Int64 startUnixMs);
typedef TapeCreateDart = int Function(ffi.Pointer<Utf8> path, int startUnixMs);

typedef TapeWriteFrameC = ffi.Int32 Function(ffi.Uint64 handle, ffi.Int64 timestampMs, ffi.Pointer<Utf8> jsonStr);
typedef TapeWriteFrameDart = int Function(int handle, int timestampMs, ffi.Pointer<Utf8> jsonStr);

typedef TapeCloseC = ffi.Int32 Function(ffi.Uint64 handle);
typedef TapeCloseDart = int Function(int handle);

class TapeFFI {
  static TapeFFI _instance;
  ffi.DynamicLibrary _lib;
  TapeCreateDart _tapeCreate;
  TapeWriteFrameDart _tapeWriteFrame;
  TapeCloseDart _tapeClose;
  bool _isInitialized = false;

  TapeFFI._() {
    _loadLibrary();
  }

  static TapeFFI get instance {
    if (_instance == null) {
      _instance = TapeFFI._();
    }
    return _instance;
  }

  bool get isReady => _isInitialized;

  void _loadLibrary() {
    String libName = 'tape.dll';
    if (Platform.isLinux || Platform.isAndroid) {
      libName = 'libtape.so';
    } else if (Platform.isMacOS || Platform.isIOS) {
      libName = 'libtape.dylib';
    }

    try {
      _lib = ffi.DynamicLibrary.open(libName);
      _tapeCreate = _lib.lookupFunction<TapeCreateC, TapeCreateDart>('TapeCreate');
      _tapeWriteFrame = _lib.lookupFunction<TapeWriteFrameC, TapeWriteFrameDart>('TapeWriteFrame');
      _tapeClose = _lib.lookupFunction<TapeCloseC, TapeCloseDart>('TapeClose');
      _isInitialized = true;
      print('Successfully loaded tape FFI library.');
    } catch (e) {
      print('Failed to load $libName: $e');
      _isInitialized = false;
    }
  }

  int createTape(String path, int startUnixMs) {
    if (!_isInitialized) return 0;
    final pathPtr = path.toNativeUtf8();
    try {
      return _tapeCreate(pathPtr, startUnixMs);
    } finally {
      calloc.free(pathPtr);
    }
  }

  int writeFrame(int handle, int timestampMs, String jsonStr) {
    if (!_isInitialized || handle == 0) return -1;
    final jsonPtr = jsonStr.toNativeUtf8();
    try {
      return _tapeWriteFrame(handle, timestampMs, jsonPtr);
    } finally {
      calloc.free(jsonPtr);
    }
  }

  int closeTape(int handle) {
    if (!_isInitialized || handle == 0) return -1;
    return _tapeClose(handle);
  }
}
