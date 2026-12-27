import 'dart:io';
import 'dart:convert';
import 'package:flutter/services.dart';
import 'package:shamsi_date/shamsi_date.dart';
import 'package:sqflite/sqflite.dart';
import '../data/app_database.dart';

class LegacyFundImporter {
  static const _sourceKey = 'fund-imam-hasan-1405-v1';
  static const _multiplier = 1000;
  // Cell K2 in the source workbook (4,077,430 thousand toman).
  static const _excelLifetimeLoanTotal = 4077430000;
  static const _months = <String,int>{
    'فروردین':1,'اردیبهشت':2,'خرداد':3,'تیر':4,'مرداد':5,'شهریور':6,
    'مهر':7,'آبان':8,'آذر':9,'دی':10,'بهمن':11,'اسفند':12,
  };

  Future<void> importBundledIfNeeded() async {
    final db = await AppDatabase.instance.database;
    final found = await db.query('import_batches', where:'source_key=?', whereArgs:[_sourceKey], limit:1);
    if (found.isNotEmpty) { await _repairExistingImport(db); await _syncExcelHusseinzadehBalances(db); return; }
    final encoded = [await rootBundle.loadString('assets/data/fund_data.b64'),await rootBundle.loadString('assets/data/fund_data.b64.part1b'),await rootBundle.loadString('assets/data/fund_data.b64.part2'),await rootBundle.loadString('assets/data/fund_data.b64.part3'),await rootBundle.loadString('assets/data/fund_data.b64.part4')].join().trim();
    final package = _expand(jsonDecode(utf8.decode(gzip.decode(base64Decode(encoded)))) as Map<String,dynamic>);
    // Excel reconciliation (source workbook checked 2026-12-18).
    // Only the confirmed mismatching summary values are corrected here;
    // all historical rows and bank/account balances remain unchanged.
    final excelCorrections = <String,Map<String,int>>{
      'هادی امیری(3سهم)': {'debt':70550,'loanTotal':245900},
      'رضا جامعیان(5سهم)': {'share':50895,'debt':84600},
    };
    for (final raw in (package['members'] as List<dynamic>)) {
      final member = raw as Map<String,dynamic>;
      final correction = excelCorrections[member['name']];
      if (correction == null) continue;
      final summary = member['summary'] as Map<String,dynamic>;
      for (final entry in correction.entries) {
        summary[entry.key] = {'cached':entry.value};
      }
      if (correction.containsKey('share')) {
        final rows = member['shareRows'] as List<dynamic>;
        for (final rawRow in rows) {
          final row = rawRow as Map<String,dynamic>;
          if ((row['date'] ?? '').toString().contains('قبلی')) {
            row['amount'] = (_number(row['amount']) ?? 0) + 800;
            break;
          }
        }
      }
      if (correction.containsKey('debt')) {
        final schedules = member['loanSchedules'] as List<dynamic>;
        if (member['name'] == 'رضا جامعیان(5سهم)' && schedules.isNotEmpty) {
          (schedules.first as Map<String,dynamic>)['remaining'] = correction['debt'];
        }
      }
    }
    final now = DateTime.now();
    final funds = await db.query('funds', where:'archived=0', orderBy:'id DESC');
    if (funds.isEmpty) throw StateError('صندوق پیش‌فرض پیدا نشد.');
    var fundId = funds.first['id'] as int;
    final existingMembers = await db.query('members', where:'fund_id=?', whereArgs:[fundId], limit:1);
    if (existingMembers.isNotEmpty) {
      fundId = await db.insert('funds', {
        'name':'صندوق قرض‌الحسنه امام حسن مجتبی علیه السلام',
        'description':'اطلاعات منتقل‌شده از فایل اکسل صندوق',
        'currency':'تومان',
        'start_date':now.toIso8601String(),
      });
    } else {
      await db.update('funds', {
        'name':'صندوق قرض‌الحسنه امام حسن مجتبی علیه السلام',
        'description':'اطلاعات منتقل‌شده از فایل اکسل صندوق',
        'currency':'تومان',
      }, where:'id=?', whereArgs:[fundId]);
    }

    final defaultAccounts = await db.query('fund_accounts',where:'fund_id=? AND is_default=1',whereArgs:[fundId],limit:1);
    if(defaultAccounts.isEmpty){
      await db.insert('fund_accounts',{'fund_id':fundId,'name':'حساب پیش‌فرض','opening_balance':0,'is_default':1,'active':1,'created_at':now.toIso8601String()});
    }

    await db.transaction((tx) async {
      final batchId = await tx.insert('import_batches', {
        'source_key':_sourceKey,
        'source_name':package['source'] ?? 'صندوق امام حسن مجتبی',
        'imported_at':now.toIso8601String(),
        'member_count':0,
        'source_row_count':0,
      });
      final groupIds = <String,int>{};
      var order = 0;
      for (final item in (package['groups'] as List<dynamic>)) {
        final g = item as Map<String,dynamic>;
        final name = g['name'] as String;
        groupIds[name] = await tx.insert('member_groups', {
          'fund_id':fundId,'name':name,'sort_order':order++,
          'color':_groupColor(order-1),
        });
      }
      final memberIds = <String,int>{};
      final memberNameIds = <String,int>{};
      var transactionCount = 0;
      var legacyLoanCount = 0;
      for (final item in (package['members'] as List<dynamic>)) {
        final m = item as Map<String,dynamic>;
        final displayName = (m['name'] as String).trim();
        final cleanName = displayName.replaceAll(RegExp(r'\s*\(\s*\d+\s*سهم\s*\)'), '').trim();
        final sheet = m['sheet'] as String;
        final rows = m['shareRows'] as List<dynamic>;
        final parsedShares = <Map<String,dynamic>>[];
        var shareNet = 0;
        DateTime? firstShareDate;
        for (final raw in rows) {
          final r = raw as Map<String,dynamic>;
          final amount = _number(r['amount']);
          final date = _date(r['date']);
          if (amount == null || amount == 0 || date == null) continue;
          parsedShares.add({'amount':amount,'date':date.value,'raw':r['date'],'inferred':date.inferred,'row':r['row']});
          shareNet += amount;
          if (firstShareDate == null || date.value.isBefore(firstShareDate)) firstShareDate = date.value;
        }
        final savingRows = m['savingRows'] as List<dynamic>;
        final parsedSavings = <Map<String,dynamic>>[];
        var savingNet = 0;
        for (final raw in savingRows) {
          final r = raw as Map<String,dynamic>;
          final amount = _number(r['amount']);
          final date = _date(r['date']);
          if (amount == null || amount == 0 || date == null) continue;
          parsedSavings.add({'amount':amount,'date':date.value,'raw':r['date'],'inferred':date.inferred,'row':r['row']});
          savingNet += amount;
        }
        final summary = m['summary'] as Map<String,dynamic>;
        final totalShare = _number(summary['share']) ?? rows.fold<int>(0,(sum,x)=>sum+(_number((x as Map)['amount'])??0));
        final totalSaving = _number(summary['saving']) ?? savingRows.fold<int>(0,(sum,x)=>sum+(_number((x as Map)['amount'])??0));
        final totalGrant = _number(summary['grant']) ?? 0;
        final debt = _number(summary['debt']) ?? 0;
        final joinedAt = firstShareDate ?? now;
        final memberId = await tx.insert('members', {
          'fund_id':fundId,
          'code':'XL-${sheet.hashCode.abs()}',
          'name':cleanName.isEmpty?displayName:cleanName,
          'phone':'',
          'note':'انتقال از برگه «$sheet» در فایل اکسل صندوق',
          'joined_at':joinedAt.toIso8601String(),
          'group_id':groupIds[m['group'] as String],
        });
        memberIds[sheet] = memberId;
        memberNameIds[cleanName.replaceAll(' ','').replaceAll('‌','')] = memberId;

        Future<void> movement(String type,int amount,DateTime date,String note,{String period='imported'}) async {
          if (amount<=0) return;
          await tx.insert('transactions',{
            'fund_id':fundId,'member_id':memberId,'type':type,'amount':amount,
            'date':date.toIso8601String(),'period':period,'method':'ورود از اکسل',
            'note':note,'created_at':now.toIso8601String(),
          });
          transactionCount++;
        }
        for (final r in parsedShares) {
          final amount = r['amount'] as int;
          final type = amount<0?'share_out':'share';
          await movement(type,amount.abs()*_multiplier,r['date'] as DateTime,
            'سابقه سهم از اکسل؛ تاریخ درج‌شده: ${r['raw']}${r['inferred']==true?' (سال با فرض ۱۴۰۵ تفسیر شده)':''}؛ ردیف ${r['row']}');
        }
        final shareResidual = totalShare-shareNet;
        if (shareResidual>0) await movement('opening_share',shareResidual*_multiplier,now,'مانده تجمیعی سهم از اکسل؛ سوابق فاقد تاریخ در آرشیو منبع حفظ شده‌اند.',period:'imported-opening');
        if (shareResidual<0) await movement('share_out',(-shareResidual)*_multiplier,now,'تعدیل مانده سهم مطابق جمع نهایی فایل اکسل.',period:'imported-opening');
        for (final r in parsedSavings) {
          final amount = r['amount'] as int;
          await movement(amount<0?'saving_out':'saving_in',amount.abs()*_multiplier,r['date'] as DateTime,
            'سابقه پس‌انداز از اکسل؛ تاریخ درج‌شده: ${r['raw']}${r['inferred']==true?' (سال با فرض ۱۴۰۵ تفسیر شده)':''}؛ ردیف ${r['row']}');
        }
        final savingResidual = totalSaving-savingNet;
        if (savingResidual>0) await movement('opening_saving',savingResidual*_multiplier,now,'مانده تجمیعی پس‌انداز از اکسل.',period:'imported-opening');
        if (savingResidual<0) await movement('saving_out',(-savingResidual)*_multiplier,now,'تعدیل مانده پس‌انداز مطابق جمع نهایی فایل اکسل.',period:'imported-opening');
        if (totalGrant>0 && cleanName.replaceAll(' ','').replaceAll('‌','')!='محمداستادحسینی') await movement('grant',totalGrant*_multiplier,now,'جمع بلاعوض ثبت‌شده در برگه اکسل؛ جزئیات خام در سوابق واردشده نگهداری شده است.',period:'imported-opening');
        if (debt>0) await movement('opening_loan',debt*_multiplier,now,'مانده بدهی فعلی طبق خلاصه فایل اکسل؛ تاریخچه وام‌ها در سوابق قدیمی حفظ شده است.');

        final sourcePayload = jsonEncode(m);
        await tx.insert('imported_source_rows',{
          'batch_id':batchId,'sheet_name':sheet,'row_number':0,'cells_json':sourcePayload,
        });

        final oldLoans = m['oldLoans'] as List<dynamic>;
        final schedules = m['loanSchedules'] as List<dynamic>;
        final matchedMainRows = <int>{};
        for (var scheduleIndex = 0; scheduleIndex < schedules.length; scheduleIndex++) {
          final l = schedules[scheduleIndex] as Map<String,dynamic>;
          final principal = _number(l['principal']);
          final remaining = _number(l['remaining']);
          int? matchedIndex;
          for (var i = 0; i < oldLoans.length; i++) {
            if (matchedMainRows.contains(i)) continue;
            final mainRow = oldLoans[i] as Map<String,dynamic>;
            final rowLabel=(mainRow['label']??'').toString().trim();
            final explicitlyMain=rowLabel.startsWith('اصلی')||rowLabel.startsWith('وام اصلی');
            final explicitlyPrevious=rowLabel.contains('قبلی');
            if(!explicitlyPrevious&&
                (explicitlyMain||(rowLabel.isEmpty&&
                  _number(mainRow['principal'])==principal&&
                  _number(mainRow['remaining'])==remaining))){
              matchedIndex=i;
              matchedMainRows.add(i);
              break;
            }
          }
          final mainRow = matchedIndex == null ? null : oldLoans[matchedIndex] as Map<String,dynamic>;
          final scheduleRows = (l['installments'] as List<dynamic>).map((x) {
            final row = x as Map<String,dynamic>;
            return <String,dynamic>{
              'row':row['row'],'label':row['label'],'amount':row['amount'],
              'due':row['due'],'paid':row['paid'],
            };
          }).toList();
          final issueDate = _date(l['date']);
          if (issueDate != null && principal != null && principal > 0) {
            await movement('loan_given',principal*_multiplier,issueDate.value,
              'وام ثبت‌شده در برگه $sheet؛ تاریخ اصلی: ${l['date']}');
          }
          for (final installment in scheduleRows) {
            final paidDate = _date(installment['paid']);
            final paidAmount = _number(installment['amount']);
            if (paidDate != null && paidAmount != null && paidAmount > 0) {
              await movement('loan_payment',paidAmount*_multiplier,paidDate.value,
                'قسط پرداخت‌شده وام برگه $sheet؛ تاریخ اصلی: ${installment['paid']}؛ ردیف ${installment['row']}');
            }
          }
          final label = mainRow?['label']?.toString() ??
              (schedules.length == 1 ? 'وام اصلی' : 'وام اصلی ${scheduleIndex + 1}');
          await _insertLegacyLoan(tx,fundId,memberId,cleanName,label,
            principal==null?null:principal*_multiplier,
            remaining==null?null:remaining*_multiplier,
            _dateText(l['date']),sheet,(l['startRow'] as num).toInt(),'legacy',scheduleRows);
          legacyLoanCount++;
        }
        // ردیف‌های فعالِ جدول وام که جدول اقساط جداگانه ندارند، وام مستقل‌اند.
        // ردیف‌های تسویه‌شده (مانده صفر یا فاقد مانده) در سابقه کل وام‌ها می‌مانند،
        // اما به‌عنوان بدهی فعال وارد فهرست وام‌ها نمی‌شوند.
        for (var i = 0; i < oldLoans.length; i++) {
          if (matchedMainRows.contains(i)) continue;
          final l = oldLoans[i] as Map<String,dynamic>;
          final principal = _number(l['principal']);
          final remaining = _number(l['remaining']);
          final previousLoan = _isPreviousLoan(l['label']);
          final settledHistorical = previousLoan || remaining == null || remaining <= 0;
          if ((principal == null || principal <= 0) && !settledHistorical) continue;
          // ردیف‌های خارج از جدول اقساط با مانده صفر/خالی نیز سابقه تسویه‌شده‌اند.
          final settledPrevious = settledHistorical && (remaining == null || remaining <= 0);
          await _insertLegacyLoan(tx,fundId,memberId,cleanName,
            l['label']?.toString() ?? 'وام قبلی',
            principal == null || principal <= 0 ? null : principal*_multiplier,
            settledPrevious ? 0 : remaining*_multiplier,'',sheet,(l['row'] as num).toInt(),
            settledPrevious ? 'legacy_settled' : 'legacy',const []);
          legacyLoanCount++;
        }
      }

      final grantHistory = package['grantHistory'];
      if (grantHistory != null) {
        final grantMemberKey = (grantHistory['member'] as String).replaceAll(' ','').replaceAll('‌','');
        final grantMemberId = memberNameIds[grantMemberKey];
        Map<String,dynamic>? owner;
        for (final item in (package['members'] as List<dynamic>)) {
          final candidate = item as Map<String,dynamic>;
          if ((candidate['name'] as String).replaceAll(' ','').replaceAll('‌','') == grantMemberKey) {
            owner = candidate;
            break;
          }
        }
        final targetGrant = owner == null ? 0 : (_number((owner['summary'] as Map)['grant']) ?? 0);
        var datedGrantTotal = 0;
        if (grantMemberId != null) {
          for (final raw in (grantHistory['rows'] as List<dynamic>)) {
            final row = raw as Map<String,dynamic>;
            final amount = _number(row['amount']);
            final parsedDate = _date(row['date']);
            if (amount == null || amount <= 0) continue;
            datedGrantTotal += amount;
            await tx.insert('transactions',{
              'fund_id':fundId,'member_id':grantMemberId,'type':'grant','amount':amount*_multiplier,
              'date':(parsedDate?.value??now).toIso8601String(),
              'period':parsedDate==null?'imported-grant-opening':'imported-grant','method':'ورود از اکسل',
              'note':'سابقه بلاعوض از برگه ${grantHistory['sheet']}؛ تاریخ اصلی: ${row['date']}${parsedDate==null?' (تاریخ دقیق نامشخص)':''}؛ ردیف ${row['row']}',
              'created_at':now.toIso8601String(),
            });
            transactionCount++;
          }
          final residual = targetGrant-datedGrantTotal;
          if (residual > 0) {
            await tx.insert('transactions',{
              'fund_id':fundId,'member_id':grantMemberId,'type':'grant','amount':residual*_multiplier,
              'date':now.toIso8601String(),'period':'imported-grant-opening','method':'ورود از اکسل',
              'note':'مانده بلاعوض تجمیعی؛ تاریخ دقیق در فایل مشخص نشده است.',
              'created_at':now.toIso8601String(),
            });
            transactionCount++;
          }
        }
      }

      // نذرها در دفتر مستقل کمک‌های بلاعوض متفرقه ثبت می‌شوند، نه به‌عنوان عضو صندوق.
      var donationNet = 0;
      for (final raw in (package['donations'] as List<dynamic>)) {
        final r = raw as Map<String,dynamic>;
        final amount = _number(r['amount']);
        final parsedDate = _date(r['date']);
        if (amount==null || amount<=0) continue;
        donationNet += amount;
        await tx.insert('transactions',{
          'fund_id':fundId,'member_id':null,'type':'misc_donation','amount':amount*_multiplier,
          'date':(parsedDate?.value??now).toIso8601String(),
          'period':parsedDate==null?'nazr-opening':'nazr','method':'ورود از اکسل',
          'note':'نذر حضرت مهدی (عج)؛ اهداکننده: ${r['donor']??'نامشخص'}؛ تاریخ اصلی: ${r['date']}${parsedDate==null?' (تاریخ دقیق نامشخص)':''}',
          'created_at':now.toIso8601String(),
        });
        transactionCount++;
      }
      final nazrTotal = _number(package['donationTotal']) ?? donationNet;
      if (nazrTotal-donationNet>0) {
        await tx.insert('transactions',{
          'fund_id':fundId,'member_id':null,'type':'misc_donation','amount':(nazrTotal-donationNet)*_multiplier,
          'date':now.toIso8601String(),'period':'nazr-opening','method':'ورود از اکسل',
          'note':'مانده قبلی نذر؛ تاریخ دقیق در فایل مشخص نشده است.',
          'created_at':now.toIso8601String(),
        });
        transactionCount++;
      }

      final auxiliaryFundId = await tx.insert('auxiliary_funds',{'fund_id':fundId,'name':'صندوق حسین‌زاده','opening_balance':0,'active':1,'created_at':now.toIso8601String()});

      for (final raw in (package['guarantees'] as List<dynamic>)) {
        final g = raw as Map<String,dynamic>;
        final borrowerRaw = g['borrower']?.toString() ?? 'وام‌گیرنده نامشخص';
        final match = RegExp(r'\(([^)]+)\)').firstMatch(borrowerRaw);
        final borrower = match?.group(1) ?? borrowerRaw;
        final guarantor = g['guarantor']?.toString() ?? '';
        final principal = _number(g['principal']);
        final remaining = _number(g['remaining']);
        final schedule = (g['schedule'] as List<dynamic>);
        int? linkedMember;
        final normalizedBorrower = borrower.replaceAll(' ','').replaceAll('‌','');
        linkedMember = memberNameIds[normalizedBorrower];
        final sourceSheet = g['sheet'] as String;
        final recordKind = sourceSheet.contains('حسین زاده') ? 'husseinzadeh' : 'legacy';
        if(recordKind=='legacy') linkedMember=null; // این پنج وام متعلق به غیرعضوهای صندوق اصلی‌اند.
        await _insertLegacyLoan(tx,fundId,linkedMember,borrower,'وام ${sourceSheet}',
          principal==null?null:principal*_multiplier,remaining==null?null:remaining*_multiplier,
          _dateText(g['date']),sourceSheet,1,recordKind,schedule,guarantorName:guarantor,
          auxiliaryFundId:recordKind=='husseinzadeh'?auxiliaryFundId:null);
        await tx.insert('imported_source_rows',{
          'batch_id':batchId,'sheet_name':g['sheet'],'row_number':0,'cells_json':jsonEncode(g),
        });
        legacyLoanCount++;
      }

      await tx.insert('imported_source_rows',{
        'batch_id':batchId,'sheet_name':'نذر حضرت مهدی','row_number':0,
        'cells_json':jsonEncode(package['donations']),
      });
      if (grantHistory!=null) {
        await tx.insert('imported_source_rows',{
          'batch_id':batchId,'sheet_name':grantHistory['sheet'] as String,
          'row_number':0,'cells_json':jsonEncode(grantHistory),
        });
      }
      await tx.insert('fund_control_settings',{'fund_id':fundId,'bank_balance':61215000,'unclaimed_adjustment':-205000,'personal_capital':0},conflictAlgorithm:ConflictAlgorithm.ignore);
      await tx.insert('app_settings',{'key':'legacy_total_loans_issued_$fundId','value':_excelLifetimeLoanTotal.toString()},conflictAlgorithm:ConflictAlgorithm.replace);
      await tx.insert('app_settings',{'key':'legacy_hz_capital_$fundId','value':'57500000'},conflictAlgorithm:ConflictAlgorithm.replace);
      final defaultAccount = await tx.query('fund_accounts',where:'fund_id=? AND is_default=1',whereArgs:[fundId],limit:1);
      if(defaultAccount.isNotEmpty){await tx.update('fund_accounts',{'opening_balance':61215000},where:'id=?',whereArgs:[defaultAccount.first['id']]);}
      await tx.update('import_batches',{
        'member_count':memberIds.length,
        'source_row_count':memberIds.length+(package['guarantees'] as List).length+1,
      },where:'id=?',whereArgs:[batchId]);
      await tx.insert('app_settings',{'key':'legacy_import_summary','value':jsonEncode({
        'fundId':fundId,'members':memberIds.length,'transactions':transactionCount,
        'legacyLoans':legacyLoanCount,'groups':groupIds.length,
      })},conflictAlgorithm:ConflictAlgorithm.replace);
    });
  }

