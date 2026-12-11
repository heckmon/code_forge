part of 'lsp.dart';

class LspStreamConfig extends LspConfig {
  final StreamChannel channel;

  /// Whether the channel sends decoded JSON objects instead of JSON strings.
  ///
  /// DartPad's language-server channel transports decoded objects.
  final bool useJsonMessages;
  final Duration responseTimeout;
  late final StreamSubscription<dynamic> _channelSubscription;

  new({
    required this.channel,
    required super.workspacePath,
    required super.languageId,
    this.useJsonMessages = false,
    this.responseTimeout = const Duration(seconds: 15),
    super.capabilities,
    super.initializationOptions,
    super.workspaceConfiguration,
    super.disableWarning,
    super.disableError,
    super.enableDebugLogging,
  }) {
    _channelSubscription = channel.stream.listen(
      (message) {
        try {
          final decoded = message is String ? jsonDecode(message) : message;
          if (decoded is Map<String, dynamic>) {
            _responseController.add(decoded);
          } else if (decoded is Map) {
            _responseController.add(Map<String, dynamic>.from(decoded));
          } else {
            throw const FormatException('Expected an LSP message object.');
          }
        } on Object catch (error, stackTrace) {
          _responseController.addError(error, stackTrace);
        }
      },
      onError: (Object error, StackTrace stackTrace) {
        _responseController.addError(error, stackTrace);
      },
    );
  }

  @override
  void dispose() {
    _channelSubscription.cancel();
    channel.sink.close();
    _responseController.close();
  }

  @override
  Future<Map<String, dynamic>> sendRequest({
    required String method,
    required Map<String, dynamic> params,
  }) async {
    final id = _nextId++;
    final request = {
      'jsonrpc': '2.0',
      'id': id,
      'method': method,
      'params': params,
    };

    final response = Completer<Map<String, dynamic>>();
    late final StreamSubscription<Map<String, dynamic>> subscription;
    subscription = _responseController.stream.listen(
      (message) {
        if (message['id'] == id && !response.isCompleted) {
          response.complete(message);
        }
      },
      onError: (Object error, StackTrace stackTrace) {
        if (!response.isCompleted) response.completeError(error, stackTrace);
      },
    );
    final timer = Timer(responseTimeout, () {
      if (!response.isCompleted) {
        response.completeError(
          TimeoutException(
            'No response for LSP request "$method" (id $id).',
            responseTimeout,
          ),
        );
      }
    });
    try {
      channel.sink.add(useJsonMessages ? request : jsonEncode(request));
      return await response.future;
    } finally {
      timer.cancel();
      await subscription.cancel();
    }
  }

  @override
  Future<void> sendNotification({
    required String method,
    required Map<String, dynamic> params,
  }) async {
    final notification = {'jsonrpc': '2.0', 'method': method, 'params': params};
    channel.sink.add(useJsonMessages ? notification : jsonEncode(notification));
  }

  @override
  Future<Map<String, dynamic>> sendResponse(
    Object id,
    List<dynamic> result,
  ) async {
    final response = {'jsonrpc': '2.0', 'id': id, 'result': result};
    channel.sink.add(useJsonMessages ? response : jsonEncode(response));
    return response;
  }
}
