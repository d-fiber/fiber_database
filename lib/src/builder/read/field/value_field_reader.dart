// Copyright (C) 2026 Fiber
//
// All rights reserved. This script, including its code and logic, is the
// exclusive property of Fiber. Redistribution, reproduction,
// or modification of any part of this script is strictly prohibited
// without prior written permission from Fiber.
//
// Conditions of use:
// - The code may not be copied, duplicated, or used, in whole or in part,
//   for any purpose without explicit authorization.
// - Redistribution of this code, with or without modification, is not
//   permitted unless expressly agreed upon by Fiber.
// - The name "Fiber" and any associated branding, logos, or
//   trademarks may not be used to endorse or promote derived products
//   or services without prior written approval.
//
// Disclaimer:
// THIS SCRIPT AND ITS CODE ARE PROVIDED "AS IS" WITHOUT WARRANTY OF ANY KIND,
// EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO WARRANTIES OF MERCHANTABILITY,
// FITNESS FOR A PARTICULAR PURPOSE, OR NON-INFRINGEMENT. IN NO EVENT SHALL
// Fiber BE LIABLE FOR ANY DIRECT, INDIRECT, INCIDENTAL, SPECIAL,
// EXEMPLARY, OR CONSEQUENTIAL DAMAGES (INCLUDING BUT NOT LIMITED TO LOSS OF USE,
// DATA, PROFITS, OR BUSINESS INTERRUPTION) ARISING OUT OF OR RELATED TO THE USE
// OR INABILITY TO USE THIS SCRIPT, EVEN IF ADVISED OF THE POSSIBILITY OF SUCH DAMAGE.
//
// Unauthorized copying or reproduction of this script, in whole or in part,
// is a violation of applicable intellectual property laws and will result
// in legal action.

import 'package:analyzer/dart/constant/value.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:analyzer/dart/element/nullability_suffix.dart';
import 'package:analyzer/dart/element/type.dart';
import 'package:fiber_database/src/annotation/key/key_generation.dart';
import 'package:fiber_database/src/builder/read/annotation_checkers.dart';
import 'package:fiber_database/src/builder/read/field/annotated_field.dart';
import 'package:fiber_database/src/builder/read/field/default_reader.dart';
import 'package:fiber_database/src/builder/read/field/field_refusal.dart';
import 'package:fiber_database/src/builder/read/field/rule_reader.dart';
import 'package:fiber_database/src/builder/read/field/unsupported_type.dart';
import 'package:fiber_database/src/builder/read/field/value_type_reader.dart';
import 'package:fiber_database/src/builder/read/on_change_reader.dart';
import 'package:fiber_database/src/builder/spec/model/converter_spec.dart';
import 'package:fiber_database/src/builder/spec/model/field_spec.dart';
import 'package:fiber_database/src/builder/spec/model/field_type.dart';
import 'package:fiber_database/src/builder/spec/model/stamp.dart';
import 'package:fiber_database/src/schema/sql/sql_identifier.dart';
import 'package:fiber_database/src/schema/sql/value_kind.dart';
import 'package:fiber_database/src/schema/table/on_change.dart';
import 'package:source_gen/source_gen.dart';

/// Reads one field of a `@Table` class, or of a class embedded in one,
/// kept in one column, with the annotations that tune it: its key, its
/// default, the time or the version the table keeps in it, its converter,
/// its rules and its search.
final class ValueFieldReader {
  /// The field.
  final FieldElement field;

  /// The class that declares it.
  final String className;

  /// The parameter of the constructor that sets it.
  final FormalParameterElement parameter;

  /// Stops the build with a reason about [field].
  final FieldRefusal refuse;
  static const ValueTypeReader _values = ValueTypeReader();

  /// The reader of [field] of [className], set by [parameter] of its
  /// constructor, whose refusals go through [refuse].
  const ValueFieldReader({required this.field, required this.className, required this.parameter, required this.refuse});

  String get _name => field.name ?? '';