  Future<void> _insertLegacyLoan(
    Transaction tx,int fundId,int? memberId,String borrower,String label,
    int? principal,int? remaining,String dateRaw,String sheet,int row,
    String kind,List<dynamic> schedule,{String guarantorName='',int? auxiliaryFundId}) async {
    await tx.insert('legacy_loan_records',{
      'fund_id':fundId,'member_id':memberId,'borrower_name':borrower,
      'guarantor_name':guarantorName,'loan_label':label,'principal':principal,
      'remaining':remaining,'issued_at_raw':dateRaw,'source_sheet':sheet,
      'source_row':row,'record_kind':kind,'schedule_json':jsonEncode(schedule),'auxiliary_fund_id':auxiliaryFundId,
    });
  }

  int? _number(dynamic value) {
    if (value is num) return value.round();
    if (value is Map && value['cached']!=null) return _number(value['cached']);
    if (value is Map && value['date']!=null) return null;
    if (value is Map && value['formula']!=null) return null;
    if (value is String) {
      final s = _digits(value).replaceAll(',','').replaceAll('٬','').replaceAll(' ','');
      return int.tryParse(s);
    }
    return null;
  }

  String _normalizeLoanLabel(dynamic raw) {
    return _digits((raw??'').toString())
      .replaceAll('‌','')
      .replaceAll(' ','')
      .replaceAll('ك','ک')
      .replaceAll('ي','ی')
      .toLowerCase();
  }

