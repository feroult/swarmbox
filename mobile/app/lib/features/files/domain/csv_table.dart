/// Separated values read as a table: the first row its header, at most [CsvTable.maxRows] rows after it. Quotes as
/// RFC 4180 has them (a quoted field holds the separator, a newline, and `""` for a quote).
final class CsvTable {
  const CsvTable(this.header, this.rows, {required this.cut});

  /// How many rows the viewer reads; the rest it says it left out.
  static const maxRows = 500;

  final List<String> header;

  /// Each as long as [header] (short rows padded, long ones keep their extra cells under a numbered header).
  final List<List<String>> rows;

  /// The text had more rows than [rows].
  final bool cut;

  int get columns => header.length;

  /// [text] read with [separator] (`,` or a tab).
  factory CsvTable.parse(String text, {String separator = ','}) {
    final records = <List<String>>[];
    var field = StringBuffer();
    var record = <String>[];
    var quoted = false;
    var cut = false;
    var i = 0;
    void endField() {
      record.add(field.toString());
      field = StringBuffer();
    }

    void endRecord() {
      endField();
      if (!(record.length == 1 && record.first.isEmpty)) records.add(record);
      record = <String>[];
    }

    while (i < text.length) {
      final ch = text[i];
      if (quoted) {
        if (ch == '"') {
          if (i + 1 < text.length && text[i + 1] == '"') {
            field.write('"');
            i++;
          } else {
            quoted = false;
          }
        } else {
          field.write(ch);
        }
      } else if (ch == '"' && field.isEmpty) {
        quoted = true;
      } else if (ch == separator) {
        endField();
      } else if (ch == '\n' || ch == '\r') {
        if (ch == '\r' && i + 1 < text.length && text[i + 1] == '\n') i++;
        endRecord();
        if (records.length > maxRows) {
          cut = true;
          break;
        }
      } else {
        field.write(ch);
      }
      i++;
    }
    if (!cut && (field.isNotEmpty || record.isNotEmpty)) endRecord();
    if (records.length > maxRows + 1) {
      records.removeRange(maxRows + 1, records.length);
      cut = true;
    }
    if (records.isEmpty) return const CsvTable([], [], cut: false);
    final width = records.fold<int>(0, (w, r) => r.length > w ? r.length : w);
    final header = [
      for (var c = 0; c < width; c++)
        c < records.first.length && records.first[c].isNotEmpty ? records.first[c] : '${c + 1}',
    ];
    final rows = [
      for (final r in records.skip(1)) [for (var c = 0; c < width; c++) c < r.length ? r[c] : ''],
    ];
    return CsvTable(header, rows, cut: cut);
  }
}
