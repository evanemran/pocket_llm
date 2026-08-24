import 'package:flutter_gemma/flutter_gemma.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pocket_llm/data/model_catalog.dart';

void main() {
  test('model ids are unique', () {
    final ids = ModelCatalog.all.map((m) => m.id).toList();
    expect(ids.toSet(), hasLength(ids.length));
  });

  test('every entry points at a resolvable .litertlm bundle', () {
    for (final model in ModelCatalog.all) {
      expect(
        model.url,
        endsWith('.litertlm'),
        reason: '${model.id} must be a LiteRT-LM bundle',
      );
      // /blob/ URLs return an HTML page rather than the file.
      expect(
        model.url,
        contains('/resolve/'),
        reason: '${model.id} must use a /resolve/ download URL',
      );
      expect(Uri.parse(model.url).isAbsolute, isTrue);
    }
  });

  test('sizes are real byte counts, not round guesses', () {
    for (final model in ModelCatalog.all) {
      // Anything under 100 MB or over 4 GB would be wrong for this catalogue,
      // and an exact multiple of 1 MB means someone typed an estimate.
      expect(model.sizeBytes, greaterThan(100 * 1000 * 1000));
      expect(model.sizeBytes, lessThan(4 * 1000 * 1000 * 1000));
      expect(
        model.sizeBytes % (1024 * 1024),
        isNot(0),
        reason: '${model.id} size looks like a guessed round number',
      );
    }
  });

  test('the default model is the ungated Qwen3 bundle', () {
    final model = ModelCatalog.defaultModel;

    expect(model.id, ModelCatalog.qwen3DefaultId);
    expect(model.modelType, ModelType.qwen3);
    expect(model.isGated, isFalse);
    expect(model.supportsThinking, isTrue);
  });

  test('filenames are derived from the URL and stay unique', () {
    final names = ModelCatalog.all.map((m) => m.fileName).toList();

    expect(names.toSet(), hasLength(names.length));
    expect(
      ModelCatalog.defaultModel.fileName,
      'Qwen3-0.6B_dynamic_wi4b32_afp32.litertlm',
    );
  });

  test('lookup by filename round-trips', () {
    for (final model in ModelCatalog.all) {
      expect(ModelCatalog.byFileName(model.fileName)?.id, model.id);
    }
    expect(ModelCatalog.byFileName('not-a-model.litertlm'), isNull);
  });

  test('size labels use decimal units, matching Hugging Face', () {
    expect(ModelCatalog.byId(ModelCatalog.qwen3DefaultId).sizeLabel, '344 MB');
    expect(
      ModelCatalog.byId(ModelCatalog.qwen3DefaultId).subtitle,
      '344 MB • int4 dynamic',
    );
  });

  test('unknown ids fall back to the default rather than throwing', () {
    expect(ModelCatalog.byId('nonexistent').id, ModelCatalog.qwen3DefaultId);
    expect(ModelCatalog.tryById('nonexistent'), isNull);
  });
}