  /// The field, a key when [isKey], part of a key of several columns when
  /// [isComposite], inside an embedded class when [isEmbedded].
  ValueField read({required bool isKey, required bool isComposite, required bool isEmbedded}) {
    final type = _type();
    final primary = checkers.primaryKey.firstAnnotationOf(field);
    final references = checkers.references.firstAnnotationOf(field);
    if (isEmbedded) {
      field.refuseAnnotations(
        refuse: refuse,
        refused: [
          checkers.primaryKey,
          checkers.references,
          checkers.createdAt,
          checkers.updatedAt,
          checkers.version,
          checkers.searchable,
          checkers.renamedFrom,
        ],
        what:
            'in the embedded class $className, whose fields hold values '
            'only: it',
      );
    }
    final generation = switch (primary) {
      final annotation? => _generationOf(annotation),
      null when isKey && !isComposite && type.kind == ValueKind.integer => KeyGeneration.autoIncrement,
      null => KeyGeneration.app,
    };
    final column = field.columnName;
    if (!sqlIdentifier.isValid(column)) {
      refuse(
        "has the column name '$column', which is not lowercase letters, "
        'digits and underscores',
      );
    }
    final onDelete = references == null ? OnChange.noAction : onChangeOf(ConstantReader(references).read('onDelete'));
    if (onDelete == OnChange.setNull && !type.isNullable) {
      refuse(
        'refers to another row with OnChange.setNull, but cannot hold null, '
        'so deleting that row would fail: make it a ${type.code}?, or '
        'choose another OnChange',
      );
    }
    final isUnique = checkers.unique.hasAnnotationOf(field);
    final isIndexed = checkers.indexedAnnotation.hasAnnotationOf(field);
    if (isUnique && isIndexed) {
      refuse(
        'is unique, so already indexed by its unique index: remove its '
        '@Indexed()',
      );
    }
    final stamp = _stamp(type);
    final isVersion = _isVersion(type: type, isKey: isKey);
    final defaults = DefaultReader(field: field, parameter: parameter, refuse: refuse).read(type: type, isKey: isKey);
    if ((stamp != null || isVersion) && defaults.isAnySet) {
      refuse(
        'is kept by the table (${stamp == null ? '@Version' : '@${stamp == Stamp.createdAt ? 'CreatedAt' : 'UpdatedAt'}'}), '
        'so a default would never be read: remove the default',
      );
    }
    return ValueField(
      name: _name,
      column: column,
      type: type,
      isRequired: parameter.isRequired,
      isPrimary: isKey,
      generation: isKey ? generation : KeyGeneration.app,
      isUnique: isUnique,
      isIndexed: isIndexed,
      references: references == null ? null : _referencedClass(ConstantReader(references)),
      onDelete: onDelete,
      defaultCode: defaults.code,
      defaultSql: defaults.sql,
      isDefaultNow: defaults.isNow,
      stamp: stamp,
      isVersion: isVersion,
      rules: readRules(field: field, type: type, refuse: refuse),
      isSearchable: _isSearchable(type),
      renamedFrom: field.renamedColumn(refuse),
    );
  }

  FieldType _type() {
    final type = field.type;
    final convert = checkers.convert.firstAnnotationOf(field);
    if (convert != null) return _convertedType(type: type, annotation: convert);
    final read = _values.read(
      type: type,
      notStorable: unsupportedTypeReason(className: className, type: type),
      refuse: refuse,
    );
    final enumAs = checkers.enumAs.firstAnnotationOf(field);
    if (enumAs == null) return read;
    if (read.kind != ValueKind.enumeration) {
      refuse(
        'is a ${read.declaration}, which is no enum: @EnumAs goes on an enum '
        'field',
      );
    }
    final isByIndex = ConstantReader(enumAs).read('isByIndex').boolValue;
    if (!isByIndex) return read;
    return FieldType(
      code: read.code,
      kind: ValueKind.enumIndex,
      isNullable: read.isNullable,
      enumCode: read.enumCode,
      representation: read.representation,
      isConstructible: read.isConstructible,
      libraries: read.libraries,
    );
  }

