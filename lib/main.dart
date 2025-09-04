import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import 'package:network_info_plus/network_info_plus.dart';
import 'package:path/path.dart' as p;
import 'server/server.dart';

void main() {
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: '局域网文件共享',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.blue),
        useMaterial3: true,
      ),
      home: const FileShareHomePage(),
    );
  }
}

class FileShareHomePage extends StatefulWidget {
  const FileShareHomePage({super.key});

  @override
  State<FileShareHomePage> createState() => _FileShareHomePageState();
}

class _FileShareHomePageState extends State<FileShareHomePage> {
  final FileShareServer _server = FileShareServer();
  final List<String> _sharedFiles = [];
  List<String> _ipAddressList = [];
  String _ipAddress = '获取中...';
  final int _port = 8080;
  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    _getIpAddress();
  }

  Future<void> _getIpAddress() async {
    try {
      List<String> ips = [InternetAddress.loopbackIPv4.address];
      if (Platform.isWindows) {
        NetworkInterface.list().then((interfaces) {
          for (var interface in interfaces) {
            ips.addAll(
              interface.addresses
                  .where((addr) => addr.type == InternetAddressType.IPv4)
                  .map((addr) => addr.address),
            );
          }
        });
      } else {
        final info = NetworkInfo();
        final wifiIp = await info.getWifiIP();
        if (wifiIp != null) {
          ips.add(wifiIp);
        }
      }

      setState(() {
        _ipAddressList = ips;
      });
    } catch (e) {
      setState(() {
        _ipAddress = '获取IP地址失败';
      });
    }
  }

  // 用于存储目录监听器的订阅
  final Map<String, StreamSubscription<FileSystemEvent>>
  _directorySubscriptions = {};

  Future<void> _pickFiles() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        allowMultiple: true,
        type: FileType.any,
      );

      if (result != null) {
        setState(() {
          // 添加所有选择的文件路径到共享列表
          for (final file in result.files) {
            if (file.path != null && !_sharedFiles.contains(file.path!)) {
              _sharedFiles.add(file.path!);
              // 检查是否为目录，如果是则启动监听
              _checkAndWatchDirectory(file.path!);
            }
          }
          // 更新服务器的共享文件列表
          _server.setSharedPaths(_sharedFiles);
        });
      }
    } catch (e) {
      _showSnackBar('选择文件失败: $e');
    }
  }

  // 检查路径是否为目录并启动监听
  void _checkAndWatchDirectory(String path) async {
    final fileType = await FileSystemEntity.type(path);
    if (fileType == FileSystemEntityType.directory) {
      _startDirectoryWatcher(path);
    }
  }

  // 启动目录监听器
  void _startDirectoryWatcher(String directoryPath) {
    // 如果已经有该目录的监听器，先取消
    if (_directorySubscriptions.containsKey(directoryPath)) {
      _directorySubscriptions[directoryPath]?.cancel();
    }

    final directory = Directory(directoryPath);
    // 监听目录变化，包括子目录
    final stream = directory.watch(recursive: true);

    final subscription = stream.listen((event) {
      // 当目录内容发生变化时，重新扫描目录并更新共享列表
      _refreshDirectoryContent(directoryPath);
    });

    _directorySubscriptions[directoryPath] = subscription;
  }

  // 刷新目录内容并更新共享列表
  void _refreshDirectoryContent(String directoryPath) {
    // 移除旧的目录下所有文件
    _sharedFiles.removeWhere((path) => path.startsWith(directoryPath));

    // 重新添加目录下所有文件
    final directory = Directory(directoryPath);
    final files = directory.listSync(recursive: true, followLinks: false);

    setState(() {
      for (final file in files) {
        if (file is File && !_sharedFiles.contains(file.path)) {
          _sharedFiles.add(file.path);
        }
      }
      // 更新服务器的共享文件列表
      _server.setSharedPaths(_sharedFiles);
    });
  }

  // 取消所有目录监听器
  void _cancelAllDirectoryWatchers() {
    for (final subscription in _directorySubscriptions.values) {
      subscription.cancel();
    }
    _directorySubscriptions.clear();
  }

  @override
  void dispose() {
    _cancelAllDirectoryWatchers();
    // 确保在应用关闭时停止服务器
    _server.stop();
    super.dispose();
  }

  Future<void> _pickDirectory() async {
    try {
      final result = await FilePicker.platform.getDirectoryPath();

      if (result != null) {
        final directory = Directory(result);
        // 检查是否为目录，如果是则启动监听
        _checkAndWatchDirectory(directory.path);
        final files = await _getAllFilesInDirectory(directory);

        setState(() {
          // 添加目录中的所有文件到共享列表
          for (final file in files) {
            if (!_sharedFiles.contains(file.path)) {
              _sharedFiles.add(file.path);
            }
          }
          // 更新服务器的共享文件列表
          _server.setSharedPaths(_sharedFiles);
        });
      }
    } catch (e) {
      _showSnackBar('选择目录失败: $e');
    }
  }

  Future<List<File>> _getAllFilesInDirectory(Directory directory) async {
    final List<File> files = [];
    try {
      final entities = directory.listSync(recursive: true);
      for (final entity in entities) {
        if (entity is File) {
          files.add(entity);
        }
      }
    } catch (e) {
      print('读取目录失败: $e');
    }
    return files;
  }

  void _removeFile(int index) {
    setState(() {
      _sharedFiles.removeAt(index);
      // 更新服务器的共享文件列表
      _server.setSharedPaths(_sharedFiles);
    });
  }

  Future<void> _toggleServer() async {
    setState(() {
      _isLoading = true;
    });

    try {
      if (_server.isRunning) {
        await _server.stop();
        _showSnackBar('服务器已停止');
      } else {
        await _server.start(port: _port);
        // 重新获取IP地址，确保显示最新的
        await _getIpAddress();
        _showSnackBar('服务器已启动');
      }
    } catch (e) {
      _showSnackBar('服务器操作失败: $e');
    } finally {
      setState(() {
        _isLoading = false;
      });
    }
  }

  void _showSnackBar(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('局域网文件共享')),
      body: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // IP地址和端口显示
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      '访问地址',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                      ),
                    ),
                    const SizedBox(height: 8),
                    (() {
                      if (_ipAddressList.isNotEmpty) {
                        return Column(
                          children: _ipAddressList
                              .map((ip) => Text('http://$ip:$_port'))
                              .toList(),
                        );
                      } else {
                        return Text(
                          'http://$_ipAddress:$_port',
                          style: const TextStyle(
                            fontSize: 18,
                            color: Colors.blue,
                          ),
                        );
                      }
                    })(),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),

            // 服务器控制按钮
            ElevatedButton(
              onPressed: _toggleServer,
              style: ElevatedButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 16),
                backgroundColor: _server.isRunning ? Colors.red : Colors.green,
              ),
              child: _isLoading
                  ? const CircularProgressIndicator()
                  : Text(
                      _server.isRunning ? '停止服务器' : '启动服务器',
                      style: const TextStyle(fontSize: 18),
                    ),
            ),
            const SizedBox(height: 24),

            // 文件选择按钮
            Row(
              children: [
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: _pickFiles,
                    icon: const Icon(Icons.file_upload),
                    label: const Text('添加文件'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: _pickDirectory,
                    icon: const Icon(Icons.folder_open),
                    label: const Text('添加目录'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 24),

            // 共享文件列表
            const Text(
              '共享文件列表',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: _sharedFiles.isEmpty
                  ? const Center(child: Text('暂无共享文件'))
                  : ListView.builder(
                      itemCount: _sharedFiles.length,
                      itemBuilder: (context, index) {
                        final filePath = _sharedFiles[index];
                        final fileName = p.basename(filePath);
                        return Card(
                          child: ListTile(
                            title: Text(
                              fileName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            subtitle: Text(
                              filePath,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            trailing: IconButton(
                              icon: const Icon(Icons.delete, color: Colors.red),
                              onPressed: () => _removeFile(index),
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
