# 构建脚本说明

本项目包含两个构建脚本，用于方便地生成 Windows 平台的 Release 版本。

## 脚本文件

1. **build_windows_release.ps1** - PowerShell 脚本，包含完整的构建逻辑
2. **build_windows_release.bat** - 批处理文件，提供双击运行的便捷方式

## 使用方法

### 方法一：双击运行批处理文件

1. 找到项目根目录下的 `build_windows_release.bat` 文件
2. 双击该文件即可开始构建过程
3. 构建完成后，窗口会保持打开状态，方便查看结果

### 方法二：通过 PowerShell 直接运行

1. 打开 PowerShell 终端
2. 导航到项目根目录
3. 运行命令：`.uild_windows_release.ps1`

## 构建过程

构建脚本会执行以下步骤：

1. 检查 Flutter 是否正确安装
2. 安装项目依赖（`flutter pub get`）
3. 运行代码分析（`flutter analyze`）
4. 清理之前的构建文件（`flutter clean`）
5. 构建 Windows Release 版本（`flutter build windows --release`）
6. 显示构建结果信息

## 构建输出

构建成功后，可执行文件将位于以下路径：

`build\windows\x64\release\runner\net_file_share.exe`

## 注意事项

- 建议以管理员权限运行脚本以获得完整功能
- 构建过程需要联网下载必要的依赖
- 如果构建失败，请查看终端输出的错误信息