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

import 'package:fiber_database/src/builder/history/history_file.dart' as files;

/// One module of the tables of a package: its name, the folder whose
/// `@Table` models belong to it, and the two files the builder writes for
/// it in `lib/gen/database/`.
final class TableModule {
  /// The name of the module, or `null` for the name of the package.
  final String? name;

  /// The folder of the models of the module, relative to the package and
  /// ending with `/`, such as `lib/src/jobs/`.
  final String folder;

  /// The generated library of the tables, relative to the `lib` folder.
  final String tablesFile;

  /// The history file of the tables, relative to the package.
  final String historyFile;

  /// The name the history file had before the builder wrote it into
  /// `lib/gen/database/`, without `.schema.g.dart`: `database`, or
  /// `database.<name>` for a module of the option `modules`.
  final String _formerStem;

  const TableModule._({
    required this.name,
    required this.folder,
    required this.tablesFile,
    required this.historyFile,
    required this._formerStem,
  });

  /// The only module of a package, which holds every model of its `lib`
  /// folder and writes `lib/gen/database/tables.g.dart` and
  /// `lib/gen/database/schema.g.dart`; named [name], or after the package
  /// when it is `null`.
  const TableModule.whole({String? name})
    : this._(
        name: name,
        folder: 'lib/',
        tablesFile: files.tablesFile,
        historyFile: files.historyPath,
        formerStem: 'database',
      );

  /// The module [name] of a package that holds several, whose models are
  /// the ones under [folder]: it writes `lib/gen/database/<name>.tables.g.dart`
  /// and `lib/gen/database/<name>.schema.g.dart`.
  TableModule.inFolder({required String name, required String folder})
    : this._(
        name: name,
        folder: folder,
        tablesFile: 'gen/database/$name.tables.g.dart',
        historyFile: '${files.outputFolder}$name.schema.g.dart',
        formerStem: 'database.$name',
      );

  /// Whether the library at [path], relative to the package, belongs to
  /// this module.
  bool holds(String path) => path.startsWith(folder);

  /// The histories of this module that an earlier version of the builder
  /// wrote, among [paths], the files of the `lib` folder of the package
  /// relative to it: `lib/database.schema.g.dart`,
  /// `lib/database.<name>.schema.g.dart`, or the same names in the folder
  /// of the former option `output`, such as `lib/gen/`.
  List<String> formerHistories(List<String> paths) => [
    for (final path in paths)
      if (path.startsWith('lib/') &&
          !path.startsWith(files.outputFolder) &&
          path.split('/').last == '$_formerStem.schema.g.dart')
        path,
  ];

  /// Why the build stops when the history of this module is missing from
  /// [historyFile] but an earlier version of the builder left one at each
  /// of [formers], with the commands that move it, and its tables too when
  /// they are among [paths], the files of the `lib` folder of [package].
  ///
  /// A build that went on would start a second history at version 1, and
  /// a phone that holds a later version of the tables would refuse them.
  String historyLeftBehind({required String package, required List<String> formers, required List<String> paths}) {
    const risk =
        'A build that went on would start a second history at version 1, '
        'and the phones that hold a later version of the tables would '
        'refuse them.';
    if (formers.length > 1) {
      return 'The history of the tables of the module ${name ?? package} '
          'is in several files, ${formers.join(' and ')}, and none in '
          '$historyFile, where fiber_database now keeps it. $risk Keep the '
          'one the published app was built with: in the folder of the '
          'package, run mkdir -p ${files.outputFolder} and git mv <that '
          'file> $historyFile, then delete the others.';
    }
    final former = formers.single;
    final formerFolder = former.substring(0, former.lastIndexOf('/') + 1);
    final formerTables = '$formerFolder$_formerStem.tables.g.dart';
    final tables = 'lib/$tablesFile';
    final commands = [
      'mkdir -p ${files.outputFolder}',
      'git mv $former $historyFile',
      if (paths.contains(formerTables)) 'git mv $formerTables $tables',
    ];
    return 'The history of the tables of the module ${name ?? package} is '
        'still in $former, while fiber_database now keeps it in '
        '$historyFile. $risk Move the files before the build, with git so '
        'that they keep their history, from the folder of the package:\n'
        '${[for (final command in commands) '  $command'].join('\n')}\n'
        'then import package:$package/$tablesFile in place of '
        'package:$package/${formerTables.substring('lib/'.length)}.';
  }
}