  bool _isPreviousLoan(dynamic rawLabel) {
    final label=_digits((rawLabel??'').toString()).replaceAll('‌',' ').trim().toLowerCase();
    return label.contains('قبلی') || RegExp(r'previous\s*loan').hasMatch(label);
  }

  String _digits(String value) {
    const fa='۰۱۲۳۴۵۶۷۸۹', ar='٠١٢٣٤٥٦٧٨٩', en='0123456789';
    var result=value;
    for (var i=0;i<10;i++) {
      result=result.replaceAll(fa[i],en[i]).replaceAll(ar[i],en[i]);
    }
    return result;
  }

  String _dateText(dynamic value) {
    if(value is Map && value['date']!=null)return value['date'].toString();
    final raw=value?.toString().trim()??'';
    final wrapped=RegExp(r'^\{date:\s*([^,}]+)').firstMatch(raw);
    return wrapped?.group(1)?.trim()??raw;
  }

  _ParsedDate? _date(dynamic value) {
    if (value is Map && value['date'] is String) {
      final parsed=DateTime.tryParse(value['date'] as String);
      return parsed==null?null:_ParsedDate(parsed,false);
    }
    if (value is! String) return null;
    final raw=_digits(value.trim());
    final jalaliIso=RegExp(r'^(1[234]\d{2})[-/](\d{1,2})[-/](\d{1,2})$').firstMatch(raw);
    if (jalaliIso!=null) {
      var year=int.parse(jalaliIso.group(1)!);
      final month=int.parse(jalaliIso.group(2)!);
      final day=int.parse(jalaliIso.group(3)!);
      return _historicalJalali(year,month,day,false);
    }
    final iso=DateTime.tryParse(raw);
    if (iso!=null) return _ParsedDate(iso,false);
    var normalized=raw.replaceAll('‌','').replaceAll(' ','').replaceAll('ك','ک').replaceAll('ي','ی');
    final monthPattern=_months.keys.map(RegExp.escape).join('|');
    final match=RegExp('(اول|[0-9]{1,2})($monthPattern)([0-9]{2,4})?').firstMatch(normalized);
    if (match==null) return null;
    final day=match.group(1)=='اول'?1:int.tryParse(match.group(1)!);
    final month=_months[match.group(2)];
    if (day==null||month==null||day<1||day>31) return null;
    final yearText=match.group(3);
    final today=Gregorian.fromDateTime(DateTime.now()).toJalali();
    var year=today.year;
    if (yearText!=null) {
      year=int.parse(yearText);
      if (yearText.length==2) year += year>=90?1300:1400;
      if (yearText.length==3) year += 1000;
    } else if (month>today.month) {
      year--;
    }
    return _historicalJalali(year,month,day,yearText==null);
  }

  _ParsedDate? _historicalJalali(int year,int month,int day,bool inferred) {
    try {
      var value=Jalali(year,month,day);
      final today=Gregorian.fromDateTime(DateTime.now()).toJalali();
      if (value.year>today.year || (value.year==today.year && (value.month>today.month || (value.month==today.month && value.day>today.day)))) {
        value=Jalali(value.year-1,value.month,value.day);
      }
      return _ParsedDate(value.toDateTime(),inferred);
    } catch (_) { return null; }
  }

