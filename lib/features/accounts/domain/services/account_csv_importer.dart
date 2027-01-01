import 'package:csv/csv.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/utilities/app_date.dart';
import '../../../../core/utilities/popularity_parser.dart';
import '../entities/account.dart';

class ParsedAccountRow {
  const ParsedAccountRow({
    required this.rowNumber,
    required this.nickname,
    this.accountNumber,
    this.pubgUid,
    this.level,
    this.category,
    this.mobileName,
    this.initialUcQuantity,
    this.initialUcPurchaseDate,
    this.openingMixedPop = 0,
    this.openingCards = 0,
    this.openingVotes = 0,
    this.openingGems = 0,
    this.notes,
    this.duplicateReason,
  });

  final int rowNumber;
  final String nickname;
  final String? accountNumber;
  final String? pubgUid;
  final int? level;
  final String? category;
  final String? mobileName;
  final int? initialUcQuantity;
  final AppDate? initialUcPurchaseDate;
  final int openingMixedPop;
  final int openingCards;
  final int openingVotes;
  final int openingGems;
  final String? notes;
  final String? duplicateReason;

  bool get isDuplicate => duplicateReason != null;

  AccountDraft toDraft(int resolvedMobileId) {
    return AccountDraft(
      mobileId: resolvedMobileId,
      nickname: nickname,
      accountNumber: accountNumber,
      pubgUid: pubgUid,
      level: level,
      category: category ?? AccountCategories.suggestForLevel(level),
      notes: notes,
      initialUcQuantity: initialUcQuantity,
      initialUcPurchaseDate: initialUcPurchaseDate,
      openingMixedPop: openingMixedPop,
      openingCards: openingCards,
      openingVotes: openingVotes,
      openingGems: openingGems,
    );
  }
}

class CsvParseResult {
  const CsvParseResult({
    required this.rows,
    required this.parseErrors,
  });

  final List<ParsedAccountRow> rows;
  final List<String> parseErrors;

  List<ParsedAccountRow> get validUniqueRows =>
      rows.where((r) => !r.isDuplicate).toList();

  List<ParsedAccountRow> get duplicateRows =>
      rows.where((r) => r.isDuplicate).toList();
}

/// Pure-Dart CSV & bulk-line parser for importing accounts safely with UID
/// duplicate validation and popularity shorthand support (`1.25M`, `500K`).
class AccountCsvImporter {
  const AccountCsvImporter();

  CsvParseResult parseCsv(
    String rawCsv, {
    Set<String> existingUids = const {},
  }) {
    final trimmed = rawCsv.trim();
    if (trimmed.isEmpty) {
      return const CsvParseResult(rows: [], parseErrors: ['Input is empty.']);
    }

    final decoded = csv.decode(trimmed);
    if (decoded.isEmpty) {
      return const CsvParseResult(rows: [], parseErrors: ['No rows found.']);
    }

    final firstRow = decoded.first.map((e) => e.toString().trim()).toList();
    final hasHeader = _looksLikeHeader(firstRow);
    final headers = hasHeader
        ? firstRow.map(_normalizeHeader).toList()
        : const [
            'nickname',
            'account_number',
            'pubg_uid',
            'level',
            'category',
            'mixed_pop',
            'cards',
            'votes',
            'gems',
            'uc',
            'purchase_date',
            'notes',
          ];

    final startIdx = hasHeader ? 1 : 0;
    final parsedRows = <ParsedAccountRow>[];
    final errors = <String>[];
    final seenUidsInFile = <String>{};

    for (int i = startIdx; i < decoded.length; i++) {
      final raw = decoded[i];
      if (raw.every((cell) => cell.toString().trim().isEmpty)) continue;

      String? cell(List<String> keys) {
        for (final key in keys) {
          final idx = headers.indexOf(key);
          if (idx >= 0 && idx < raw.length) {
            final value = raw[idx].toString().trim();
            if (value.isNotEmpty) return value;
          }
        }
        return null;
      }

      final nickname = cell(['nickname', 'name', 'account_name', 'account']);
      if (nickname == null || nickname.isEmpty) {
        errors.add('Row ${i + 1}: missing account name/nickname.');
        continue;
      }

      final accountNumber = cell(['account_number', 'number', 'no', 'acc_no']);
      final uid = cell(['pubg_uid', 'uid', 'pubg_id', 'player_id']);
      final levelStr = cell(['level', 'lvl']);
      final level = levelStr == null ? null : int.tryParse(levelStr);
      final categoryRaw = cell(['category', 'tier']);
      final category = (categoryRaw != null &&
              AccountCategories.all.contains(categoryRaw))
          ? categoryRaw
          : AccountCategories.suggestForLevel(level);
      final mobileName = cell(['mobile', 'mobile_name', 'device']);
      final ucStr = cell(['current_uc', 'uc', 'uc_quantity']);
      final ucQty = ucStr == null ? null : int.tryParse(ucStr);
      final purchaseDateStr = cell([
        'purchase_date',
        'uc_purchase_date',
        'uc_load_date',
        'load_date',
      ]);
      final purchaseDate = AppDate.tryParse(purchaseDateStr);
      if (purchaseDateStr != null && purchaseDate == null) {
        errors.add(
          'Row ${i + 1} ($nickname): invalid date "$purchaseDateStr" (expected YYYY-MM-DD); ignored.',
        );
      }

      final mixedPop =
          PopularityParser.tryParse(cell(['mixed_pop', 'mixed_popularity', 'popularity'])) ??
              0;
      final cards =
          PopularityParser.tryParse(cell(['cards', 'popularity_cards'])) ?? 0;
      final votes = PopularityParser.tryParse(cell(['votes'])) ?? 0;
      final gems = PopularityParser.tryParse(cell(['gems'])) ?? 0;
      final notes = cell(['notes', 'note']);

      String? dupReason;
      if (uid != null && uid.isNotEmpty) {
        if (existingUids.contains(uid)) {
          dupReason = 'UID "$uid" already exists in database';
        } else if (seenUidsInFile.contains(uid)) {
          dupReason = 'UID "$uid" is duplicated in this import';
        } else {
          seenUidsInFile.add(uid);
        }
      }

      parsedRows.add(
        ParsedAccountRow(
          rowNumber: i + 1,
          nickname: nickname,
          accountNumber: accountNumber,
          pubgUid: uid,
          level: level,
          category: category,
          mobileName: mobileName,
          initialUcQuantity: ucQty,
          initialUcPurchaseDate: purchaseDate,
          openingMixedPop: mixedPop,
          openingCards: cards,
          openingVotes: votes,
          openingGems: gems,
          notes: notes,
          duplicateReason: dupReason,
        ),
      );
    }

    return CsvParseResult(rows: parsedRows, parseErrors: errors);
  }

