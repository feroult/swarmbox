import 'dart:convert';
import 'dart:io';

import 'package:json_schema/json_schema.dart';

const _schemas = '../../../contracts/m-v1/schemas';
const _base = 'https://swarmbox.dev/contracts/m-v1/';

Map<String, Object?> _load(String file) =>
    jsonDecode(File('$_schemas/$file').readAsStringSync()) as Map<String, Object?>;

/// The contract's schema of a message ([name]: meta, snapshot, event, …), with its references resolved from disk.
JsonSchema contractSchema(String name) => JsonSchema.create(
  _load('$name.schema.json'),
  refProvider: RefProvider.sync((ref) => _load(Uri.parse(ref).removeFragment().toString().replaceFirst(_base, ''))),
);

/// The errors of [json] against the schema [name]; empty when the contract accepts it.
List<String> contractErrors(String name, Map<String, Object?> json) =>
    contractSchema(name).validate(jsonDecode(jsonEncode(json))).errors.map((e) => e.toString()).toList();