  Future<void> _repairImportedMemberLoans(Database db, int fundId) async {
    final batches = await db.query('import_batches',
      where:'source_key=?',whereArgs:[_sourceKey],limit:1);
    if (batches.isEmpty) return;
    final sourceRows = await db.query('imported_source_rows',
      where:'batch_id=? AND row_number=0',whereArgs:[batches.first['id']]);
    await db.transaction((tx) async {
      for (final sourceRow in sourceRows) {
        final decoded = jsonDecode(sourceRow['cells_json'] as String);
        if (decoded is! Map || decoded['loanSchedules'] is! List ||
            decoded['oldLoans'] is! List || decoded['name'] == null) continue;
        final payload = Map<String,dynamic>.from(decoded);
        final sheet = (payload['sheet'] ?? sourceRow['sheet_name']).toString();
        final displayName = payload['name'].toString().trim();
        final cleanName = displayName.replaceAll(RegExp(r'\s*\(\s*\d+\s*سهم\s*\)'), '').trim();
        var memberRows = await tx.query('members',
          where:'fund_id=? AND note=?',whereArgs:[
            fundId,'انتقال از برگه «$sheet» در فایل اکسل صندوق',
          ],limit:1);
        if (memberRows.isEmpty) {
          memberRows = await tx.query('members',
            where:'fund_id=? AND name=?',whereArgs:[fundId,cleanName],limit:1);
        }
        if (memberRows.isEmpty) continue;
        final memberId = (memberRows.first['id'] as num).toInt();
        final existingRows = await tx.query('legacy_loan_records',
          where:'fund_id=? AND member_id=? AND source_sheet=? AND record_kind=?',
          whereArgs:[fundId,memberId,sheet,'legacy']);
        final existingBySourceRow = <int,Map<String,Object?>>{};
        for (final row in existingRows) {
          final sourceRowNumber = (row['source_row'] as num?)?.toInt();
          if (sourceRowNumber != null) existingBySourceRow[sourceRowNumber] = row;
        }

        final oldLoans = payload['oldLoans'] as List;
        final schedules = payload['loanSchedules'] as List;
        final matchedMainRows = <int>{};
        for (var scheduleIndex=0;scheduleIndex<schedules.length;scheduleIndex++) {
          final raw = schedules[scheduleIndex];
          if (raw is! Map) continue;
          final schedule = Map<String,dynamic>.from(raw);
          final principal = _number(schedule['principal']);
          final remaining = _number(schedule['remaining']);
          int? matchedIndex;
          for (var i=0;i<oldLoans.length;i++) {
            if (matchedMainRows.contains(i) || oldLoans[i] is! Map) continue;
            final mainRow = oldLoans[i] as Map;
            if (_number(mainRow['principal']) == principal &&
                _number(mainRow['remaining']) == remaining) {
              matchedIndex=i;
              matchedMainRows.add(i);
              break;
            }
          }
          final mainRow = matchedIndex==null ? null : oldLoans[matchedIndex] as Map;
          final scheduleRowNumber = (schedule['startRow'] as num?)?.toInt() ?? scheduleIndex+1;
          final mainRowNumber = (mainRow?['row'] as num?)?.toInt();
          final scheduleExisting = existingBySourceRow[scheduleRowNumber];
          final mainExisting = mainRowNumber==null ? null : existingBySourceRow[mainRowNumber];
          // در نسخه‌های قبلی ممکن است کاربر روی یکی از دو ردیف تکراری پرداخت یا ویرایش انجام داده باشد.
          // همان رکورد موجود را نگه می‌داریم و ماندهٔ پرداخت‌شده را به رکورد واحد منتقل می‌کنیم.
          final canonical = scheduleExisting ?? mainExisting;
          if (canonical == null) continue; // اگر کاربر وام را حذف کرده، دوباره ایجادش نمی‌کنیم.
          final canonicalId = (canonical['id'] as num).toInt();
          final sourcePrincipal = principal;
          final canonicalPrincipal = (canonical['principal'] as num?)?.toInt();
          final mainPrincipal = (mainExisting?['principal'] as num?)?.toInt();
          var mergedPrincipal = canonicalPrincipal ?? mainPrincipal ?? sourcePrincipal;
          if (canonicalPrincipal == sourcePrincipal && mainPrincipal != null &&
              mainPrincipal != sourcePrincipal) mergedPrincipal = mainPrincipal;
          final sourceRemaining = remaining;
          final canonicalRemaining = (canonical['remaining'] as num?)?.toInt();
          final mainRemaining = (mainExisting?['remaining'] as num?)?.toInt();
          int? mergedRemaining;
          if (canonicalRemaining == null) {
            mergedRemaining = mainRemaining ?? sourceRemaining;
          } else if (mainRemaining == null) {
            mergedRemaining = canonicalRemaining;
          } else if (canonicalRemaining == sourceRemaining && mainRemaining != sourceRemaining) {
            mergedRemaining = mainRemaining;
          } else if (mainRemaining == sourceRemaining && canonicalRemaining != sourceRemaining) {
            mergedRemaining = canonicalRemaining;
          } else {
            mergedRemaining = canonicalRemaining < mainRemaining ? canonicalRemaining : mainRemaining;
          }
          final sourceInstallments = (schedule['installments'] as List? ?? const [])
              .map((item) => Map<String,dynamic>.from(item as Map)).toList();
          final canonicalSchedule = (canonical['schedule_json'] as String?) ?? '[]';
          final hasCanonicalSchedule = canonicalSchedule != '[]' && canonicalSchedule.isNotEmpty;
          await tx.update('legacy_loan_records',{
            'loan_label':mainRow?['label']?.toString() ??
                (schedules.length==1 ? 'وام اصلی' : 'وام اصلی ${scheduleIndex+1}'),
            'principal':mergedPrincipal==null?null:
                ((canonicalPrincipal??mainPrincipal)!=null ? mergedPrincipal : mergedPrincipal*_multiplier),
            'remaining':mergedRemaining==null?null:
                ((canonicalRemaining??mainRemaining)!=null ? mergedRemaining : mergedRemaining*_multiplier),
            'issued_at_raw':(canonical['issued_at_raw'] as String?)?.isNotEmpty==true
                ? canonical['issued_at_raw'] : _dateText(schedule['date']),
            'source_row':scheduleRowNumber,
            'schedule_json':hasCanonicalSchedule ? canonicalSchedule : jsonEncode(sourceInstallments),
          },where:'id=?',whereArgs:[canonicalId]);

          if (scheduleExisting != null && mainExisting != null &&
              (scheduleExisting['id'] as num).toInt() != (mainExisting['id'] as num).toInt()) {
            final duplicateId = (mainExisting['id'] as num).toInt();
            await tx.rawUpdate(
              'UPDATE transactions SET period=REPLACE(period, ?, ?) WHERE fund_id=? AND period LIKE ?',
              ['member-legacy-loan:$duplicateId:','member-legacy-loan:$canonicalId:',
                fundId,'member-legacy-loan:$duplicateId:%'],
            );
            await tx.update('audit_log',{'entity_id':canonicalId},
              where:'entity=? AND entity_id=?',whereArgs:['member_legacy_loan',duplicateId]);
            await tx.delete('legacy_loan_records',where:'id=?',whereArgs:[duplicateId]);
          }
        }

        // وام‌های قبلیِ فعال که جدول اقساط جدا ندارند، مستقل باقی می‌مانند.
        // ردیف با مانده صفر یا بدون مانده، بدهی فعال نیست و وارد فهرست نمی‌شود.
        for (var i=0;i<oldLoans.length;i++) {
          if (matchedMainRows.contains(i) || oldLoans[i] is! Map) continue;
          final old = oldLoans[i] as Map;
          final sourceRemaining = _number(old['remaining']);
          final sourceRowNumber = (old['row'] as num?)?.toInt() ?? i+1;
          final existing = existingBySourceRow[sourceRowNumber];
          // سابقهٔ وام صفرمانده هم باید نگه داشته شود؛ صفر بودن مانده یعنی تسویه،
          // نه حذف سابقه. حذف این ردیف‌ها باعث ناپدیدشدن وام از صفحه عضو می‌شود،
          // در حالی که جمع‌های مالی و تراکنش‌های تاریخی آن هنوز باقی‌اند.
          if (existing != null && (sourceRemaining == null || sourceRemaining == 0)) {
            await tx.update('legacy_loan_records',
              {'remaining':0,'record_kind':'legacy_settled'},
              where:'id=?',whereArgs:[existing['id']]);
            continue;
          }
          if (existing == null) continue; // حذف قبلی کاربر حفظ می‌شود.
          final currentRemaining = (existing['remaining'] as num?)?.toInt() ?? 0;
          if (currentRemaining == 0) {
            await tx.update('legacy_loan_records',
              {'remaining':0,'record_kind':'legacy_settled'},
              where:'id=?',whereArgs:[existing['id']]);
          }
        }
      }
      await tx.insert('app_settings',{
        'key':'legacy_member_loan_model_v1',
        'value':DateTime.now().toIso8601String(),
      },conflictAlgorithm:ConflictAlgorithm.replace);
    });
  }

  Future<void> _normalizeImportedMemberLoanAmounts(Database db,int fundId) async {
    const markerKey='legacy_member_loan_amount_units_v1';
    final marker=await db.query('app_settings',where:'key=?',whereArgs:[markerKey],limit:1);
    if(marker.isNotEmpty)return;
    final batches=await db.query('import_batches',where:'source_key=?',whereArgs:[_sourceKey],limit:1);
    if(batches.isEmpty)return;
    final sourceRows=await db.query('imported_source_rows',where:'batch_id=? AND row_number=0',whereArgs:[batches.first['id']]);
    await db.transaction((tx) async {
      for(final sourceRow in sourceRows){
        final decoded=jsonDecode(sourceRow['cells_json'] as String);
        if(decoded is! Map || decoded['loanSchedules'] is! List || decoded['name']==null)continue;
        final payload=Map<String,dynamic>.from(decoded);
        final sheet=(payload['sheet']??sourceRow['sheet_name']).toString();
        final displayName=payload['name'].toString().trim();
        final cleanName=displayName.replaceAll(RegExp(r'\s*\(\s*\d+\s*سهم\s*\)'), '').trim();
        var members=await tx.query('members',where:'fund_id=? AND note=?',whereArgs:[fundId,'انتقال از برگه «$sheet» در فایل اکسل صندوق'],limit:1);
        if(members.isEmpty)members=await tx.query('members',where:'fund_id=? AND name=?',whereArgs:[fundId,cleanName],limit:1);
        if(members.isEmpty)continue;
        final memberId=(members.first['id'] as num).toInt();
        final rows=await tx.query('legacy_loan_records',where:"fund_id=? AND member_id=? AND source_sheet=? AND record_kind='legacy'",whereArgs:[fundId,memberId,sheet]);
        final bySourceRow=<int,Map<String,Object?>>{for(final row in rows)(row['source_row'] as num).toInt():row};
        final oldLoans=payload['oldLoans'] as List;
        final matched=<int>{};
        final schedules=payload['loanSchedules'] as List;
        for(var i=0;i<schedules.length;i++){
          final raw=schedules[i];if(raw is! Map)continue;
          final schedule=Map<String,dynamic>.from(raw);
          final principal=_number(schedule['principal']);
          final remaining=_number(schedule['remaining']);
          int? match;
          for(var j=0;j<oldLoans.length;j++){
            if(matched.contains(j)||oldLoans[j] is! Map)continue;
            final old=oldLoans[j] as Map;
            if(_number(old['principal'])==principal&&_number(old['remaining'])==remaining){match=j;matched.add(j);break;}
          }
          final oldRow=match==null?null:oldLoans[match] as Map;
          final sourceRow=(schedule['startRow'] as num?)?.toInt()??i+1;
          final mainRow=(oldRow?['row'] as num?)?.toInt();
          final record=bySourceRow[sourceRow]??(mainRow==null?null:bySourceRow[mainRow]);
          if(record==null||principal==null||principal<=0)continue;
          final id=(record['id'] as num).toInt();
          final correctPrincipal=principal*_multiplier;
          final storedPrincipal=(record['principal'] as num?)?.toInt();
          final changes=<String,Object?>{};
          if(storedPrincipal!=null&&storedPrincipal>correctPrincipal*100){
            changes['principal']=correctPrincipal;
          }
          if(remaining!=null&&remaining>0){
            final correctRemaining=remaining*_multiplier;
            final storedRemaining=(record['remaining'] as num?)?.toInt();
            if(storedRemaining!=null&&storedRemaining>correctRemaining*100){
              final paymentRows=await tx.query('transactions',columns:['amount'],where:'fund_id=? AND member_id=? AND period LIKE ?',whereArgs:[fundId,memberId,'member-legacy-loan:$id:payment:%']);
              final paid=paymentRows.fold<int>(0,(sum,row)=>sum+((row['amount'] as num?)?.toInt()??0));
              changes['remaining']=(correctRemaining-paid).clamp(0,correctPrincipal);
            }
          }
          if(changes.isNotEmpty)await tx.update('legacy_loan_records',changes,where:'id=?',whereArgs:[id]);
        }
      }
      await tx.insert('app_settings',{'key':markerKey,'value':DateTime.now().toIso8601String()},conflictAlgorithm:ConflictAlgorithm.replace);
    });
  }

  Future<void> _repairSettledHistoricalLoans(Database db,int fundId) async {
    await _repairSettledHistoricalLoansV5(db,fundId);
  }