  /// Parses quick bulk-add lines (comma, tab, or pipe separated):
  /// `Nickname, Number, UID, Level, MixedPop, Cards, Votes, Gems`
  CsvParseResult parseBulkLines(
    String rawText, {
    Set<String> existingUids = const {},
  }) {
    final lines = rawText
        .split(RegExp(r'\r?\n'))
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .toList();
    if (lines.isEmpty) {
      return const CsvParseResult(rows: [], parseErrors: []);
    }

    final parsedRows = <ParsedAccountRow>[];
    final errors = <String>[];
    final seenUids = <String>{};

    for (int i = 0; i < lines.length; i++) {
      final parts = lines[i]
          .split(RegExp(r'[\t,|]'))
          .map((p) => p.trim())
          .toList();
      final nickname = parts.isNotEmpty ? parts[0] : '';
      if (nickname.isEmpty) {
        errors.add('Line ${i + 1}: missing account name.');
        continue;
      }

      String? at(int idx) =>
          (idx < parts.length && parts[idx].isNotEmpty) ? parts[idx] : null;

      final number = at(1);
      final uid = at(2);
      final level = at(3) == null ? null : int.tryParse(at(3)!);
      final mixedPop = PopularityParser.tryParse(at(4)) ?? 0;
      final cards = PopularityParser.tryParse(at(5)) ?? 0;
      final votes = PopularityParser.tryParse(at(6)) ?? 0;
      final gems = PopularityParser.tryParse(at(7)) ?? 0;

      String? dupReason;
      if (uid != null && uid.isNotEmpty) {
        if (existingUids.contains(uid)) {
          dupReason = 'UID "$uid" already exists in database';
        } else if (seenUids.contains(uid)) {
          dupReason = 'UID "$uid" is duplicated in this batch';
        } else {
          seenUids.add(uid);
        }
      }

      parsedRows.add(
        ParsedAccountRow(
          rowNumber: i + 1,
          nickname: nickname,
          accountNumber: number,
          pubgUid: uid,
          level: level,
          category: AccountCategories.suggestForLevel(level),
          openingMixedPop: mixedPop,
          openingCards: cards,
          openingVotes: votes,
          openingGems: gems,
          duplicateReason: dupReason,
        ),
      );
    }

    return CsvParseResult(rows: parsedRows, parseErrors: errors);
  }

  static bool _looksLikeHeader(List<String> cells) {
    final normalized = cells.map(_normalizeHeader).toSet();
    return normalized.contains('nickname') ||
        normalized.contains('name') ||
        normalized.contains('pubg_uid') ||
        normalized.contains('uid') ||
        normalized.contains('account_name');
  }

  static String _normalizeHeader(String raw) {
    return raw
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');
  }
}
