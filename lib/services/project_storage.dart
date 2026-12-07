import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';

class SavedDesignProject {
  const SavedDesignProject({
    required this.id,
    required this.name,
    required this.updatedAt,
    required this.imageFileName,
    this.layersJson = '[]',
    this.imageLayersJson = '[]',
    this.layerOrderJson = '[]',
    this.shapeLayersJson = '[]',
  });

  final String id;
  final String name;
  final DateTime updatedAt;
  final String imageFileName;
  final String layersJson;
  final String imageLayersJson;
  final String layerOrderJson;
  final String shapeLayersJson;

  factory SavedDesignProject.fromJson(Map<String, dynamic> json) {
    return SavedDesignProject(
      id: json['id'] as String,
      name: json['name'] as String,
      updatedAt: DateTime.parse(json['updatedAt'] as String),
      imageFileName: json['imageFileName'] as String,
      layersJson: json['layersJson'] as String? ?? '[]',
      imageLayersJson: json['imageLayersJson'] as String? ?? '[]',
      layerOrderJson: json['layerOrderJson'] as String? ?? '[]',
      shapeLayersJson: json['shapeLayersJson'] as String? ?? '[]',
    );
  }

  Map<String, Object?> toJson() => <String, Object?>{
        'id': id,
        'name': name,
        'updatedAt': updatedAt.toIso8601String(),
        'imageFileName': imageFileName,
        'layersJson': layersJson,
        'imageLayersJson': imageLayersJson,
        'layerOrderJson': layerOrderJson,
        'shapeLayersJson': shapeLayersJson,
      };
}

class ProjectStorage {
  ProjectStorage._();

  static Future<Directory> _directory() async {
    final documents = await getApplicationDocumentsDirectory();
    final directory = Directory('${documents.path}/AIStudioProjects');
    if (!await directory.exists()) {
      await directory.create(recursive: true);
    }
    return directory;
  }

  static Future<SavedDesignProject> save({
    required String name,
    required Uint8List imageBytes,
    String? existingId,
    String layersJson = '[]',
    String imageLayersJson = '[]',
    String layerOrderJson = '[]',
    String shapeLayersJson = '[]',
  }) async {
    final directory = await _directory();
    final now = DateTime.now();
    final id = existingId ?? now.microsecondsSinceEpoch.toString();
    final safeId = id.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '');
    if (safeId.isEmpty) throw ArgumentError('Invalid project id');

    const imageFileNamePrefix = 'project_';
    final imageFileName = '$imageFileNamePrefix$safeId.bin';
    final imageFile = File('${directory.path}/$imageFileName');
    final metadataFile = File('${directory.path}/$safeId.json');

    await imageFile.writeAsBytes(imageBytes, flush: true);
    final project = SavedDesignProject(
      id: safeId,
      name: name.trim().isEmpty ? 'تصميم بدون اسم' : name.trim(),
      updatedAt: now,
      imageFileName: imageFileName,
      layersJson: layersJson,
      imageLayersJson: imageLayersJson,
      layerOrderJson: layerOrderJson,
      shapeLayersJson: shapeLayersJson,
    );
    await metadataFile.writeAsString(
      jsonEncode(project.toJson()),
      flush: true,
    );
    return project;
  }

  static Future<List<SavedDesignProject>> list() async {
    final directory = await _directory();
    final projects = <SavedDesignProject>[];
    await for (final entity in directory.list(followLinks: false)) {
      if (entity is! File || !entity.path.endsWith('.json')) continue;
      try {
        final decoded = jsonDecode(await entity.readAsString());
        if (decoded is Map<String, dynamic>) {
          projects.add(SavedDesignProject.fromJson(decoded));
        }
      } on FormatException {
        // Ignore incomplete metadata and keep the rest of the project library.
      } on TypeError {
        // Ignore metadata from incompatible older project formats.
      }
    }
    projects.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    return projects;
  }

  static Future<Uint8List> readImage(SavedDesignProject project) async {
    final directory = await _directory();
    final file = File('${directory.path}/${project.imageFileName}');
    if (!await file.exists()) throw const FileSystemException('ملف المشروع غير موجود');
    return file.readAsBytes();
  }

  static Future<void> delete(SavedDesignProject project) async {
    final directory = await _directory();
    for (final name in <String>['${project.id}.json', project.imageFileName]) {
      final file = File('${directory.path}/$name');
      if (await file.exists()) await file.delete();
    }
  }
}