  // نسخه سوم اصلاح سوابق وام قبلی:
  // مستقل از نشانگرهای نسخه‌های قدیمی اجرا می‌شود، گزارش قابل‌بررسی می‌سازد
  // و فقط پس از پردازش موفق تمام برگه‌های اعضا نشانگر تکمیل را ثبت می‌کند.
  Future<void> _repairSettledHistoricalLoansV5(Database db,int fundId) async {
    const markerKey='legacy_previous_loan_balance_rule_v5';
    const reportKey='legacy_previous_loan_balance_rule_v5_report';
    final marker=await db.query('app_settings',where:'key=?',whereArgs:[markerKey],limit:1);
    if(marker.isNotEmpty)return;

    final batches=await db.query('import_batches',
      where:'source_key=?',whereArgs:[_sourceKey],limit:1);
    if(batches.isEmpty)return;
    final sourceRows=await db.query('imported_source_rows',
      where:'batch_id=? AND row_number=0',whereArgs:[batches.first['id']]);

    var memberSheets=0;
    var processedSheets=0;
    var previousLoans=0;
    var inserted=0;
    var updated=0;
    var preservedManual=0;
    final failures=<String>[];

    await db.transaction((tx) async {
      final allMembers=await tx.query('members',where:'fund_id=?',whereArgs:[fundId]);
      String normalizeName(String value)=>value
        .replaceAll(RegExp(r'\s*\(\s*\d+\s*سهم\s*\)'), '')
        .replaceAll(' ','').replaceAll('‌','')
        .replaceAll('ك','ک').replaceAll('ي','ی').trim();

      for(final sourceRow in sourceRows){
        Map<String,dynamic>? payload;
        try{
          final decoded=jsonDecode(sourceRow['cells_json'] as String);
          if(decoded is! Map)continue;
          payload=Map<String,dynamic>.from(decoded);
        }catch(error){
          failures.add('${sourceRow['sheet_name']}: خواندن اطلاعات منبع ناموفق بود: $error');
          continue;
        }
        // ردیف‌های نذر، ضمانت و سایر منابع عضو نیستند.
        if(payload['name']==null)continue;
        memberSheets++;
        final sheet=(payload['sheet']??sourceRow['sheet_name']).toString();
        final displayName=payload['name'].toString().trim();
        final cleanName=normalizeName(displayName);
        if(payload['oldLoans'] is! List){
          failures.add('$sheet: فهرست وام‌های قبلی در داده منبع وجود ندارد.');
          continue;
        }

        try{
          var memberRows=await tx.query('members',where:'fund_id=? AND note=?',
            whereArgs:[fundId,'انتقال از برگه «$sheet» در فایل اکسل صندوق'],limit:1);
          if(memberRows.isEmpty){
            memberRows=allMembers.where((m)=>
              normalizeName((m['name']??'').toString())==cleanName).toList();
          }
          if(memberRows.isEmpty){
            failures.add('$sheet: عضو متناظر در پایگاه داده پیدا نشد.');
            continue;
          }
          final memberId=(memberRows.first['id'] as num).toInt();
          final existing=await tx.query('legacy_loan_records',
            where:'fund_id=? AND member_id=? AND source_sheet=?',
            whereArgs:[fundId,memberId,sheet]);
          final bySourceRow=<int,Map<String,Object?>>{
            for(final row in existing)
              if(row['source_row'] is num)(row['source_row'] as num).toInt():row
          };
          final usedIds=<int>{};
          final oldLoans=payload['oldLoans'] as List;
          final mainRows=<int>{};

          // وام‌های دارای جدول اقساط جداگانه، وام قبلی محسوب نمی‌شوند.
          for(final rawSchedule in (payload['loanSchedules'] as List? ?? const [])){
            if(rawSchedule is! Map)continue;
            final schedule=Map<String,dynamic>.from(rawSchedule);
            final schedulePrincipal=_number(schedule['principal']);
            final scheduleRemaining=_number(schedule['remaining']);
            for(var i=0;i<oldLoans.length;i++){
              if(mainRows.contains(i)||oldLoans[i] is! Map)continue;
              final old=oldLoans[i] as Map;
              final label=(old['label']??'').toString().trim();
              if(label.startsWith('اصلی')||label.startsWith('وام اصلی')){
                mainRows.add(i);
                break;
              }
              if(!_isPreviousLoan(label)&&label.isEmpty&&
                  _number(old['principal'])==schedulePrincipal&&
                  _number(old['remaining'])==scheduleRemaining){
                mainRows.add(i);
                break;
              }
            }
          }

          for(var i=0;i<oldLoans.length;i++){
            if(mainRows.contains(i)||oldLoans[i] is! Map)continue;
            final old=oldLoans[i] as Map;
            final label=(old['label']??'').toString().trim();
            final sourceRemaining=_number(old['remaining']);
            // علاوه بر عنوان «وام قبلی»، هر ردیف دفتر وامِ خارج از جدول اقساط
            // که مانده صفر/خالی دارد، سابقه تسویه‌شده محسوب می‌شود.
            if(!_isPreviousLoan(label)&&sourceRemaining!=null&&sourceRemaining>0)continue;
            if(!_isPreviousLoan(label)&&sourceRemaining==null&&
                _number(old['principal']??old['amount']??old['loan_amount']??old['value'])==null)continue;
            previousLoans++;

            final sourcePrincipal=_number(old['principal']??old['amount']??
              old['loan_amount']??old['value']);
            final sourceRow=(old['row'] as num?)?.toInt()??i+1;
            final sourceSettled=sourceRemaining==null||sourceRemaining<=0;

            Map<String,Object?>? current=bySourceRow[sourceRow];
            if(current!=null&&
                _normalizeLoanLabel(current['loan_label'])!=_normalizeLoanLabel(label)){
              current=null;
            }
            if(current==null){
              for(final candidate in existing){
                final candidateId=(candidate['id'] as num).toInt();
                if(usedIds.contains(candidateId))continue;
                if(_normalizeLoanLabel(candidate['loan_label'])==
                    _normalizeLoanLabel(label)){
                  current=candidate;
                  break;
                }
              }
            }

            if(current==null){
              // اگر اصل وام در اکسل خالی است ولی مانده مثبت دارد،
              // طبق دستور کاربر اصل وام برابر همان مانده ثبت می‌شود.
              final effectivePrincipal=(sourcePrincipal!=null&&sourcePrincipal>0)
                ?sourcePrincipal
                :(!sourceSettled?sourceRemaining:null);
              final id=await tx.insert('legacy_loan_records',{
                'fund_id':fundId,'member_id':memberId,'borrower_name':displayName,
                'guarantor_name':'','loan_label':label,
                'principal':effectivePrincipal==null?null:effectivePrincipal*_multiplier,
                'remaining':sourceSettled?0:sourceRemaining*_multiplier,
                'issued_at_raw':'','source_sheet':sheet,'source_row':sourceRow,
                'record_kind':sourceSettled?'legacy_settled':'legacy',
                'schedule_json':'[]',
              });
              bySourceRow[sourceRow]={'id':id,'source_row':sourceRow};
              inserted++;
              continue;
            }

            final id=(current['id'] as num).toInt();
            usedIds.add(id);
            final audit=await tx.query('audit_log',
              where:'entity=? AND entity_id=? AND action IN (?,?,?,?,?)',
              whereArgs:['legacy_loan',id,'settle',
                'transfer_to_settled_without_payment','update','payment',
                'installment_payment'],limit:1);
            final hasManualChanges=audit.isNotEmpty;
            final manualSettled=audit.any((row)=>
              row['action']=='settle'||
              row['action']=='transfer_to_settled_without_payment');
            final currentRemaining=(current['remaining'] as num?)?.toInt();
            final effectiveRemaining=sourceSettled
              ?0
              :(hasManualChanges&&currentRemaining!=null
                  ?currentRemaining
                  :sourceRemaining*_multiplier);
            // مانده صفر/خالی در منبع، حتی با وجود سابقه ویرایش یا پرداخت، یعنی وام قبلی تسویه شده است.
            final effectiveSettled=sourceSettled||manualSettled||effectiveRemaining<=0;

            final currentPrincipal=(current['principal'] as num?)?.toInt();
            int? effectivePrincipal=currentPrincipal;
            if(sourcePrincipal!=null&&sourcePrincipal>0){
              if(!hasManualChanges||currentPrincipal==null){
                effectivePrincipal=sourcePrincipal*_multiplier;
              }
            }else if(currentPrincipal==null&&!sourceSettled){
              // مورد هادی امیری: اصل خالی و مانده مثبت؛ اصل = مانده.
              effectivePrincipal=sourceRemaining*_multiplier;
            }
            if(hasManualChanges)preservedManual++;

            await tx.update('legacy_loan_records',{
              'loan_label':label,
              'principal':effectivePrincipal,
              'remaining':effectiveRemaining,
              'record_kind':effectiveSettled?'legacy_settled':'legacy',
              'source_row':sourceRow,
              // برنامه اقساط یا سوابق پرداخت کاربر را دست نمی‌زنیم.
            },where:'id=?',whereArgs:[id]);
            bySourceRow[sourceRow]={'id':id,'source_row':sourceRow};
            updated++;
          }
          processedSheets++;
        }catch(error){
          failures.add('$sheet: اصلاح ناموفق بود: $error');
        }
      }

      final report=<String,Object?>{
        'version':5,
        'fundId':fundId,
        'sourceMemberSheets':memberSheets,
        'processedMemberSheets':processedSheets,
        'previousLoansFound':previousLoans,
        'inserted':inserted,
        'updated':updated,
        'manualRecordsPreserved':preservedManual,
        'failedRows':failures,
        'completed':failures.isEmpty&&processedSheets==memberSheets,
        'finishedAt':DateTime.now().toIso8601String(),
      };
      await tx.insert('app_settings',{
        'key':reportKey,'value':jsonEncode(report),
      },conflictAlgorithm:ConflictAlgorithm.replace);

      // اگر حتی یک برگه عضو پردازش نشده باشد، در اجرای بعدی دوباره تلاش می‌کنیم.
      if(failures.isEmpty&&processedSheets==memberSheets&&memberSheets>0){
        await tx.insert('app_settings',{
          'key':markerKey,'value':DateTime.now().toIso8601String(),
        },conflictAlgorithm:ConflictAlgorithm.replace);
      }
    });
  }

