part of 'lsp.dart';

class LspStreamConfig extends LspConfig {
  final StreamChannel channel;

  new({
    required this.channel,
    required super.workspacePath,
    required super.languageId,
    super.capabilities,
    super.initializationOptions,
    super.workspaceConfiguration,
    super.disableWarning,
    super.disableError,
    super.enableDebugLogging,
  });

  @override
  void dispose() {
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

    channel.sink.add(jsonEncode(request));

    return await _responseController.stream.firstWhere((response) {
      return response['id'] == id;
    }, orElse: () => throw TimeoutException('No response for request $id'));
  }

  @override
  Future<void> sendNotification({
    required String method,
    required Map<String, dynamic> params,
  }) async {
    channel.sink.add(
      jsonEncode({'jsonrpc': '2.0', 'method': method, 'params': params}),
    );
  }

  @override
  Future<Map<String, dynamic>> sendResponse(
    Object id,
    List<dynamic> result,
  ) async {
    final request = {'jsonrpc': '2.0', 'id': id, "result": result};

    channel.sink.add(jsonEncode(request));
    return request;
  }
}
