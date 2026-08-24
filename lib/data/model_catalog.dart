import 'package:flutter/material.dart';
import 'package:flutter_gemma/flutter_gemma.dart';

/// A downloadable LiteRT-LM bundle.
///
/// [sizeBytes] is the figure Hugging Face reports for the file and is used both
/// for the size label and for the pre-download free-space check, so it must
/// match the real artifact.
@immutable
class CatalogModel {
  const CatalogModel({
    required this.id,
    required this.name,
    required this.url,
    required this.sizeBytes,
    required this.quantization,
    required this.modelType,
    required this.icon,
    required this.accent,
    required this.supportsThinking,
    required this.supportsFunctionCalls,
    required this.recommendedContext,
    this.minRamGb = 4,
    this.description = '',
    this.isGated = false,
  });

  final String id;
  final String name;
  final String url;
  final int sizeBytes;
  final String quantization;
  final ModelType modelType;
  final IconData icon;
  final Color accent;
  final bool supportsThinking;
  final bool supportsFunctionCalls;
  final int recommendedContext;
  final int minRamGb;
  final String description;

  /// Gated repos need a Hugging Face token before the download will succeed.
  final bool isGated;

  /// Filename the bundle lands under on disk. flutter_gemma keys installed
  /// models by this basename.
  String get fileName => url.split('/').last.split('?').first;

  /// Decimal MB/GB, matching how Hugging Face reports these files so the label
  /// agrees with what users see on the model page.
  String get sizeLabel {
    const mb = 1000 * 1000;
    if (sizeBytes >= 1000 * mb) {
      return '${(sizeBytes / (1000 * mb)).toStringAsFixed(1)} GB';
    }
    return '${(sizeBytes / mb).round()} MB';
  }

  String get subtitle => '$sizeLabel • $quantization';
}

/// The models offered on the Models screen.
///
/// Qwen3 0.6B leads because it is the app's default: small, multilingual, and
/// the only one in this list with both reasoning and tool calling.
class ModelCatalog {
  const ModelCatalog._();

  static const String qwen3DefaultId = 'qwen3-0.6b-dynamic-int4';

  static const List<CatalogModel> all = <CatalogModel>[
    CatalogModel(
      id: qwen3DefaultId,
      name: 'Qwen3 0.6B',
      url:
          'https://huggingface.co/litert-community/Qwen3-0.6B/resolve/main/Qwen3-0.6B_dynamic_wi4b32_afp32.litertlm',
      sizeBytes: 344437808,
      quantization: 'int4 dynamic',
      modelType: ModelType.qwen3,
      icon: Icons.auto_awesome,
      accent: Color(0xFF7C6CF6),
      supportsThinking: true,
      supportsFunctionCalls: true,
      recommendedContext: 4096,
      description:
          'Compact multilingual chat with reasoning and tool calling. The '
          'smallest Qwen3 bundle — best starting point on any phone.',
    ),
    CatalogModel(
      id: 'qwen3-0.6b-mixed-int4',
      name: 'Qwen3 0.6B (Balanced)',
      url:
          'https://huggingface.co/litert-community/Qwen3-0.6B/resolve/main/qwen3_0_6b_mixed_int4.litertlm',
      sizeBytes: 497664000,
      quantization: 'mixed int4',
      modelType: ModelType.qwen3,
      icon: Icons.auto_awesome,
      accent: Color(0xFF7C6CF6),
      supportsThinking: true,
      supportsFunctionCalls: true,
      recommendedContext: 4096,
      minRamGb: 6,
      description:
          'Same model with more precision kept in the sensitive layers. '
          'Noticeably steadier answers for a little more memory.',
    ),
    CatalogModel(
      id: 'qwen3-0.6b-full',
      name: 'Qwen3 0.6B (Quality)',
      url:
          'https://huggingface.co/litert-community/Qwen3-0.6B/resolve/main/Qwen3-0.6B.litertlm',
      sizeBytes: 614236160,
      quantization: 'int8 mixed',
      modelType: ModelType.qwen3,
      icon: Icons.auto_awesome,
      accent: Color(0xFF7C6CF6),
      supportsThinking: true,
      supportsFunctionCalls: true,
      recommendedContext: 4096,
      minRamGb: 8,
      description:
          'Highest-fidelity Qwen3 0.6B bundle. Recommended only on devices '
          'with 8 GB of RAM or more.',
    ),
    CatalogModel(
      id: 'gemma3-1b-it',
      name: 'Gemma 3 1B',
      url:
          'https://huggingface.co/litert-community/Gemma3-1B-IT/resolve/main/Gemma3-1B-IT_multi-prefill-seq_q4_ekv4096.litertlm',
      sizeBytes: 584417280,
      quantization: 'int4',
      modelType: ModelType.gemmaIt,
      icon: Icons.blur_on,
      accent: Color(0xFF4C8DF6),
      supportsThinking: false,
      supportsFunctionCalls: true,
      recommendedContext: 4096,
      minRamGb: 6,
      isGated: true,
      description:
          'Google\'s balanced 1B instruction-tuned model. Needs a Hugging '
          'Face token with access granted on the model page.',
    ),
    CatalogModel(
      id: 'gemma3-270m-it',
      name: 'Gemma 3 270M',
      url:
          'https://huggingface.co/litert-community/gemma-3-270m-it/resolve/main/gemma3-270m-it-q8.litertlm',
      sizeBytes: 304005120,
      quantization: 'int8',
      modelType: ModelType.gemmaIt,
      icon: Icons.blur_on,
      accent: Color(0xFF4C8DF6),
      supportsThinking: false,
      supportsFunctionCalls: false,
      recommendedContext: 2048,
      minRamGb: 3,
      isGated: true,
      description:
          'Tiny and very fast. Good for short replies and simple phrasing '
          'tasks on low-end devices.',
    ),
  ];

  static CatalogModel byId(String id) =>
      all.firstWhere((m) => m.id == id, orElse: () => defaultModel);

  static CatalogModel? tryById(String id) {
    for (final m in all) {
      if (m.id == id) return m;
    }
    return null;
  }

  static CatalogModel? byFileName(String fileName) {
    for (final m in all) {
      if (m.fileName == fileName) return m;
    }
    return null;
  }

  static CatalogModel get defaultModel => all.first;
}