  Future<void> _repairImportedMainLoanSchedules(Database db,int fundId) async {
    const markerKey='legacy_main_loan_schedules_v1';
    final marker=await db.query('app_settings',where:'key=?',whereArgs:[markerKey],limit:1);
    if(marker.isNotEmpty)return;
    final batches=await db.query('import_batches',where:'source_key=?',whereArgs:[_sourceKey],limit:1);
    if(batches.isEmpty)return;
    final sourceRows=await db.query('imported_source_rows',
      where:'batch_id=? AND row_number=0',whereArgs:[batches.first['id']]);
    await db.transaction((tx) async {
      for(final sourceRow in sourceRows){
        try{
          final decoded=jsonDecode(sourceRow['cells_json'] as String);
          if(decoded is! Map||decoded['loanSchedules'] is! List||
              decoded['oldLoans'] is! List||decoded['name']==null)continue;
          final payload=Map<String,dynamic>.from(decoded);
          final sheet=(payload['sheet']??sourceRow['sheet_name']).toString();
          final displayName=payload['name'].toString().trim();
          final cleanName=displayName.replaceAll(RegExp(r'\s*\(\s*\d+\s*سهم\s*\)'), '').trim();
          var members=await tx.query('members',where:'fund_id=? AND note=?',
            whereArgs:[fundId,'انتقال از برگه «$sheet» در فایل اکسل صندوق'],limit:1);
          if(members.isEmpty)members=await tx.query('members',
            where:'fund_id=? AND name=?',whereArgs:[fundId,cleanName],limit:1);
          if(members.isEmpty)continue;
          final memberId=(members.first['id'] as num).toInt();
          final existing=await tx.query('legacy_loan_records',
            where:"fund_id=? AND member_id=? AND source_sheet=? AND record_kind='legacy'",
            whereArgs:[fundId,memberId,sheet]);
          final bySourceRow=<int,Map<String,Object?>>{
            for(final row in existing)
              if(row['source_row'] is num)(row['source_row'] as num).toInt():row
          };
          final oldLoans=payload['oldLoans'] as List;
          final schedules=payload['loanSchedules'] as List;
          final usedOldRows=<int>{};
          int labelNumber(Map row){
            final normalized=_digits((row['label']??'').toString());
            final match=RegExp(r'([0-9]+)').firstMatch(normalized);
            return int.tryParse(match?.group(1)??'')??0;
          }
          for(var scheduleIndex=0;scheduleIndex<schedules.length;scheduleIndex++){
            final raw=schedules[scheduleIndex];
            if(raw is! Map)continue;
            final schedule=Map<String,dynamic>.from(raw);
            final principal=_number(schedule['principal']);
            final remaining=_number(schedule['remaining']);
            if(principal==null||principal<=0)continue;
            final scheduleRow=(schedule['startRow'] as num?)?.toInt()??scheduleIndex+1;
            Map? mainRow;
            for(var i=0;i<oldLoans.length;i++){
              if(usedOldRows.contains(i)||oldLoans[i] is! Map)continue;
              final candidate=oldLoans[i] as Map;
              final label=(candidate['label']??'').toString();
              if((label.startsWith('وام اصلی')||label.startsWith('اصلی'))&&
                  labelNumber(candidate)==scheduleIndex+1){
                mainRow=candidate;usedOldRows.add(i);break;
              }
            }
            if(mainRow==null){
              final explicit=<Map>[];
              for(var i=0;i<oldLoans.length;i++){
                if(usedOldRows.contains(i)||oldLoans[i] is! Map)continue;
                final candidate=oldLoans[i] as Map;
                final label=(candidate['label']??'').toString();
                if(label.startsWith('وام اصلی')||label.startsWith('اصلی'))explicit.add(candidate);
              }
              if(scheduleIndex<explicit.length){
                mainRow=explicit[scheduleIndex];
                final found=oldLoans.indexOf(mainRow);
                if(found>=0)usedOldRows.add(found);
              }
            }
            if(mainRow==null){
              for(var i=0;i<oldLoans.length;i++){
                if(usedOldRows.contains(i)||oldLoans[i] is! Map)continue;
                final candidate=oldLoans[i] as Map;
                final label=(candidate['label']??'').toString();
                if(label.contains('قبلی')||label.startsWith('وام اصلی')||label.startsWith('اصلی'))continue;
                if(_number(candidate['principal'])==principal&&
                    _number(candidate['remaining'])==remaining){
                  mainRow=candidate;usedOldRows.add(i);break;
                }
              }
            }
            final label=(mainRow?['label']??'وام اصلی ${scheduleIndex+1}').toString();
            Map<String,Object?>? record=bySourceRow[scheduleRow];
            if(record!=null&&((record['loan_label']??'').toString().contains('قبلی')))record=null;
            final mainRowNumber=(mainRow?['row'] as num?)?.toInt();
            if(record==null&&mainRowNumber!=null){
              final candidate=bySourceRow[mainRowNumber];
              if(candidate!=null&&!((candidate['loan_label']??'').toString().contains('قبلی')))record=candidate;
            }
            if(record==null){
              for(final candidate in existing){
                if((candidate['loan_label']??'').toString()==label){record=candidate;break;}
              }
            }
            final sourceInstallments=(schedule['installments'] as List? ?? const [])
                .whereType<Map>()
                .map((item)=>Map<String,dynamic>.from(item)).toList();
            if(sourceInstallments.isEmpty)continue;
            final recordSchedule=record==null?'[]':((record['schedule_json'] as String?)??'[]');
            try{
              final oldDecoded=jsonDecode(recordSchedule);
              if(oldDecoded is List){
                final oldItems=oldDecoded.whereType<Map>().toList();
                for(final sourceItem in sourceInstallments){
                  final sourceDue=_dateText(sourceItem['due']??sourceItem['due_date']);
                  for(final oldItem in oldItems){
                    final oldDue=_dateText(oldItem['due']??oldItem['due_date']);
                    if(sourceDue.isEmpty||sourceDue!=oldDue)continue;
                    final oldPaid=(oldItem['paid_amount'] as num?)?.toInt()??0;
                    final oldPaidDate=oldItem['paid'];
                    if(oldPaid>0)sourceItem['paid_amount']=oldPaid;
                    if(oldPaidDate!=null&&oldPaidDate.toString().trim().isNotEmpty){
                      sourceItem['paid']=oldPaidDate;
                    }
                    break;
                  }
                }
              }
            }catch(_){}
            final encoded=jsonEncode(sourceInstallments);
            final issueDate=_dateText(schedule['date']);
            if(record==null){
              final id=await tx.insert('legacy_loan_records',{
                'fund_id':fundId,'member_id':memberId,'borrower_name':cleanName,
                'guarantor_name':'','loan_label':label,
                'principal':principal*_multiplier,
                'remaining':(remaining??principal)*_multiplier,
                'issued_at_raw':issueDate,'source_sheet':sheet,
                'source_row':scheduleRow,'record_kind':'legacy','schedule_json':encoded,
              });
              bySourceRow[scheduleRow]={'id':id,'source_row':scheduleRow,
                'loan_label':label,'principal':principal*_multiplier,
                'remaining':(remaining??principal)*_multiplier,'schedule_json':encoded};
            }else{
              final changes=<String,Object?>{
                'loan_label':label,'issued_at_raw':issueDate,
                'source_row':scheduleRow,'record_kind':'legacy',
                'schedule_json':encoded,
              };
              final storedPrincipal=(record['principal'] as num?)?.toInt();
              final storedRemaining=(record['remaining'] as num?)?.toInt();
              if(storedPrincipal==null||storedPrincipal<=0)changes['principal']=principal*_multiplier;
              if(storedRemaining==null)changes['remaining']=(remaining??principal)*_multiplier;
              await tx.update('legacy_loan_records',changes,
                where:'id=?',whereArgs:[record['id']]);
            }
          }
        }catch(_){}
      }
      await tx.insert('app_settings',{'key':markerKey,'value':DateTime.now().toIso8601String()},
        conflictAlgorithm:ConflictAlgorithm.replace);
    });
    await _syncExcelHusseinzadehBalances(db);
  }


  // تطبیق یک‌باره مانده وام‌های صندوق حسین‌زاده با فایل اکسل جدید
  // (صندوق امام حسن مجتبی، نسخه 2026-12-18). ارقام اکسل هزار تومان هستند.
  // این اصلاح فقط مانده دفتر وام را تغییر می‌دهد؛ اصل وام، اقساط و حساب بانکی دست‌نخورده می‌مانند.
  Future<void> _syncExcelHusseinzadehBalances(Database db) async {
    const markerKey = 'excel_husseinzadeh_balance_sync_20261218';
    final marker = await db.query('app_settings', where:'key=?', whereArgs:[markerKey], limit:1);
    if (marker.isNotEmpty) return;
    final summaryRows = await db.query('app_settings', where:'key=?', whereArgs:['legacy_import_summary'], limit:1);
    if (summaryRows.isEmpty) return;
    final summary = jsonDecode(summaryRows.first['value'] as String) as Map<String,dynamic>;
    final fundId = (summary['fundId'] as num).toInt();
    const balances = <int,int>{
      1:1500000, 2:0, 3:4000000, 4:0, 5:3000000,
      6:3500000, 7:0, 8:5000000, 9:0, 10:0,
    };
    await db.transaction((tx) async {
      for (final entry in balances.entries) {
        final n = entry.key;
        final rows = await tx.query('legacy_loan_records',
          where:"fund_id=? AND (source_sheet LIKE ? OR loan_label LIKE ?) AND source_sheet LIKE '%حسین زاده%'",
          whereArgs:[fundId,'%شماره $n حسین زاده%','%شماره $n حسین زاده%']);
        for (final loan in rows) {
          await tx.update('legacy_loan_records', {'remaining':entry.value,'record_kind':'husseinzadeh'},
            where:'id=?',whereArgs:[loan['id']]);
        }
      }
      await tx.insert('app_settings', {'key':markerKey,'value':'Excel 2026-12-18 • 17,000,000 toman'},
        conflictAlgorithm:ConflictAlgorithm.replace);
      await tx.insert('audit_log', {'entity':'legacy_loan','entity_id':0,'action':'excel_balance_sync_husseinzadeh_20261218',
        'details':'Excel total 17,000,000 toman; corrected 10 Husseinzadeh loan sheets; bank/account balances unchanged.',
        'created_at':DateTime.now().toIso8601String()});
    });
  }