/// The modules of the tables of a package, read from the options of the
/// builder in `build.yaml`.
///
/// A package holds one module by default, named after the package or after
/// the option `module`. The option `modules` splits it instead: each entry
/// names a module and the folder of its models, and every model of the
/// package lives under exactly one of those folders.
///
/// The files of every module go to `lib/gen/database/`, beside the other
/// generated files of `lib/gen/` and away from the code written by hand.
///
/// ```yaml
/// targets:
///   $default:
///     builders:
///       fiber_database:tables:
///         options:
///           modules:
///             jobs: lib/src/jobs/
///             preferences: lib/src/preferences/
/// ```
final class TableModules {
  /// The modules, in the order of the options.
  final List<TableModule> modules;

  /// Whether the package holds several modules, from the option `modules`.
  final bool isSplit;

  const TableModules._({required this.modules, required this.isSplit});

  /// The modules declared by [options], the options of the builder.
  ///
  /// Throws an [ArgumentError] when `module` and `modules` are both given,
  /// when `modules` is not a map of names to folders, when a folder is not
  /// under `lib/`, when a folder lies in another one, or when the former
  /// option `output` is given.
  factory TableModules.fromOptions(Map<String, Object?> options) {
    final module = options['module'];
    final split = options['modules'];
    if (options.containsKey('output')) {
      throw ArgumentError(
        'The option output of fiber_database:tables is gone: the tables and '
        'their history now always go to ${files.outputFolder}. Remove output '
        'from build.yaml; the next build names the git mv that moves the '
        'files already generated.',
      );
    }
    if (module != null && module is! String) {
      throw ArgumentError(
        'The option module of fiber_database:tables is $module: it takes '
        'the name of the module, such as module: notes.',
      );
    }
    if (split == null) {
      return TableModules._(modules: [TableModule.whole(name: module as String?)], isSplit: false);
    }
    if (module != null) {
      throw ArgumentError(
        'The options module and modules of fiber_database:tables are both '
        'given: module names the only module of the package, modules names '
        'each of its modules with its folder. Keep one of them.',
      );
    }
    if (split is! Map || split.isEmpty) {
      throw ArgumentError(
        'The option modules of fiber_database:tables is $split: it maps '
        'the name of each module to the folder of its models, such as\n'
        '  modules:\n'
        '    jobs: lib/src/jobs/\n'
        '    preferences: lib/src/preferences/',
      );
    }
    final modules = <TableModule>[];
    for (final MapEntry<Object?, Object?> entry in split.entries) {
      final name = entry.key;
      final folder = entry.value;
      if (name is! String || folder is! String) {
        throw ArgumentError(
          'The option modules of fiber_database:tables maps $name to '
          '$folder: each entry maps the name of a module to the folder of '
          'its models, such as jobs: lib/src/jobs/.',
        );
      }
      modules.add(
        TableModule.inFolder(
          name: name,
          folder: _folder(name: name, folder: folder),
        ),
      );
    }
    for (final module in modules) {
      for (final other in modules) {
        if (!identical(module, other) && module.holds(other.folder)) {
          throw ArgumentError(
            'The folder ${other.folder} of the module ${other.name} lies in '
            'the folder ${module.folder} of the module ${module.name}: a '
            'model belongs to one module only, so the folders of the option '
            'modules never hold one another.',
          );
        }
      }
    }
    return TableModules._(modules: modules, isSplit: true);
  }

  /// The module of the library at [path], relative to the package, or
  /// `null` when it lies outside the folder of every module.
  TableModule? moduleOf(String path) {
    for (final module in modules) {
      if (module.holds(path)) return module;
    }
    return null;
  }

  /// Why the build stops when the library at [path], relative to the
  /// package, declares tables outside the folder of every module.
  String strayRefusal(String path) {
    final folders = [for (final module in modules) '${module.name}: ${module.folder}'];
    return '$path declares a @Table, a @DatabaseView, a @SqlQuery, a '
        '@MigrationStep or a @Seed outside the folder of every module of '
        'the option modules of fiber_database:tables (${folders.join(', ')}). '
        'Move it into the folder of its module, or give its folder to a '
        'module in build.yaml.';
  }

  static String _folder({required String name, required String folder}) {
    final normalized = folder.endsWith('/') ? folder : '$folder/';
    if (!normalized.startsWith('lib/') || normalized.split('/').any((part) => part == '..' || part == '.')) {
      throw ArgumentError(
        'The option modules of fiber_database:tables gives the module '
        '$name the folder $folder: the folder of a module lies in lib/ of '
        'the package, such as lib/src/$name/.',
      );
    }
    return normalized;
  }
}
