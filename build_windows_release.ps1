# Windows Release 构建脚本

# 设置脚本执行策略（如果需要）
# Set-ExecutionPolicy -ExecutionPolicy RemoteSigned -Scope CurrentUser

# 打印欢迎信息
Write-Host "开始构建 Flutter Windows Release 版本..."

# 检查是否安装了 Flutter
try {
    $flutterVersion = flutter --version
    Write-Host "Flutter 已安装: $flutterVersion"
} catch {
    Write-Host "错误: 未找到 Flutter 命令。请确保 Flutter 已安装并添加到系统 PATH 中。" -ForegroundColor Red
    exit 1
}

# 确保依赖已安装
Write-Host "正在安装依赖..."
flutter pub get
if ($LASTEXITCODE -ne 0) {
    Write-Host "错误: 依赖安装失败。" -ForegroundColor Red
    exit 1
}

# 运行代码分析
Write-Host "正在运行代码分析..."
flutter analyze
if ($LASTEXITCODE -ne 0) {
    Write-Host "警告: 代码分析发现问题，但仍继续构建。" -ForegroundColor Yellow
}

# 清理之前的构建
Write-Host "正在清理之前的构建..."
flutter clean
if ($LASTEXITCODE -ne 0) {
    Write-Host "警告: 清理失败，但仍继续构建。" -ForegroundColor Yellow
}

# 构建 Windows Release 版本
Write-Host "正在构建 Windows Release 版本..."
flutter build windows --release
if ($LASTEXITCODE -ne 0) {
    Write-Host "错误: Windows Release 构建失败。" -ForegroundColor Red
    exit 1
}

# 构建成功后的信息
$buildOutputPath = Join-Path -Path $PSScriptRoot -ChildPath "build\windows\x64\runner\Release"
Write-Host "构建成功！" -ForegroundColor Green
Write-Host "构建输出目录: $buildOutputPath"
Write-Host "可执行文件路径: $buildOutputPath\net_file_share.exe"

# 可选: 显示构建产物大小信息
try {
    $exeSize = (Get-Item "$buildOutputPath\net_file_share.exe").Length / 1MB
    Write-Host "可执行文件大小: $([math]::Round($exeSize, 2)) MB"
} catch {
    Write-Host "无法获取文件大小信息。"
}

# 完成信息
Write-Host "Windows Release 版本构建完成！" -ForegroundColor Green