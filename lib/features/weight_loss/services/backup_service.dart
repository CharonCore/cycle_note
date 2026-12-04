// lib/features/weight_loss/services/backup_service.dart
//
// 完整备份的打包与还原：把 8 张表打成 ZIP，经 SAF 交给用户自己保管。
//
// 为什么不再直接写 App 私有目录：
//   getApplicationDocumentsDirectory() 在 Android 上是
//   /data/data/com.yueji.note/app_flutter —— 文件管理器看不到，
//   卸载 App 会被系统一起删掉。那种"导出"其实只防升级回滚，不能算备份。
//
// 现在的链路：
//   导出：8 张表 → CSV（含 BOM/CRLF）→ ZIP → SAF「保存到...」→ 用户选位置
//   导入：SAF「选择文件」→ ZIP → 解压 → 逐文件交给 ImportService（幂等去重）
//
// ZIP 内结构：
//   manifest.json                    版本、导出时间、各表条数
//   yueji_weight_<stamp>.csv
//   yueji_exercise_<stamp>.csv
//   yueji_meal_<stamp>.csv
//   yueji_period_cycles_<stamp>.csv
//   yueji_period_days_<stamp>.csv
//   yueji_body_profile_<stamp>.csv
//   yueji_custom_foods_<stamp>.csv
//   yueji_calorie_budgets_<stamp>.csv
//
// CSV 而非 JSON 的原因：用户能直接用 Excel 打开核对，
// 而且现有 ImportService 的解析/去重逻辑可以直接复用。

import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:flutter/services.dart';

import '../../../data/local/database/app_database.dart';
import 'export_service.dart';

/// 备份格式版本。将来结构变化时靠它决定如何兼容。
const int kBackupFormatVersion = 1;

/// ZIP 里 manifest.json 的文件名。
const String kManifestName = 'manifest.json';

/// 一次导出的结果。
class BackupExportResult {
  const BackupExportResult({
    required this.fileName,
    required this.bytes,
    required this.counts,
    this.savedUri,
  });

  final String fileName;
  final Uint8List bytes;
  final Map<String, int> counts;

  /// SAF 返回的 Uri；null 表示用户取消了保存。
  final String? savedUri;

  bool get saved => savedUri != null;

  int get totalRecords => counts.values.fold(0, (a, b) => a + b);
}

/// 一次导入的结果（按表统计）。
class BackupImportResult {
  const BackupImportResult({
    required this.imported,
    required this.skipped,
    required this.messages,
    this.manifest,
  });

  final Map<String, int> imported;
  final Map<String, int> skipped;
  final List<String> messages;
  final Map<String, dynamic>? manifest;

  int get totalImported => imported.values.fold(0, (a, b) => a + b);
  int get totalSkipped => skipped.values.fold(0, (a, b) => a + b);
}

class BackupService {
  const BackupService();

  static const MethodChannel _channel =
      MethodChannel('com.yueji.note/backup');

  // ---------------- 导出 ----------------

  /// 打包 8 张表为 ZIP 字节，并弹 SAF 让用户选保存位置。
  ///
  /// 返回 null 表示用户在系统对话框里取消了。
  Future<BackupExportResult?> exportAndSave(AppDatabase db) async {
    final stamp = _stamp(DateTime.now());
    final csvs = await const ExportService().buildAllCsv(db, stamp: stamp);
    final counts = await const ExportService().countAll(db);

    final manifest = <String, dynamic>{
      'formatVersion': kBackupFormatVersion,
      'appVersion': _appVersion,
      'exportedAt': DateTime.now().toIso8601String(),
      'counts': counts,
      'files': csvs.keys.toList(),
    };

    final archive = Archive();
    void addText(String name, String content) {
      // CSV 已含 BOM；manifest 用纯 UTF-8
      final bytes = name == kManifestName
          ? utf8.encode(content)
          : utf8.encode(content);
      archive.addFile(ArchiveFile(name, bytes.length, bytes));
    }

    addText(
      kManifestName,
      const JsonEncoder.withIndent('  ').convert(manifest),
    );
    csvs.forEach(addText);

    final zipBytes = ZipEncoder().encode(archive);
    final data = Uint8List.fromList(zipBytes);
    final fileName = 'yueji-backup-$stamp.zip';

    String? savedUri;
    try {
      savedUri = await _channel.invokeMethod<String>(
        'saveZip',
        {'fileName': fileName, 'bytes': data},
      );
    } on MissingPluginException {
      // 测试环境没有原生实现，返回字节让调用方自己处理
      savedUri = null;
    } on PlatformException catch (e) {
      throw BackupException('保存失败：${e.message ?? e.code}');
    }

    return BackupExportResult(
      fileName: fileName,
      bytes: data,
      counts: counts,
      savedUri: savedUri,
    );
  }

  // ---------------- 导入 ----------------

  /// 弹 SAF 选择备份 ZIP，解压后返回各表原文。
  ///
  /// 返回 null 表示用户取消。
  Future<Map<String, String>?> pickAndUnzip() async {
    Uint8List? bytes;
    try {
      bytes = await _channel.invokeMethod<Uint8List>('pickZip');
    } on MissingPluginException {
      return null;
    } on PlatformException catch (e) {
      throw BackupException('读取失败：${e.message ?? e.code}');
    }
    if (bytes == null) return null;

    Archive archive;
    try {
      archive = ZipDecoder().decodeBytes(bytes, verify: true);
    } catch (e) {
      throw BackupException('不是有效的 ZIP：$e');
    }

    final result = <String, String>{};
    for (final f in archive) {
      if (!f.isFile) continue;
      final name = f.name.split('/').last; // 兼容被打包工具加前缀
      if (!name.endsWith('.csv') && name != kManifestName) continue;
      final data = f.content as List<int>;
      result[name] = utf8.decode(data, allowMalformed: true);
    }

    if (!result.keys.any((k) => k.endsWith('.csv'))) {
      throw BackupException('ZIP 里没有找到 CSV 数据文件');
    }
    return result;
  }

  /// 解析 manifest（没有则返回 null）。
  static Map<String, dynamic>? parseManifest(Map<String, String> files) {
    final raw = files[kManifestName];
    if (raw == null) return null;
    try {
      final decoded = jsonDecode(raw);
      return decoded is Map<String, dynamic> ? decoded : null;
    } catch (_) {
      return null;
    }
  }

  // ---------------- 内部 ----------------

  static const String _appVersion =
      String.fromEnvironment('APP_VERSION', defaultValue: '1.1.4');

  static String _stamp(DateTime now) =>
      '${now.year}'
      '${now.month.toString().padLeft(2, '0')}'
      '${now.day.toString().padLeft(2, '0')}_'
      '${now.hour.toString().padLeft(2, '0')}'
      '${now.minute.toString().padLeft(2, '0')}';
}

class BackupException implements Exception {
  const BackupException(this.message);
  final String message;
  @override
  String toString() => message;
}
