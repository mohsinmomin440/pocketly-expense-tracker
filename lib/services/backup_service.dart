import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:intl/intl.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../core/l10n.dart';
import '../core/money.dart';
import '../data/models.dart';
import '../state/data_store.dart';

class BackupService {
  BackupService(this.store);

  final DataStore store;

  String get _stamp => DateFormat('yyyyMMdd_HHmm').format(DateTime.now());

  Future<File> _write(String name, String content) async {
    final dir = await getTemporaryDirectory();
    final file = File(p.join(dir.path, name));
    await file.writeAsString(content, flush: true);
    return file;
  }

  /// Full JSON backup (all tables), shared through the system share sheet so
  /// it can go to Drive, email, Files, etc.
  Future<void> shareBackup() async {
    final data = await store.repo.exportAll();
    final file = await _write(
      'pocketly_backup_$_stamp.json',
      const JsonEncoder.withIndent(' ').convert(data),
    );
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(file.path, mimeType: 'application/json')],
        subject: 'Pocketly backup',
      ),
    );
  }

  /// Lets the user pick a backup file. Returns parsed data, or null if
  /// cancelled. Throws [FormatException] for invalid files.
  Future<Map<String, Object?>?> pickBackup() async {
    final files = await FilePicker.pickFiles(type: FileType.any);
    if (files.isEmpty) return null;
    final bytes = await files.first.readAsBytes();
    final decoded = json.decode(utf8.decode(bytes));
    if (decoded is! Map) throw const FormatException('Invalid backup');
    return decoded.cast<String, Object?>();
  }

  /// CSV of transactions in [range] (or all), readable in Excel/Sheets.
  Future<void> shareCsv(
    L10n l10n,
    MoneyFormatter money, {
    TxFilter? filter,
  }) async {
    final rows = <List<String>>[
      [
        'Date',
        'Time',
        'Type',
        'Category',
        'Account',
        'To account',
        'Amount',
        'Currency',
        'Note',
      ],
    ];
    const page = 1000;
    var offset = 0;
    final f = filter ?? const TxFilter();
    while (true) {
      final txns = await store.repo.transactions(
        f,
        limit: page,
        offset: offset,
      );
      for (final t in txns) {
        rows.add([
          DateFormat('yyyy-MM-dd').format(t.date),
          DateFormat('HH:mm').format(t.date),
          t.type.name,
          t.type == TxType.transfer
              ? ''
              : store.categoryPath(l10n, store.category(t.categoryId)),
          store.accountName(l10n, store.account(t.accountId)),
          t.toAccountId == null
              ? ''
              : store.accountName(l10n, store.account(t.toAccountId)),
          // Expenses negative, income & transfers positive.
          Money.toMajor(t.type == TxType.expense ? -t.amount : t.amount)
              .toStringAsFixed(2),
          money.currencyCode,
          t.note,
        ]);
      }
      if (txns.length < page) break;
      offset += page;
    }
    final csv = rows.map((r) => r.map(_csvCell).join(',')).join('\r\n');
    // BOM so Excel opens UTF-8 (Hindi, Japanese, ...) correctly.
    final file = await _write('pocketly_transactions_$_stamp.csv', '﻿$csv');
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(file.path, mimeType: 'text/csv')],
        subject: 'Pocketly transactions',
      ),
    );
  }

  static String _csvCell(String v) {
    // Guard against CSV formula injection in spreadsheet apps.
    var s = v;
    if (s.isNotEmpty && '=+-@'.contains(s[0]) && double.tryParse(s) == null) {
      s = "'$s";
    }
    if (s.contains(RegExp(r'[",\r\n]'))) {
      s = '"${s.replaceAll('"', '""')}"';
    }
    return s;
  }
}