  FieldType _convertedType({required DartType type, required DartObject annotation}) {
    final converter = annotation.getField('converter');
    final converterType = converter?.type;
    final element = converterType?.element;
    if (converter == null || converterType is! InterfaceType || element is! ClassElement) {
      refuse('has a @Convert whose converter is not a constant class');
    }
    final name = element.name ?? '';
    final constructor = element.unnamedConstructor;
    final isTakingNothing =
        constructor != null &&
        constructor.isConst &&
        constructor.isPublic &&
        constructor.formalParameters.every((p) => p.isOptional);
    if (name.startsWith('_') || !isTakingNothing) {
      refuse(
        'is converted by $name, which the generated code cannot build: a '
        'converter is a public class with a const unnamed constructor that '
        'takes no argument',
      );
    }
    final supertype = converterType.allSupertypes.firstWhere(
      checkers.converter.isExactlyType,
      orElse: () => refuse('has a @Convert whose $name is no ColumnConverter'),
    );
    final [dartType, storedType] = supertype.typeArguments;
    final base = field.library.typeSystem.promoteToNonNull(type);
    final typeName = base.getDisplayString();
    if (dartType.getDisplayString() != typeName) {
      refuse(
        'is a ${type.getDisplayString()}, but its converter $name converts '
        'a ${dartType.getDisplayString()}: give it a converter of '
        '$typeName',
      );
    }
    final kind = switch (_values.kindOf(storedType)) {
      final kind?
          when kind == ValueKind.integer ||
              kind == ValueKind.real ||
              kind == ValueKind.text ||
              kind == ValueKind.blob =>
        kind,
      _ => refuse(
        'is converted by $name to a ${storedType.getDisplayString()}, but a '
        'converter stores an int, a double, a String or a Uint8List',
      ),
    };
    final spec = ConverterSpec(
      className: name,
      libraryUri: '${element.library.uri}',
      typeArguments: converterType.typeArguments.map((argument) => argument.getDisplayString()).toList(),
    );
    return FieldType(
      code: typeName,
      kind: kind,
      isNullable: type.nullabilitySuffix == NullabilitySuffix.question,
      converter: spec,
      libraries: {
        ..._librariesOf(base),
        for (final argument in converterType.typeArguments) ..._librariesOf(argument),
        if (!spec.isBuiltIn) spec.libraryUri,
        if (kind == ValueKind.blob) 'dart:typed_data',
      }.toList(),
    );
  }

  /// The libraries that declare [type] and the types of its type
  /// arguments, `dart:core` left out, which the generated file imports to
  /// name it: `List<Tag>` needs the library of `Tag`.
  static Set<String> _librariesOf(DartType type) => {
    if (type.element?.library case final library? when !library.isDartCore) '${library.uri}',
    if (type is InterfaceType)
      for (final argument in type.typeArguments) ..._librariesOf(argument),
  };

  KeyGeneration _generationOf(DartObject annotation) {
    final name = annotation.getField('generation')?.variable?.name;
    return KeyGeneration.values.firstWhere((generation) => generation.name == name, orElse: () => KeyGeneration.app);
  }

  Stamp? _stamp(FieldType type) {
    final isCreated = checkers.createdAt.hasAnnotationOf(field);
    final isUpdatedAt = checkers.updatedAt.hasAnnotationOf(field);
    if (isCreated && isUpdatedAt) {
      refuse(
        'is both @CreatedAt() and @UpdatedAt(): keep one, and give the other '
        'time a field of its own',
      );
    }
    if (!isCreated && !isUpdatedAt) return null;
    final what = isCreated ? '@CreatedAt()' : '@UpdatedAt()';
    if (type.kind != ValueKind.dateTime || type.isNullable || type.representation != null || type.converter != null) {
      refuse(
        'is $what but a ${type.declaration}: the table keeps the time in a '
        'DateTime field, never null',
      );
    }
    return isCreated ? Stamp.createdAt : Stamp.updatedAt;
  }

  bool _isVersion({required FieldType type, required bool isKey}) {
    if (!checkers.version.hasAnnotationOf(field)) return false;
    if (isKey ||
        type.kind != ValueKind.integer ||
        type.isNullable ||
        type.representation != null ||
        type.converter != null) {
      refuse(
        'is @Version() but ${isKey ? 'the key' : 'a ${type.declaration}'}: '
        'the version of a row is an int field, never null, apart from the '
        'key',
      );
    }
    return true;
  }

  bool _isSearchable(FieldType type) {
    if (!checkers.searchable.hasAnnotationOf(field)) return false;
    if (type.kind != ValueKind.text || type.converter != null) {
      refuse(
        'is @Searchable() but a ${type.declaration}: the full-text search '
        'reads String fields',
      );
    }
    return true;
  }

  String _referencedClass(ConstantReader annotation) {
    final table = annotation.read('table');
    if (table.isNull) {
      refuse(
        'holds a value, and @References on a value names the model of the '
        'table it refers to: write @References(table: Model)',
      );
    }
    final type = table.typeValue;
    final element = type.element;
    if (element is! ClassElement || !checkers.table.hasAnnotationOf(element)) {
      refuse(
        'refers to ${type.getDisplayString()}, which is no @Table class: '
        '@References(table: ...) names the model of another table of the '
        'package',
      );
    }
    return element.name ?? '';
  }
}
