import 'dart:convert';
import 'dart:io';
import 'package:flutter/services.dart';
import 'package:sqflite/sqflite.dart';
import '../data/app_database.dart';

/// Importer مخصوص صندوق جوانان؛ داده‌ها در یک تراکنش و در صندوقی مستقل ثبت می‌شوند.
class JavananFundImporter {
  static const _sourceKey = 'fund-javanan-josheqan-xlsx-v1';
  static const _fundName = 'صندوق قرض‌الحسنه جوانان جوشقان';
  static const _openingMembershipFees = 640000;
  static const _openingPettyCashExpense = 28000;

  Future<void> importBundledIfNeeded() async {
    final db = await AppDatabase.instance.database;
    final found = await db.query(
      'import_batches',
      where: 'source_key=?',
      whereArgs: [_sourceKey],
      limit: 1,
    );
    if (found.isNotEmpty) return;

    final encoded = (await rootBundle.loadString(
      'assets/data/javanan_fund_data_v2.b64',
    )).trim();
    final package = jsonDecode(
      utf8.decode(gzip.decode(base64Decode(encoded))),
    ) as Map<String, dynamic>;
    final additionalEncoded = (await rootBundle.loadString(
      'assets/data/javanan_additional_active_loans_v2.b64',
    )).trim();
    final additionalLoans = (jsonDecode(
      utf8.decode(gzip.decode(base64Decode(additionalEncoded))),
    ) as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();

    await db.transaction((tx) async {
      final already = await tx.query(
        'import_batches',
        where: 'source_key=?',
        whereArgs: [_sourceKey],
        limit: 1,
      );
      if (already.isNotEmpty) return;

      final now = DateTime.now();
      final nowIso = now.toIso8601String();
      final entryFee = _int(package['entryFee']);
      final bankRows = (package['accounts'] as List)
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();
      final miscLoanRows = (package['miscLoans'] as List)
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();
      final miscLoanTotal = miscLoanRows.fold<int>(
        0,
        (sum, row) => sum + _int(row['amount']),
      );
      final bankTotal = bankRows.fold<int>(
        0,
        (sum, row) => sum + _int(row['balance']),
      );

      final fundId = await tx.insert('funds', {
        'name': _fundName,
        'description': 'اطلاعات واردشده از فایل اکسل صندوق جوانان جوشقان',
        'currency': 'تومان',
        'start_date': nowIso,
        'archived': 0,
        'share_amount': 0,
        'membership_entry_fee_enabled': 1,
        'membership_entry_fee_amount': entryFee,
        'petty_cash_in_bank_balance': 1,
      });

      final batchId = await tx.insert('import_batches', {
        'source_key': _sourceKey,
        'source_name': package['source'] ?? _fundName,
        'imported_at': nowIso,
        'member_count': 0,
        'source_row_count': 0,
      });

      // حساب‌های بانکی با مانده نهایی اکسل ساخته می‌شوند.
      // قرض‌های دریافتی در جدول مستقل خود ثبت می‌شوند؛ سهم آن‌ها در افتتاحیه
      // حساب ملی خنثی شده تا مانده جاری هر چهار حساب دقیقاً مطابق اکسل باشد.
      final accountIds = <int>[];
      for (var i = 0; i < bankRows.length; i++) {
        final row = bankRows[i];
        final opening = _int(row['balance']) - (i == 0 ? miscLoanTotal : 0);
        final id = await tx.insert('fund_accounts', {
          'fund_id': fundId,
          'name': row['name'].toString(),
          'opening_balance': opening,
          'is_default': i == 0 ? 1 : 0,
          'active': 1,
          'created_at': nowIso,
        });
        accountIds.add(id);
      }
      if (accountIds.isEmpty) {
        throw StateError('حساب بانکی برای صندوق جوانان در داده ورودی وجود ندارد.');
      }
      final defaultAccountId = accountIds.first;

      final groupIds = <String, int>{};
      var groupOrder = 0;
      for (final raw in (package['groups'] as List)) {
        final name = raw.toString();
        groupIds[name] = await tx.insert('member_groups', {
          'fund_id': fundId,
          'name': name,
          'sort_order': groupOrder,
          'color': _groupColor(groupOrder),
        });
        groupOrder++;
      }

      var memberCount = 0;
      var sourceRows = 0;
      var previousLoanRow = 0;
      var extraLoanRow = 0;
      for (final raw in (package['members'] as List)) {
        final member = Map<String, dynamic>.from(raw as Map);
        final name = member['name'].toString().trim();
        final sheet = (member['sheet'] ?? '').toString();
        final groupId = groupIds[member['group']?.toString()];
        final memberId = await tx.insert('members', {
          'fund_id': fundId,
          'code': 'JAV-${(memberCount + 1).toString().padLeft(3, '0')}',
          'name': name,
          'phone': '',
          'joined_at': nowIso,
          'note': 'ورود از برگه «$sheet» فایل اکسل صندوق جوانان',
          'active': 1,
          'group_id': groupId,
          // حق عضویت اعضای فعلی قبلاً پرداخت شده است.
          'entry_fee_collected': 1,
        });
        memberCount++;
        sourceRows++;

        // مبلغ خام سهم در اکسل + ۵۰۰۰ تومان دریافت ورودی بوده است.
        // ۵۰۰۰ تومان از مبلغ ناخالص کسر می‌شود و خالص سهم عیناً برابر اکسل می‌ماند.
        final grossShare = _int(member['shareGross']);
        final fee = _int(member['entryFee']);
        final netShare = (grossShare - fee).clamp(0, 1 << 60).toInt();
        if (netShare > 0) {
          await _insertTransaction(
            tx, fundId, memberId, 'opening_share', netShare, nowIso,
            'مانده سهم عضو طبق اکسل؛ پس از کسر حق عضویت اولیه.',
          );
        }
        if (fee > 0) {
          await _insertTransaction(
            tx, fundId, memberId, 'membership_entry_fee', fee, nowIso,
            'حق عضویت اولیه؛ قبلاً در مانده تنخواه اکسل منظور شده است.',
          );
        }

        final saving = _int(member['saving']);
        if (saving > 0) {
          await _insertTransaction(
            tx, fundId, memberId, 'opening_saving', saving, nowIso,
            'مانده پس‌انداز عضو طبق اکسل.',
          );
        }
        final grant = _int(member['grant']);
        if (grant > 0) {
          await _insertTransaction(
            tx, fundId, memberId, 'grant', grant, nowIso,
            'مجموع بلاعوض عضو طبق اکسل.',
          );
        }

        final activeLoan = member['activeLoan'];
        if (activeLoan is Map) {
          final loan = Map<String, dynamic>.from(activeLoan);
          final principal = _int(loan['principal']);
          final remaining = _int(loan['remaining']);
          if (principal > 0 && remaining > 0 && remaining <= principal) {
            final installmentRows = _buildInstallments(principal, remaining, _int(loan['arrears']), 25, now);
            final firstDue = installmentRows.isEmpty
                ? null
                : DateTime.tryParse((installmentRows.first['due'] ?? '').toString());
            final issuedAt = (firstDue ?? now).subtract(const Duration(days: 30));
            final loanId = await tx.insert('loans', {
              'fund_id': fundId,
              'member_id': memberId,
              'principal': principal,
              'issued_at': issuedAt.toIso8601String(),
              'installment_count': 25,
              'interval_months': 1,
              'note': 'وام فعال واردشده از اکسل؛ تاریخ درج‌شده: ${loan['dateRaw'] ?? ''}',
              'status': 'active',
            });
            await tx.insert('transactions', {
              'fund_id': fundId,
              'member_id': memberId,
              'type': 'loan_given',
              'amount': principal,
              'loan_id': loanId,
              'date': issuedAt.toIso8601String(),
              'period': 'javanan-import-loan-disbursement',
              'method': 'ورود از اکسل',
              'note': 'اصل وام فعال عضو: $name',
              'account_id': null,
              'created_at': nowIso,
            });
            final paidTotal = principal - remaining;
            if (paidTotal > 0) {
              await tx.insert('transactions', {
                'fund_id': fundId,
                'member_id': memberId,
                'type': 'loan_payment',
                'amount': paidTotal,
                'loan_id': loanId,
                'date': nowIso,
                'period': 'javanan-import-loan-opening-repayment',
                'method': 'ورود مانده از اکسل',
                'note': 'جمع بازپرداخت‌های قبلی وام؛ جزئیات مانده در برنامه اقساط ثبت شده است.',
                'account_id': null,
                'created_at': nowIso,
              });
            }
            for (final installment in installmentRows) {
              final amount = _int(installment['amount']);
              if (amount <= 0) continue;
              final due = DateTime.tryParse((installment['due'] ?? '').toString()) ?? now;
              final paidAmount = _int(installment['paidAmount']);
              await tx.insert('installments', {
                'loan_id': loanId,
                'due_date': due.toIso8601String(),
                'amount': amount,
                'paid_amount': paidAmount,
                'paid_at': paidAmount >= amount && paidAmount > 0
                    ? due.toIso8601String()
                    : null,
              });
            }
          }
        }

        // وام‌های فعال اضافه هر عضو که در جدول وام‌های قبلی/اصلی ۲ اکسل آمده‌اند.
        for (final extra in additionalLoans.where((x) =>
            x['member']?.toString() == name && x['sheet']?.toString() == sheet)) {
          extraLoanRow++;
          final remaining = _int(extra['remaining']);
          final rawPrincipal = extra['principal'];
          // طبق تأیید کاربر، اصل وام اعظم ثانی ۲۵ میلیون تومان است؛
          // مانده ۱۳٫۲ میلیون تومان از اصل ۲۵ میلیون تومان کسر می‌شود.
          // در فایل اکسل خانه اصل وام خالی بوده و فقط مانده ۱۳٫۲ میلیون درج شده است.
          final principalValue = rawPrincipal is num
              ? rawPrincipal
              : (name == 'اعظم ثانی' && remaining == 13200000 ? 25000000 : null);
          final label = (extra['label'] ?? 'وام فعال').toString();
          if (principalValue is num && principalValue.toInt() > 0) {
            final principal = principalValue.toInt();
            final rows = _buildInstallments(principal, remaining, 0, 25, now);
            final firstDue = rows.isEmpty
                ? null
                : DateTime.tryParse((rows.first['due'] ?? '').toString());
            final issuedAt = (firstDue ?? now).subtract(const Duration(days: 30));
            final loanId = await tx.insert('loans', {
              'fund_id': fundId,
              'member_id': memberId,
              'principal': principal,
              'issued_at': issuedAt.toIso8601String(),
              'installment_count': 25,
              'interval_months': 1,
              'note': 'وام فعال اضافی از اکسل • $label',
              'status': 'active',
            });
            await tx.insert('transactions', {
              'fund_id': fundId,
              'member_id': memberId,
              'type': 'loan_given',
              'amount': principal,
              'loan_id': loanId,
              'date': issuedAt.toIso8601String(),
              'period': 'javanan-import-extra-loan-disbursement',
              'method': 'ورود از اکسل',
              'note': 'اصل وام فعال اضافی عضو: $name • $label',
              'account_id': null,
              'created_at': nowIso,
            });
            final paidTotal = principal - remaining;
            if (paidTotal > 0) {
              await tx.insert('transactions', {
                'fund_id': fundId,
                'member_id': memberId,
                'type': 'loan_payment',
                'amount': paidTotal,
                'loan_id': loanId,
                'date': nowIso,
                'period': 'javanan-import-extra-loan-opening-repayment',
                'method': 'ورود مانده از اکسل',
                'note': 'جمع بازپرداخت‌های قبلی وام اضافی عضو: $name • $label',
                'account_id': null,
                'created_at': nowIso,
              });
            }
            for (final installment in rows) {
              final amount = _int(installment['amount']);
              if (amount <= 0) continue;
              final due = DateTime.tryParse((installment['due'] ?? '').toString()) ?? now;
              final paidAmount = _int(installment['paidAmount']);
              await tx.insert('installments', {
                'loan_id': loanId,
                'due_date': due.toIso8601String(),
                'amount': amount,
                'paid_amount': paidAmount,
                'paid_at': paidAmount >= amount && paidAmount > 0
                    ? due.toIso8601String()
                    : null,
              });
            }
          } else {
            // اگر اصل وام در اکسل مشخص نباشد، فقط مانده واقعی به‌صورت سابقه ثبت می‌شود.
            final schedule = _buildLegacySchedule(remaining, 0, 25, now);
            await tx.insert('legacy_loan_records', {
              'fund_id': fundId,
              'member_id': memberId,
              'borrower_name': name,
              'guarantor_name': '',
              'loan_label': label,
              'principal': null,
              'remaining': remaining,
              'issued_at_raw': '',
              'source_sheet': sheet,
              'source_row': extraLoanRow,
              'record_kind': 'legacy',
              'schedule_json': jsonEncode(schedule),
              'auxiliary_fund_id': null,
            });
          }
          sourceRows++;
        }

        for (final oldRaw in (member['previousLoans'] as List? ?? const [])) {
          final old = Map<String, dynamic>.from(oldRaw as Map);
          final principal = _int(old['principal']);
          if (principal <= 0) continue;
          previousLoanRow++;
          await tx.insert('legacy_loan_records', {
            'fund_id': fundId,
            'member_id': memberId,
            'borrower_name': name,
            'guarantor_name': '',
            'loan_label': (old['label'] ?? 'وام قبلی تسویه‌شده').toString(),
            'principal': principal,
            'remaining': 0,
            'issued_at_raw': '',
            'source_sheet': sheet,
            'source_row': previousLoanRow,
            'record_kind': 'legacy_settled',
            'schedule_json': '[]',
            'auxiliary_fund_id': null,
          });
        }
      }

      // بلاعوض متفرقه؛ هر خیر با عنوان و مبلغ مستقل ثبت می‌شود.
      for (final raw in (package['donations'] as List)) {
        final donation = Map<String, dynamic>.from(raw as Map);
        final amount = _int(donation['amount']);
        if (amount <= 0) continue;
        await tx.insert('transactions', {
          'fund_id': fundId,
          'member_id': null,
          'type': 'misc_donation',
          'amount': amount,
          'date': nowIso,
          'period': 'javanan-misc-donation-opening',
          'method': 'ورود از اکسل',
          'note': 'بلاعوض متفرقه • خیر: ${donation['donor']} • تاریخ درج‌شده: ${donation['dateRaw'] ?? ''}',
          'account_id': null,
          'created_at': nowIso,
        });
        sourceRows++;
      }

      // قرض‌الحسنه‌های دریافتی در دفتر مستقل قرض‌الحسنه متفرقه ثبت می‌شوند.
      for (final raw in miscLoanRows) {
        final loan = Map<String, dynamic>.from(raw);
        final amount = _int(loan['amount']);
        if (amount <= 0) continue;
        await tx.insert('miscellaneous_loans', {
          'fund_id': fundId,
          'account_id': defaultAccountId,
          'lender_name': loan['lender'].toString(),
          'principal': amount,
          'received_date': nowIso,
          'note': 'قرض‌الحسنه متفرقه از اکسل؛ تاریخ درج‌شده: ${loan['dateRaw'] ?? ''}',
          'created_at': nowIso,
        });
        sourceRows++;
      }

      // وام‌های غیرعضو: سوابق مستقل با برنامه ۱۰ قسطی.
      var nonMemberRow = 0;
      for (final raw in (package['nonmemberLoans'] as List)) {
        final loan = Map<String, dynamic>.from(raw as Map);
        final principal = _int(loan['principal']);
        final remaining = _int(loan['remaining']);
        if (principal <= 0 || remaining <= 0) continue;
        nonMemberRow++;
        final schedule = _buildLegacySchedule(remaining, _int(loan['arrears']), 15, now);
        final scheduleJson = jsonEncode(schedule);
        final referrer = (loan['referrer'] ?? '').toString().trim();
        final guarantee = (loan['guarantee'] ?? '').toString().trim();
        final loanId = await tx.insert('legacy_loan_records', {
          'fund_id': fundId,
          'member_id': null,
          'borrower_name': loan['name'].toString(),
          'guarantor_name': guarantee,
          'loan_label': referrer.isEmpty
              ? 'وام متفرقه غیرعضو'
              : 'وام متفرقه غیرعضو • معرف: $referrer',
          'principal': principal,
          'remaining': remaining,
          'issued_at_raw': (loan['dateRaw'] ?? '').toString(),
          'source_sheet': (loan['sheet'] ?? 'شماره').toString(),
          'source_row': nonMemberRow,
          'record_kind': 'miscellaneous',
          'schedule_json': scheduleJson,
          'auxiliary_fund_id': null,
        });
        await tx.insert('transactions', {
          'fund_id': fundId,
          'member_id': null,
          'type': 'loan_given',
          'amount': principal,
          'date': nowIso,
          'period': 'javanan-nonmember-loan:$loanId:disbursement',
          'method': 'ورود از اکسل',
          'note': 'اصل وام غیرعضو: ${loan['name']}',
          'account_id': null,
          'created_at': nowIso,
        });
        final repaid = principal - remaining;
        if (repaid > 0) {
          await tx.insert('transactions', {
            'fund_id': fundId,
            'member_id': null,
            'type': 'loan_payment',
            'amount': repaid,
            'date': nowIso,
            'period': 'javanan-nonmember-loan:$loanId:opening-repayment',
            'method': 'ورود مانده از اکسل',
            'note': 'بازپرداخت‌های قبلی وام غیرعضو: ${loan['name']}',
            'account_id': null,
            'created_at': nowIso,
          });
        }
        sourceRows++;
      }

      // مانده قدیمی ۶۱۲٬۰۰۰ تومانی دخل‌وخرج اکسل عمداً نادیده گرفته می‌شود.
      // تنخواه از گردش تازه تشکیل می‌شود: ۶۴۰٬۰۰۰ دریافت حق عضویت و ۲۸٬۰۰۰ هزینه.
      final membershipFeesTotal = (package['members'] as List).fold<int>(
        0,
        (sum, raw) => sum + _int(Map<String, dynamic>.from(raw as Map)['entryFee']),
      );
      if (membershipFeesTotal != _openingMembershipFees) {
        throw StateError('جمع حق عضویت اعضای فعلی باید ۶۴۰٬۰۰۰ تومان باشد؛ مقدار محاسبه‌شده: $membershipFeesTotal');
      }
      await tx.insert('petty_cash_transactions', {
        'fund_id': fundId,
        'type': 'in',
        'amount': _openingMembershipFees,
        'date': nowIso,
        'source': 'حق عضویت اعضای فعلی',
        'title': 'دریافت حق عضویت ۱۲۸ عضو',
        'note': 'حق عضویت ۱۲۸ عضو فعلی؛ هر عضو ۵٬۰۰۰ تومان. این مبلغ به‌صورت گردش جدید ثبت شده است.',
        'receipt_ref': '',
        'created_at': nowIso,
      });
      await tx.insert('petty_cash_transactions', {
        'fund_id': fundId,
        'type': 'out',
        'amount': _openingPettyCashExpense,
        'date': nowIso,
        'source': 'هزینه‌های صندوق',
        'title': 'هزینه‌های ثبت‌شده پیش از ورود اطلاعات',
        'note': 'کسر ۲۸٬۰۰۰ تومان هزینه از حق عضویت‌های تازه ثبت‌شده؛ مانده قدیمی دخل‌وخرج وارد نشده است.',
        'receipt_ref': '',
        'created_at': nowIso,
      });

      final importedCashAdjustment = _int(package['unclaimed']);
      await tx.insert('fund_control_settings', {
        'fund_id': fundId,
        'bank_balance': bankTotal,
        'unclaimed_adjustment': 0,
        'personal_capital': 0,
      });
      if (importedCashAdjustment != 0) {
        final isShortage = importedCashAdjustment < 0;
        final importedType = isShortage ? 'shortage' : 'unclaimed';
        final importedAmount = importedCashAdjustment.abs();
        final existingAdjustment = await tx.query(
          'fund_cash_adjustments',
          where: 'fund_id=? AND type=? AND amount=?',
          whereArgs: [fundId, importedType, importedAmount],
          limit: 1,
        );
        if (existingAdjustment.isEmpty) {
          await tx.insert('fund_cash_adjustments', {
            'fund_id': fundId,
            'type': importedType,
            'amount': importedAmount,
            'date': nowIso,
            'title': isShortage ? 'کسری صندوق ثبت‌شده در اطلاعات اولیه' : 'پول بی‌صاحب ثبت‌شده در اطلاعات اولیه',
            'note': 'مقدار اولیه منتقل‌شده از فایل اطلاعات صندوق جوانان؛ مستقل از موجودی حساب بانکی.',
            'source_key': 'javanan-import-cash-adjustment-$fundId',
            'created_at': nowIso,
          }, conflictAlgorithm: ConflictAlgorithm.ignore);
        }
      }

      await tx.update('import_batches', {
        'member_count': memberCount,
        'source_row_count': sourceRows + memberCount + previousLoanRow + nonMemberRow,
      }, where: 'id=?', whereArgs: [batchId]);

      await tx.insert('app_settings', {
        'key': 'last_selected_fund_id',
        'value': fundId.toString(),
      }, conflictAlgorithm: ConflictAlgorithm.replace);
    });
  }

  List<Map<String, dynamic>> _buildInstallments(
    int principal, int remaining, int arrears, int count, DateTime now,
  ) {
    final paidTotal = (principal - remaining).clamp(0, principal).toInt();
    final base = principal ~/ count;
    final remainder = principal % count;
    var paidLeft = paidTotal;
    var fullyPaid = 0;
    final rows = <Map<String, dynamic>>[];
    for (var i = 0; i < count; i++) {
      final amount = base + (i < remainder ? 1 : 0);
      final paid = paidLeft >= amount ? amount : (paidLeft > 0 ? paidLeft : 0);
      paidLeft -= paid;
      if (paid >= amount) fullyPaid++;
      DateTime due;
      if (paid >= amount) {
        due = DateTime(2025, 1, 1).add(Duration(days: 30 * i));
      } else {
        final overdueCount = arrears < count - fullyPaid
            ? (arrears < 0 ? 0 : arrears)
            : count - fullyPaid;
        if (i >= fullyPaid && i < fullyPaid + overdueCount) {
          final overdueIndex = i - fullyPaid;
          due = now.subtract(Duration(days: 35 + 30 * (overdueCount - 1 - overdueIndex)));
        } else {
          final futureIndex = i - fullyPaid - overdueCount;
          due = DateTime(2027, 1, 12).add(Duration(days: 30 * (futureIndex < 0 ? 0 : futureIndex)));
        }
      }
      rows.add({
        'amount': amount,
        'paidAmount': paid,
        'due': due.toIso8601String(),
      });
    }
    return rows;
  }

  List<Map<String, dynamic>> _buildLegacySchedule(
    int remaining, int arrears, int count, DateTime now,
  ) {
    final units = remaining ~/ 1000;
    final base = units ~/ count;
    final remainder = units % count;
    final overdueCount = arrears < count ? (arrears < 0 ? 0 : arrears) : count;
    final rows = <Map<String, dynamic>>[];
    for (var i = 0; i < count; i++) {
      final amount = base + (i < remainder ? 1 : 0);
      final due = i < overdueCount
          ? now.subtract(Duration(days: 35 + 30 * (overdueCount - 1 - i)))
          : DateTime(2027, 1, 12).add(Duration(days: 30 * (i - overdueCount)));
      rows.add({
        'amount': amount,
        'due': due.toIso8601String(),
        'paid_amount': 0,
      });
    }
    return rows;
  }

  Future<void> _insertTransaction(
    Transaction tx,
    int fundId,
    int memberId,
    String type,
    int amount,
    String date,
    String note,
  ) async {
    if (amount <= 0) return;
    await tx.insert('transactions', {
      'fund_id': fundId,
      'member_id': memberId,
      'type': type,
      'amount': amount,
      'date': date,
      'period': 'javanan-opening',
      'method': 'ورود از اکسل',
      'note': note,
      'account_id': null,
      'created_at': date,
    });
  }

  int _int(dynamic value) {
    if (value is num) return value.round();
    return int.tryParse((value ?? '').toString()) ?? 0;
  }

  int _groupColor(int index) {
    const colors = [
      0xFF176B5B, 0xFF275D9A, 0xFF8A5A24, 0xFF7B4B8D, 0xFF39736A,
      0xFF9A5262, 0xFF536A32, 0xFF416A86, 0xFF846A35, 0xFF655B8B,
    ];
    return colors[index % colors.length];
  }
}
