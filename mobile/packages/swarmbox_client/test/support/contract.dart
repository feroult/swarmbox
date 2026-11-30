import 'dart:convert';
import 'dart:io';

import 'package:json_schema/json_schema.dart';

const _schemas = '../../../contracts/m-v1/schemas';
const _base = 'https://swarmbox.dev/contracts/m-v1/';

Map<String, Object?> _load(String file) =>
    jsonDecode(File('$_schemas/$file').readAsStringSync()) as Map<String, Object?>;

/// The errors of [json] against the contract's schema [name]; empty when it is valid.
List<String> contractErrors(String name, Map<String, Object?> json) => JsonSchema.create(
  _load('$name.schema.json'),
  refProvider: RefProvider.sync((ref) => _load(Uri.parse(ref).removeFragment().toString().replaceFirst(_base, ''))),
).validate(jsonDecode(jsonEncode(json))).errors.map((e) => e.toString()).toList();
