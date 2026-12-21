import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

/// A single long-lived worker that performs file writes off the UI thread.
/// Spawn cost is paid once, on the first [warmUp] or [save].
class FileSaveWorker {
  static Future<SendPort>? _portFuture;

  /// Idempotent. Safe to call from several places.
  static Future<void> warmUp() => _port().then((_) {});

  static Future<SendPort> _port() {
    return _portFuture ??= _spawn().catchError((Object e) {
      _portFuture = null;
      throw e;
    });
  }

  static Future<SendPort> _spawn() async {
    final handshake = ReceivePort();
    await Isolate.spawn(_workerMain, handshake.sendPort);
    final port = await handshake.first as SendPort;
    handshake.close();
    return port;
  }

  /// Writes [bytes] to [path] through a temp file and an atomic rename.
  static Future<void> save(String path, Uint8List bytes) async {
    final port = await _port();
    final reply = ReceivePort();
    port.send((path, TransferableTypedData.fromList([bytes]), reply.sendPort));
    final error = await reply.first as String?;
    reply.close();
    if (error != null) throw FileSystemException(error, path);
  }
}

void _workerMain(SendPort handshake) {
  final inbox = ReceivePort();
  handshake.send(inbox.sendPort);

  inbox.listen((message) {
    final (String path, TransferableTypedData data, SendPort reply) = message;
    try {
      final bytes = data.materialize().asUint8List();
      final tmp = File('.$path.tmp');
      tmp.writeAsBytesSync(bytes, flush: true);
      tmp.renameSync(path);
      reply.send(null);
    } catch (e) {
      reply.send(e.toString());
    }
  });
}