  Future<void> _repairExistingImport(Database db) async {
    final summaryRows=await db.query('app_settings',where:'key=?',whereArgs:['legacy_import_summary'],limit:1);
    if (summaryRows.isEmpty) return;
    final summary=jsonDecode(summaryRows.first['value'] as String) as Map<String,dynamic>;
    final fundId=(summary['fundId'] as num).toInt();
    final loanModelMarker=await db.query('app_settings',where:'key=?',whereArgs:['legacy_member_loan_model_v1'],limit:1);
    if (loanModelMarker.isEmpty) await _repairImportedMemberLoans(db,fundId);
    await _normalizeImportedMemberLoanAmounts(db,fundId);
    final marker=await db.query('app_settings',where:'key=?',whereArgs:['legacy_import_repair_v6'],limit:1);
    if (marker.isNotEmpty) {
      await _repairSettledHistoricalLoans(db,fundId);
      await _repairImportedMainLoanSchedules(db,fundId);
      await _repairMainLoanBalancesFromSource(db,fundId);
      return;
    }
    await db.transaction((tx) async {
      await tx.update('legacy_loan_records',{'record_kind':'husseinzadeh'},where:"fund_id=? AND source_sheet LIKE '%حسین زاده%'",whereArgs:[fundId]);
      await tx.update('legacy_loan_records',{'record_kind':'legacy'},where:"fund_id=? AND source_sheet LIKE 'شماره%' AND source_sheet NOT LIKE '%حسین زاده%'",whereArgs:[fundId]);
      // شماره‌های غیرعضو صندوق اصلی در فهرست مستقل وام‌های غیرعضو مدیریت می‌شوند.
      await tx.update('legacy_loan_records',{'member_id':null},where:"fund_id=? AND record_kind='legacy' AND source_sheet LIKE 'شماره%' AND auxiliary_fund_id IS NULL",whereArgs:[fundId]);
      var auxiliaryRows=await tx.query('auxiliary_funds',
        where:'fund_id=? AND (name=? OR name=?)',
        whereArgs:[fundId,'صندوق حسین‌زاده','صندوق حسین زاده'],
        orderBy:'id',limit:1);
      late final int auxiliaryFundId;
      if(auxiliaryRows.isEmpty){
        auxiliaryFundId=await tx.insert('auxiliary_funds',{
          'fund_id':fundId,'name':'صندوق حسین‌زاده','opening_balance':0,
          'active':1,'created_at':DateTime.now().toIso8601String(),
        });
      }else{
        auxiliaryFundId=(auxiliaryRows.first['id'] as num).toInt();
        await tx.update('auxiliary_funds',{'opening_balance':0,'active':1},
          where:'id=?',whereArgs:[auxiliaryFundId]);
      }
      await tx.update('legacy_loan_records',{'auxiliary_fund_id':auxiliaryFundId},
        where:"fund_id=? AND source_sheet LIKE '%حسین زاده%'",whereArgs:[fundId]);
      await tx.update('transactions',{'type':'misc_donation','member_id':null},where:"fund_id=? AND (type='donation' OR member_id IN (SELECT id FROM members WHERE code='XL-NAZR'))",whereArgs:[fundId]);
      await tx.update('transactions',{
        'period':'nazr-opening',
        'note':'نذر حضرت مهدی (عج)؛ اهداکننده: علی‌پور؛ تاریخ اصلی: قبلا (تاریخ دقیق نامشخص)',
      },where:"fund_id=? AND type='misc_donation' AND note LIKE '%مانده قبلی نذر%'",
        whereArgs:[fundId]);
      await tx.delete('members',where:"fund_id=? AND code='XL-NAZR'",whereArgs:[fundId]);
      await tx.delete('member_groups',where:"fund_id=? AND name='نذر و امور خیر' AND id NOT IN (SELECT DISTINCT group_id FROM members WHERE group_id IS NOT NULL)",whereArgs:[fundId]);
      await tx.insert('app_settings',{'key':'legacy_hz_capital_$fundId','value':'57500000'},conflictAlgorithm:ConflictAlgorithm.replace);
      final controls=await tx.query('fund_control_settings',where:'fund_id=?',whereArgs:[fundId],limit:1);
      await tx.insert('app_settings',{'key':'legacy_total_loans_issued_$fundId','value':_excelLifetimeLoanTotal.toString()},conflictAlgorithm:ConflictAlgorithm.replace);
      if (controls.isEmpty) {
        await tx.insert('fund_control_settings',{'fund_id':fundId,'bank_balance':33215000,'unclaimed_adjustment':-205000,'personal_capital':0},conflictAlgorithm:ConflictAlgorithm.ignore);
      } else {
        final recordedBank=(controls.first['bank_balance'] as num).toInt();
        final recordedPersonalCapital=(controls.first['personal_capital'] as num).toInt();
        final controlChanges=<String,Object?>{};
        if(recordedBank==0 || recordedBank==4715000) controlChanges['bank_balance']=33215000;
        if(recordedPersonalCapital==57500000) controlChanges['personal_capital']=0;
        if(controlChanges.isNotEmpty){
          await tx.update('fund_control_settings',controlChanges,
            where:'fund_id=?',whereArgs:[fundId]);
        }
      }
      final defaultAccounts=await tx.query('fund_accounts',
        where:'fund_id=? AND is_default=1',whereArgs:[fundId],limit:1);
      if(defaultAccounts.isNotEmpty){
        final opening=(defaultAccounts.first['opening_balance'] as num).toInt();
        if(opening==0 || opening==4715000){
          await tx.update('fund_accounts',{'opening_balance':33215000},
            where:'id=?',whereArgs:[defaultAccounts.first['id']]);
        }
      }
      final legacyRows=await tx.query('legacy_loan_records',where:'fund_id=?',whereArgs:[fundId]);
      for(final loan in legacyRows){
        final raw=(loan['issued_at_raw'] as String?)??'';
        final normalized=_dateText(raw);
        if(normalized!=raw){await tx.update('legacy_loan_records',{'issued_at_raw':normalized},where:'id=?',whereArgs:[loan['id']]);}
      }
      final rows=await tx.query('transactions',where:'fund_id=?',whereArgs:[fundId]);
      for (final row in rows) {
        final note=(row['note'] as String?)??'';
        final match=RegExp(r'(?:تاریخ درج‌شده|تاریخ اصلی):\s*([^؛]+)').firstMatch(note);
        if (match==null) continue;
        final parsed=_date(match.group(1)!.trim());
        if (parsed==null) continue;
        await tx.update('transactions',{'date':parsed.value.toIso8601String()},where:'id=?',whereArgs:[row['id']]);
      }
      final batches=await tx.query('import_batches',where:'source_key=?',whereArgs:[_sourceKey],limit:1);
      if (batches.isNotEmpty) {
        final sourceRows=await tx.query('imported_source_rows',where:'batch_id=?',whereArgs:[batches.first['id']]);
        for (final sourceRow in sourceRows) {
          final payload=jsonDecode(sourceRow['cells_json'] as String);
          if (payload is! Map || payload['loanSchedules'] is! List) continue;
          final sheet=sourceRow['sheet_name'] as String;
          for (final rawSchedule in payload['loanSchedules'] as List) {
            if (rawSchedule is! Map || rawSchedule['installments'] is! List) continue;
            for (final rawInstallment in rawSchedule['installments'] as List) {
              if (rawInstallment is! Map || rawInstallment['paid']==null) continue;
              final parsed=_date(rawInstallment['paid']);
              if (parsed==null) continue;
              final rowNumber=rawInstallment['row'];
              await tx.update('transactions',{'date':parsed.value.toIso8601String()},
                where:"fund_id=? AND type='loan_payment' AND note LIKE ? AND note LIKE ?",
                whereArgs:[fundId,'%وام برگه $sheet%','%ردیف $rowNumber%']);
            }
          }
        }
      }
      final defaultAccount=await tx.query('fund_accounts',where:'fund_id=? AND is_default=1',whereArgs:[fundId],limit:1);
      if(defaultAccount.isNotEmpty){
        final opening=(defaultAccount.first['opening_balance'] as num).toInt();
        if(opening==0 || opening==4715000){
          await tx.update('fund_accounts',{'opening_balance':33215000},where:'id=?',whereArgs:[defaultAccount.first['id']]);
        }
        final oldAuxRows=await tx.query('auxiliary_fund_transactions',where:'fund_id=?',whereArgs:[fundId]);
        for(final auxTx in oldAuxRows){
          final auxId=(auxTx['id'] as num).toInt();
          final existing=await tx.query('transactions',where:'fund_id=? AND period=?',whereArgs:[fundId,'aux-migration:$auxId'],limit:1);
          if(existing.isNotEmpty)continue;
          final oldType=auxTx['type'] as String;
          final mapped={'income':'adjustment_in','expense':'adjustment_out','loan_given':'loan_given','loan_payment':'loan_payment'}[oldType];
          if(mapped==null)continue;
          await tx.insert('transactions',{
            'fund_id':fundId,'member_id':null,'type':mapped,'amount':auxTx['amount'],
            'date':auxTx['date'],'period':'aux-migration:$auxId','method':'نقدی',
            'note':'انتقال سابقه وام/گردش متفرقه به حساب یکپارچه: ${auxTx['note']??''}',
            'account_id':defaultAccount.first['id'],'created_at':DateTime.now().toIso8601String(),
          });
        }
      }
      await tx.insert('app_settings',{'key':'legacy_import_repair_v6','value':DateTime.now().toIso8601String()},conflictAlgorithm:ConflictAlgorithm.replace);
    });
    // بعد از اصلاحات قدیمی نوع رکوردها را تثبیت می‌کنیم تا وام‌های تسویه‌شده دوباره فعال نشوند.
    await _repairSettledHistoricalLoans(db,fundId);
    await _repairImportedMainLoanSchedules(db,fundId);
    await _repairMainLoanBalancesFromSource(db,fundId);
  }

