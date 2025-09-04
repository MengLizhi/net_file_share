import 'dart:io';
import 'package:shelf/shelf.dart';
import 'package:shelf/shelf_io.dart' as shelf_io;
import 'package:shelf_router/shelf_router.dart';
import 'package:mime/mime.dart' as mime;
import 'dart:async';
import 'dart:convert'; // For utf8
import 'package:path/path.dart' as p; // For path operations

class FileShareServer {
  HttpServer? _server;
  List<String> _sharedPaths = []; // Store shared file/directory paths
  int _port = 8080;
  String _ipAddress = '0.0.0.0';

  // Add method to set shared paths from Flutter
  void setSharedPaths(List<String> paths) {
    _sharedPaths = paths;
    // Optionally re-render HTML if server is running
    // This requires a more complex setup, e.g., using WebSockets or periodically polling
  }

  Future<void> start({int port = 8080}) async {
    _port = port;
    final router = Router();

    // Route for serving the HTML file list
    router.get('/', (Request request) {
      final htmlContent = _generateHtmlList();
      return Response.ok(htmlContent, headers: {'Content-Type': 'text/html'});
    });

    // Route for downloading files
    router.get('/download/<filename>', (Request request, String filename) async {
      final filePath = _findSharedFilePath(Uri.decodeComponent(filename));
      if (filePath == null) {
        return Response.notFound('File not found');
      }

      final file = File(filePath);
      if (!await file.exists()) {
        return Response.notFound('File not found');
      }

      final contentType = mime.lookupMimeType(filePath);
      final fileLength = await file.length();
      
      return Response.ok(
        file.openRead(),
        headers: {
          HttpHeaders.contentTypeHeader: contentType ?? 'application/octet-stream',
          HttpHeaders.contentLengthHeader: fileLength.toString(),
          HttpHeaders.contentDisposition: 'attachment; filename="${Uri.encodeComponent(p.basename(filePath))}"',
          HttpHeaders.acceptRangesHeader: 'bytes',
          HttpHeaders.rangeHeader: 'bytes=0-${fileLength - 1}',
        },
      );
    });

    // Fallback for other routes if needed, or serve static files (more complex)
    router.all('/<ignore|.*>', (Request request) => Response.notFound('Not Found'));

    final handler = const Pipeline().addMiddleware(logRequests()).addHandler(router);

    try {
      _server = await shelf_io.serve(handler, '0.0.0.0', _port); // Listen on all interfaces
      print('Serving files on http://0.0.0.0:$_port');
    } catch (e) {
      print('Error starting server: $e');
      // Handle error, e.g., port already in use
    }
  }

  Future<void> stop() async {
    await _server?.close(force: true);
    _server = null;
    print('Server stopped.');
  }

  bool get isRunning => _server != null;
  int get port => _port;

  // Helper to generate HTML list
  String _generateHtmlList() {
    final buffer = StringBuffer();
    buffer.writeln('<!DOCTYPE html><html><head><title>局域网文件共享</title>');
    buffer.writeln('<style>');
    buffer.writeln('body { font-family: sans-serif; margin: 20px;}');
    buffer.writeln('ul { list-style: none; padding: 0; }');
    buffer.writeln('li { margin-bottom: 10px; padding: 8px; border: 1px solid #eee; }');
    buffer.writeln('a { text-decoration: none; color: #007bff; }');
    buffer.writeln('a:hover { text-decoration: underline; }');
    buffer.writeln('</style>');
    buffer.writeln('</head><body>');
    buffer.writeln('<h1>共享文件</h1>');

    if (_sharedPaths.isEmpty) {
      buffer.writeln('<p>当前没有共享的文件。</p>');
    } else {
      buffer.writeln('<ul>');
      for (final path in _sharedPaths) {
        final fileName = p.basename(path);
        buffer.writeln('<li><a href="/download/${Uri.encodeComponent(fileName)}">${fileName}</a></li>');
      }
      buffer.writeln('</ul>');
    }

    buffer.writeln('</body></html>');
    return buffer.toString();
  }

  // Helper to find the full path of a shared file by its name
  String? _findSharedFilePath(String filename) {
    for (final path in _sharedPaths) {
      if (p.basename(path) == filename) {
        return path;
      }
    }
    return null; // File not found in shared list
  }
}