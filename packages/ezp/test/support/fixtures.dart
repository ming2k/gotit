import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';

/// A minimal valid manifest with one multiple-choice question.
Map<String, dynamic> validManifest({String name = 'Bank'}) => {
  'format': 'ezp',
  'version': 2,
  'name': name,
  'nodes': [
    {
      'title': 'Chapter 1',
      'questions': [
        {
          'type': 'multiple_choice',
          'content': 'Pick A ![](images/a.png)',
          'choices': [
            {'key': 'A', 'content': 'a'},
            {'key': 'B', 'content': 'b'},
          ],
          'answer': 'A',
        },
      ],
    },
  ],
};

/// Encodes raw ZIP entries without any validation, for hostile-input tests.
Uint8List rawZip(Map<String, List<int>> entries) {
  final archive = Archive();
  entries.forEach((name, bytes) => archive.add(ArchiveFile.bytes(name, bytes)));
  return ZipEncoder().encodeBytes(archive);
}

/// UTF-8 JSON bytes of [value].
List<int> jsonBytes(Object? value) => utf8.encode(jsonEncode(value));