  // بازسازی مانده وام‌های اصلی فعال از منبع اکسل، بدون ساخت تراکنش یا تغییر حساب بانکی.
  // این مهاجرت یک‌باره است و اقساط پرداخت‌شده داخل برنامه را از مانده منبع کم می‌کند.
  Future<void> _repairMainLoanBalancesFromSource(Database db,int fundId) async {
    const markerKey='legacy_main_loan_balances_source_v1';
    final marker=await db.query('app_settings',where:'key=?',whereArgs:[markerKey],limit:1);
    if(marker.isNotEmpty)return;
    final batches=await db.query('import_batches',where:'source_key=?',whereArgs:[_sourceKey],limit:1);
    if(batches.isEmpty)return;
    final sourceRows=await db.query('imported_source_rows',where:'batch_id=? AND row_number=0',whereArgs:[batches.first['id']]);
    var processed=0,restored=0,updated=0;
    final issues=<String>[];
    await db.transaction((tx) async {
      for(final sourceRow in sourceRows){
        try{
          final decoded=jsonDecode(sourceRow['cells_json'] as String);
          if(decoded is! Map||decoded['loanSchedules'] is! List||decoded['name']==null)continue;
          final payload=Map<String,dynamic>.from(decoded);
          final sheet=(payload['sheet']??sourceRow['sheet_name']).toString();
          final displayName=payload['name'].toString().trim();
          final cleanName=displayName.replaceAll(RegExp(r'\\s*\\(\\s*\\d+\\s*سهم\\s*\\)'), '').trim();
          var members=await tx.query('members',where:'fund_id=? AND note=?',whereArgs:[fundId,'انتقال از برگه «$sheet» در فایل اکسل صندوق'],limit:1);
          if(members.isEmpty)members=await tx.query('members',where:'fund_id=? AND name=?',whereArgs:[fundId,cleanName],limit:1);
          if(members.isEmpty){issues.add('$sheet: عضو پیدا نشد');continue;}
          final memberId=(members.first['id'] as num).toInt();
          final existing=await tx.query('legacy_loan_records',where:'fund_id=? AND member_id=? AND source_sheet=?',whereArgs:[fundId,memberId,sheet]);
          final byRow=<int,Map<String,Object?>>{for(final row in existing)if(row['source_row'] is num)(row['source_row'] as num).toInt():row};
          final oldLoans=payload['oldLoans'] as List? ?? const [];
          final schedules=payload['loanSchedules'] as List;
          final usedOld=<int>{};
          for(var i=0;i<schedules.length;i++){
            if(schedules[i] is! Map)continue;
            final schedule=Map<String,dynamic>.from(schedules[i] as Map);
            final principal=_number(schedule['principal']);
            final sourceRemaining=_number(schedule['remaining']);
            if(principal==null||principal<=0||sourceRemaining==null)continue;
            int? oldIndex;
            for(var j=0;j<oldLoans.length;j++){
              if(usedOld.contains(j)||oldLoans[j] is! Map)continue;
              final old=oldLoans[j] as Map;
              final label=(old['label']??'').toString();
              if(label.contains('قبلی'))continue;
              if(label.startsWith('وام اصلی')||label.startsWith('اصلی')||
                  (_number(old['principal'])==principal&&_number(old['remaining'])==sourceRemaining)){
                oldIndex=j;usedOld.add(j);break;
              }
            }
            final oldRow=oldIndex==null?null:oldLoans[oldIndex] as Map;
            final label=(oldRow?['label']??(schedules.length==1?'وام اصلی':'وام اصلی ${i+1}')).toString();
            final sourceRow=(schedule['startRow'] as num?)?.toInt()??i+1;
            Map<String,Object?>? record=byRow[sourceRow];
            if(record==null&&oldRow?['row'] is num)record=byRow[(oldRow!['row'] as num).toInt()];
            if(record==null){
              for(final candidate in existing){if((candidate['loan_label']??'').toString()==label){record=candidate;break;}}
            }
            final sourceInstallments=(schedule['installments'] as List? ?? const []).whereType<Map>().map((x)=>Map<String,dynamic>.from(x)).toList();
            final priorSchedule=record==null?'[]':((record['schedule_json'] as String?)??'[]');
            try{
              final prior=jsonDecode(priorSchedule);
              if(prior is List){
                for(final sourceItem in sourceInstallments){
                  final due=_dateText(sourceItem['due']??sourceItem['due_date']);
                  for(final oldItem in prior.whereType<Map>()){
                    if(due.isEmpty||_dateText(oldItem['due']??oldItem['due_date'])!=due)continue;
                    final paid=(oldItem['paid_amount'] as num?)?.toInt()??0;
                    if(paid>0)sourceItem['paid_amount']=paid;
                    if(oldItem['paid']!=null&&oldItem['paid'].toString().trim().isNotEmpty)sourceItem['paid']=oldItem['paid'];
                    break;
                  }
                }
              }
            }catch(_){}
            final id=record==null?null:(record['id'] as num).toInt();
            final appPayments=id==null?0:(await tx.query('transactions',columns:['amount'],where:'fund_id=? AND member_id=? AND period LIKE ?',whereArgs:[fundId,memberId,'member-legacy-loan:$id:payment:%'])).fold<int>(0,(sum,row)=>sum+((row['amount'] as num?)?.toInt()??0));
            final correctRemaining=(sourceRemaining*_multiplier-appPayments).clamp(0,principal*_multiplier);
            final values=<String,Object?>{'loan_label':label,'principal':principal*_multiplier,'remaining':correctRemaining,'issued_at_raw':_dateText(schedule['date']),'source_sheet':sheet,'source_row':sourceRow,'record_kind':correctRemaining==0?'legacy_settled':'legacy','schedule_json':jsonEncode(sourceInstallments)};
            if(record==null){
              final newId=await tx.insert('legacy_loan_records',{'fund_id':fundId,'member_id':memberId,'borrower_name':cleanName,'guarantor_name':'',...values});
              byRow[sourceRow]={'id':newId,...values};restored++;
            }else{
              await tx.update('legacy_loan_records',values,where:'id=?',whereArgs:[record['id']]);
              byRow[sourceRow]={'id':record['id'],...values};updated++;
            }
          }
          processed++;
        }catch(error){issues.add('${sourceRow['sheet_name']}: $error');}
      }
      final report={'fundId':fundId,'sourceSheets':sourceRows.length,'processedSheets':processed,'restoredActiveSchedules':restored,'updatedSchedules':updated,'issues':issues,'completed':issues.isEmpty,'at':DateTime.now().toIso8601String()};
      await tx.insert('app_settings',{'key':'legacy_main_loan_balances_source_v1_report','value':jsonEncode(report)},conflictAlgorithm:ConflictAlgorithm.replace);
      if(issues.isEmpty&&processed>0)await tx.insert('app_settings',{'key':markerKey,'value':DateTime.now().toIso8601String()},conflictAlgorithm:ConflictAlgorithm.replace);
    });
  }

  Map<String,dynamic> _expand(Map<String,dynamic> mini) {
    final groups=(mini['groups'] as List).map((g)=>{'name':g[0],'memberCount':g[1]}).toList();
    final members=(mini['members'] as List).map((m) {
      final summary=m[3] as List;
      final shareRows=(m[4] as List).asMap().entries.map((e)=>{'row':e.value.length>2?e.value[2]:e.key+3,'date':e.value[0],'amount':e.value[1]}).toList();
      final savingRows=(m[5] as List).asMap().entries.map((e)=>{'row':e.key+1,'date':e.value[0],'amount':e.value[1]}).toList();
      final oldLoans=(m[6] as List).asMap().entries.map((e)=>{'row':e.value.length>4?e.value[4]:e.key+5,'label':e.value[0],'principal':e.value[1],'remaining':e.value[2],'kind':e.value[3]}).toList();
      final schedules=(m[7] as List).map((s) {
        final installments=(s[3] as List).asMap().entries.map((e)=>{'row':e.value.length>3?e.value[3]:e.key+19,'label':e.value.length>4?e.value[4]:'قسط ${e.key+1}','amount':e.value[0],'due':e.value[1],'paid':e.value[2]}).toList();
        return {'startRow':s.length>4?s[4]:16,'date':s[0],'principal':s[1],'remaining':s[2],'installments':installments};
      }).toList();
      return {
        'name':m[0],'sheet':m[1],'group':m[2],
        'summary':{'share':{'cached':summary[0]},'saving':{'cached':summary[1]},'grant':{'cached':summary[2]},'debt':{'cached':summary[3]},'loanTotal':{'cached':summary.length>4?summary[4]:null}},
        'shareRows':shareRows,'savingRows':savingRows,'oldLoans':oldLoans,'loanSchedules':schedules,
      };
    }).toList();
    final guarantees=(mini['guarantees'] as List).map((g)=> {
      'sheet':g[0],'borrower':g[1],'guarantor':g[2],'date':g[3],
      'principal':g[4],'remaining':g[5],'schedule':g[6],
    }).toList();
    final donations=(mini['donations'] as List).asMap().entries.map((e)=> {
      'row':e.key+1,'date':e.value[0],'amount':e.value[1],'donor':e.value[2],
    }).toList();
    final grantRows=(mini['grantHistory'] as List).asMap().entries.map((e)=> {
      'row':e.value.length>2?e.value[2]:e.key+1,'date':e.value[0],'amount':e.value[1],
    }).toList();
    return {
      'source':mini['source'],'sha256':mini['sha'],'moneyMultiplier':mini['mult'],
      'groups':groups,'members':members,'guarantees':guarantees,
      'donations':donations,'donationTotal':mini['donationTotal'],
      'grantHistory':{'sheet':'بلاعوض های استادحسینی','member':'محمد استادحسینی','rows':grantRows},
    };
  }

  int _groupColor(int index) {
    const colors=[0xFF147D72,0xFF3569A8,0xFF8A5AA6,0xFFB7791F,0xFF477A54];
    return colors[index%colors.length];
  }
}

class _ParsedDate {
  final DateTime value;
  final bool inferred;
  const _ParsedDate(this.value,this.inferred);
}