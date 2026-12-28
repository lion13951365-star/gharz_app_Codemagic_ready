import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';
import '../utils/formatters.dart';
class AppDatabase { AppDatabase._(); static final instance=AppDatabase._(); Database? _db; Completer<void>? _databaseMaintenance; Future<Database> get database async { final pending=_databaseMaintenance; if(pending!=null)await pending.future; if(_db!=null)return _db!; final root=await getDatabasesPath(); final mainPath=p.join(root,'sandogh_yar.db'); final draftPath=p.join(root,'sandogh_yar.draft.db'); final mainDb=await _openDatabaseAt(mainPath); await mainDb.close(); final draftFile=File(draftPath); if(await draftFile.exists())await draftFile.delete(); await File(mainPath).copy(draftPath); _db=await _openDatabaseAt(draftPath); return _db!; }
Future<Database> _openDatabaseAt(String path) async => openDatabase(path,version:39,onConfigure:(d)async{await d.execute('PRAGMA foreign_keys=ON');},onOpen:(d)async{await _installGlobalHistoryTriggers(d);},onUpgrade:(d,oldVersion,newVersion)async{if(oldVersion<38){await d.execute('CREATE TABLE IF NOT EXISTS operation_history(id INTEGER PRIMARY KEY AUTOINCREMENT,fund_id INTEGER NOT NULL,operation_key TEXT NOT NULL,description TEXT NOT NULL,undo_payload TEXT NOT NULL,redo_payload TEXT NOT NULL,created_at TEXT NOT NULL,undone INTEGER NOT NULL DEFAULT 0)');await d.execute('CREATE INDEX IF NOT EXISTS idx_operation_history_fund_state ON operation_history(fund_id,undone,id)');}if(oldVersion<39){await d.execute('CREATE INDEX IF NOT EXISTS idx_operation_history_operation_key ON operation_history(fund_id,operation_key,undone,id)');}if(oldVersion<2){await d.execute('CREATE INDEX IF NOT EXISTS idx_transactions_fund_member_date ON transactions(fund_id,member_id,date,id)');await d.execute('CREATE INDEX IF NOT EXISTS idx_transactions_fund_member_type_date ON transactions(fund_id,member_id,type,date)');}if(oldVersion<3){await d.execute('CREATE TABLE member_groups(id INTEGER PRIMARY KEY AUTOINCREMENT,fund_id INTEGER NOT NULL,name TEXT NOT NULL,color INTEGER NOT NULL DEFAULT 0xFF147D72,sort_order INTEGER NOT NULL DEFAULT 0,FOREIGN KEY(fund_id) REFERENCES funds(id) ON DELETE CASCADE)');await d.execute('ALTER TABLE members ADD COLUMN group_id INTEGER REFERENCES member_groups(id) ON DELETE SET NULL');}if(oldVersion<4){await d.execute('CREATE TABLE import_batches(id INTEGER PRIMARY KEY AUTOINCREMENT,source_key TEXT NOT NULL UNIQUE,source_name TEXT NOT NULL,imported_at TEXT NOT NULL,member_count INTEGER NOT NULL DEFAULT 0,source_row_count INTEGER NOT NULL DEFAULT 0)');await d.execute('CREATE TABLE imported_source_rows(id INTEGER PRIMARY KEY AUTOINCREMENT,batch_id INTEGER NOT NULL,sheet_name TEXT NOT NULL,row_number INTEGER NOT NULL,cells_json TEXT NOT NULL,FOREIGN KEY(batch_id) REFERENCES import_batches(id) ON DELETE CASCADE,UNIQUE(batch_id,sheet_name,row_number))');await d.execute('CREATE TABLE legacy_loan_records(id INTEGER PRIMARY KEY AUTOINCREMENT,fund_id INTEGER NOT NULL,member_id INTEGER,borrower_name TEXT NOT NULL,guarantor_name TEXT DEFAULT \'\',loan_label TEXT DEFAULT \'\',principal INTEGER,remaining INTEGER,issued_at_raw TEXT DEFAULT \'\',source_sheet TEXT NOT NULL,source_row INTEGER NOT NULL,record_kind TEXT NOT NULL DEFAULT \'legacy\',schedule_json TEXT DEFAULT \'[]\',auxiliary_fund_id INTEGER,FOREIGN KEY(fund_id) REFERENCES funds(id) ON DELETE CASCADE,FOREIGN KEY(member_id) REFERENCES members(id) ON DELETE SET NULL)');}if(oldVersion<5){await d.execute('CREATE TABLE fund_control_settings(fund_id INTEGER PRIMARY KEY,bank_balance INTEGER NOT NULL DEFAULT 0,unclaimed_adjustment INTEGER NOT NULL DEFAULT 0,personal_capital INTEGER NOT NULL DEFAULT 0,accepted_shortage INTEGER NOT NULL DEFAULT 0,FOREIGN KEY(fund_id) REFERENCES funds(id) ON DELETE CASCADE)');}if(oldVersion<6){await d.execute('CREATE INDEX IF NOT EXISTS idx_legacy_loans_fund_kind ON legacy_loan_records(fund_id,record_kind,source_sheet)');}if(oldVersion<7){await d.execute('CREATE TABLE fund_accounts(id INTEGER PRIMARY KEY AUTOINCREMENT,fund_id INTEGER NOT NULL,name TEXT NOT NULL,opening_balance INTEGER NOT NULL DEFAULT 0,current_balance INTEGER NOT NULL DEFAULT 0,is_default INTEGER NOT NULL DEFAULT 0,active INTEGER NOT NULL DEFAULT 1,created_at TEXT NOT NULL,FOREIGN KEY(fund_id) REFERENCES funds(id) ON DELETE CASCADE)');await d.execute("CREATE TABLE account_transfers(id INTEGER PRIMARY KEY AUTOINCREMENT,fund_id INTEGER NOT NULL,from_account_id INTEGER NOT NULL,to_account_id INTEGER NOT NULL,amount INTEGER NOT NULL CHECK(amount>0),date TEXT NOT NULL,note TEXT DEFAULT '',created_at TEXT NOT NULL,FOREIGN KEY(fund_id) REFERENCES funds(id) ON DELETE CASCADE,FOREIGN KEY(from_account_id) REFERENCES fund_accounts(id),FOREIGN KEY(to_account_id) REFERENCES fund_accounts(id))");await d.execute('ALTER TABLE transactions ADD COLUMN account_id INTEGER REFERENCES fund_accounts(id) ON DELETE SET NULL');final funds=await d.query('funds');for(final fund in funds){final id=fund['id'] as int;final controls=await d.query('fund_control_settings',where:'fund_id=?',whereArgs:[id],limit:1);final opening=controls.isEmpty?0:(controls.first['bank_balance'] as num).toInt();await d.insert('fund_accounts',{'fund_id':id,'name':'حساب پیش‌فرض','opening_balance':opening,'current_balance':opening,'is_default':1,'active':1,'created_at':DateTime.now().toIso8601String()});}}if(oldVersion<8){await d.execute('CREATE TABLE auxiliary_funds(id INTEGER PRIMARY KEY AUTOINCREMENT,fund_id INTEGER NOT NULL,name TEXT NOT NULL,opening_balance INTEGER NOT NULL DEFAULT 0,active INTEGER NOT NULL DEFAULT 1,created_at TEXT NOT NULL,FOREIGN KEY(fund_id) REFERENCES funds(id) ON DELETE CASCADE)');await d.execute('CREATE TABLE auxiliary_fund_transactions(id INTEGER PRIMARY KEY AUTOINCREMENT,fund_id INTEGER NOT NULL,auxiliary_fund_id INTEGER NOT NULL,type TEXT NOT NULL,amount INTEGER NOT NULL CHECK(amount>0),date TEXT NOT NULL,note TEXT DEFAULT \'\',created_at TEXT NOT NULL,legacy_loan_id INTEGER REFERENCES legacy_loan_records(id) ON DELETE SET NULL,account_id INTEGER REFERENCES fund_accounts(id) ON DELETE SET NULL,FOREIGN KEY(fund_id) REFERENCES funds(id) ON DELETE CASCADE,FOREIGN KEY(auxiliary_fund_id) REFERENCES auxiliary_funds(id) ON DELETE CASCADE)');final legacyColumns=await d.rawQuery('PRAGMA table_info(legacy_loan_records)');if(!legacyColumns.any((c)=>c['name']=='auxiliary_fund_id')){await d.execute('ALTER TABLE legacy_loan_records ADD COLUMN auxiliary_fund_id INTEGER REFERENCES auxiliary_funds(id) ON DELETE SET NULL');}final funds=await d.query('funds');for(final fund in funds){final id=fund['id'] as int;final settings=await d.query('fund_control_settings',where:'fund_id=?',whereArgs:[id],limit:1);final capital=settings.isEmpty?0:(settings.first['personal_capital'] as num).toInt();final legacy=await d.query('legacy_loan_records',where:'fund_id=? AND record_kind=?',whereArgs:[id,'husseinzadeh'],limit:1);if(capital>0||legacy.isNotEmpty){final aux=await d.insert('auxiliary_funds',{'fund_id':id,'name':'صندوق حسین‌زاده','opening_balance':capital,'active':1,'created_at':DateTime.now().toIso8601String()});await d.update('legacy_loan_records',{'auxiliary_fund_id':aux},where:'fund_id=? AND record_kind=?',whereArgs:[id,'husseinzadeh']);await d.update('fund_control_settings',{'personal_capital':0},where:'fund_id=?',whereArgs:[id]);}await d.update('transactions',{'type':'misc_donation','member_id':null},where:'fund_id=? AND type=?',whereArgs:[id,'donation']);await d.delete('members',where:'fund_id=? AND code=?',whereArgs:[id,'XL-NAZR']);await d.delete('member_groups',where:'fund_id=? AND name=? AND id NOT IN (SELECT DISTINCT group_id FROM members WHERE group_id IS NOT NULL)',whereArgs:[id,'نذر و امور خیر']);}}if(oldVersion<9){final columns=await d.rawQuery('PRAGMA table_info(legacy_loan_records)');if(!columns.any((c)=>c['name']=='auxiliary_fund_id')){await d.execute('ALTER TABLE legacy_loan_records ADD COLUMN auxiliary_fund_id INTEGER REFERENCES auxiliary_funds(id) ON DELETE SET NULL');}}if(oldVersion<10){final columns=await d.rawQuery('PRAGMA table_info(transactions)');if(!columns.any((c)=>c['name']=='loan_id')){await d.execute('ALTER TABLE transactions ADD COLUMN loan_id INTEGER REFERENCES loans(id) ON DELETE CASCADE');}await d.execute("UPDATE transactions SET loan_id=(SELECT l.id FROM loans l WHERE transactions.type='loan_given' AND transactions.note=('وام شماره '||l.id||' - '||COALESCE(l.note,'')) LIMIT 1) WHERE type='loan_given' AND loan_id IS NULL");await d.execute("UPDATE transactions SET loan_id=(SELECT l.id FROM loans l WHERE transactions.type='loan_payment' AND transactions.note=('پرداخت قسط وام شماره '||l.id) LIMIT 1) WHERE type='loan_payment' AND loan_id IS NULL");await d.execute('CREATE INDEX IF NOT EXISTS idx_transactions_loan_id ON transactions(loan_id)');}if(oldVersion<11){final columns=await d.rawQuery('PRAGMA table_info(funds)');if(!columns.any((c)=>c['name']=='share_effective_from')){await d.execute("ALTER TABLE funds ADD COLUMN share_effective_from TEXT NOT NULL DEFAULT ''");}}if(oldVersion<12){final auxColumns=await d.rawQuery('PRAGMA table_info(auxiliary_fund_transactions)');if(!auxColumns.any((c)=>c['name']=='legacy_loan_id')){await d.execute('ALTER TABLE auxiliary_fund_transactions ADD COLUMN legacy_loan_id INTEGER REFERENCES legacy_loan_records(id) ON DELETE SET NULL');}await d.execute('CREATE TABLE IF NOT EXISTS fund_share_rates(id INTEGER PRIMARY KEY AUTOINCREMENT,fund_id INTEGER NOT NULL,amount INTEGER NOT NULL CHECK(amount>=0),effective_from TEXT NOT NULL,created_at TEXT NOT NULL,FOREIGN KEY(fund_id) REFERENCES funds(id) ON DELETE CASCADE,UNIQUE(fund_id,effective_from))');final funds=await d.query('funds');for(final fund in funds){final amount=(fund['share_amount'] as num?)?.toInt()??0;final effective=(fund['share_effective_from'] as String?)??'';final start=(fund['start_date'] as String?)??DateTime.now().toIso8601String();await d.insert('fund_share_rates',{'fund_id':fund['id'],'amount':amount,'effective_from':effective.isEmpty?start:effective,'created_at':DateTime.now().toIso8601String()},conflictAlgorithm:ConflictAlgorithm.ignore);}}if(oldVersion<13){final columns=await d.rawQuery('PRAGMA table_info(transactions)');if(!columns.any((c)=>c['name']=='installment_id')){await d.execute('ALTER TABLE transactions ADD COLUMN installment_id INTEGER');}}if(oldVersion<14){final targets=await d.query('legacy_loan_records',where:"(TRIM(borrower_name)=? OR TRIM(loan_label)=? OR TRIM(loan_label)=?) AND principal=? AND record_kind IN ('legacy','miscellaneous','legacy_settled') AND auxiliary_fund_id IS NULL",whereArgs:['خودم','خودم','وام خودم',120000000]);for(final loan in targets){final id=(loan['id'] as num).toInt();final fundId=(loan['fund_id'] as num).toInt();final memberId=(loan['member_id'] as num?)?.toInt();final remaining=(loan['remaining'] as num?)?.toInt()??0;if(memberId!=null&&remaining>0){final openingRows=await d.query('transactions',where:"fund_id=? AND member_id=? AND type='opening_loan'",whereArgs:[fundId,memberId],orderBy:'id');final current=openingRows.fold<int>(0,(sum,row)=>sum+((row['amount'] as num?)?.toInt()??0));final target=(current-remaining).clamp(0,1<<60).toInt();if(openingRows.isNotEmpty){await d.update('transactions',{'amount':target},where:'id=?',whereArgs:[openingRows.first['id']]);for(final extra in openingRows.skip(1)){await d.delete('transactions',where:'id=?',whereArgs:[extra['id']]);}}}final linked=await d.query('transactions',where:'period LIKE ? OR period LIKE ? OR period LIKE ? OR period LIKE ?',whereArgs:['member-legacy-loan:$id:%','managed-legacy-loan:$id:%','managed-legacy-loan-adjustment:$id:%','auxiliary-legacy-loan:$id:%']);for(final row in linked){await d.insert('audit_log',{'entity':'transaction','entity_id':row['id'],'action':'delete_self_loan_migration','details':'self loan $id • ${row['type']}:${row['amount']}','created_at':DateTime.now().toIso8601String()});}await d.delete('transactions',where:'period LIKE ? OR period LIKE ? OR period LIKE ? OR period LIKE ?',whereArgs:['member-legacy-loan:$id:%','managed-legacy-loan:$id:%','managed-legacy-loan-adjustment:$id:%','auxiliary-legacy-loan:$id:%']);await d.delete('auxiliary_fund_transactions',where:'legacy_loan_id=?',whereArgs:[id]);await d.insert('audit_log',{'entity':'legacy_loan','entity_id':id,'action':'delete_self_120m_migration','details':'fund:$fundId • principal:120000000 • remaining:$remaining','created_at':DateTime.now().toIso8601String()});await d.delete('legacy_loan_records',where:'id=?',whereArgs:[id]);}}if(oldVersion<15){await d.execute("UPDATE legacy_loan_records SET record_kind='legacy_settled',remaining=0 WHERE member_id IS NOT NULL AND record_kind IN ('legacy','legacy_settled') AND LOWER(loan_label) LIKE '%قبلی%' AND (remaining IS NULL OR remaining=0)");}if(oldVersion<16){await d.execute('CREATE TABLE miscellaneous_loans(id INTEGER PRIMARY KEY AUTOINCREMENT,fund_id INTEGER NOT NULL,account_id INTEGER NOT NULL,lender_name TEXT NOT NULL,principal INTEGER NOT NULL CHECK(principal>0),received_date TEXT NOT NULL,note TEXT DEFAULT \'\',created_at TEXT NOT NULL,FOREIGN KEY(fund_id) REFERENCES funds(id) ON DELETE CASCADE,FOREIGN KEY(account_id) REFERENCES fund_accounts(id))');await d.execute('CREATE TABLE miscellaneous_loan_payments(id INTEGER PRIMARY KEY AUTOINCREMENT,loan_id INTEGER NOT NULL,account_id INTEGER NOT NULL,amount INTEGER NOT NULL CHECK(amount>0),date TEXT NOT NULL,note TEXT DEFAULT \'\',created_at TEXT NOT NULL,FOREIGN KEY(loan_id) REFERENCES miscellaneous_loans(id) ON DELETE CASCADE,FOREIGN KEY(account_id) REFERENCES fund_accounts(id))');await d.execute('CREATE TABLE petty_cash_transactions(id INTEGER PRIMARY KEY AUTOINCREMENT,fund_id INTEGER NOT NULL,type TEXT NOT NULL CHECK(type IN (\'in\',\'out\')),amount INTEGER NOT NULL CHECK(amount>0),date TEXT NOT NULL,source TEXT DEFAULT \'\',title TEXT DEFAULT \'\',note TEXT DEFAULT \'\',receipt_ref TEXT DEFAULT \'\',created_at TEXT NOT NULL,account_id INTEGER REFERENCES fund_accounts(id) ON DELETE SET NULL,FOREIGN KEY(fund_id) REFERENCES funds(id) ON DELETE CASCADE)');}if(oldVersion<17){await d.execute('CREATE TABLE IF NOT EXISTS petty_cash_transactions(id INTEGER PRIMARY KEY AUTOINCREMENT,fund_id INTEGER NOT NULL,type TEXT NOT NULL CHECK(type IN (\'in\',\'out\')),amount INTEGER NOT NULL CHECK(amount>0),date TEXT NOT NULL,source TEXT DEFAULT \'\',title TEXT DEFAULT \'\',note TEXT DEFAULT \'\',receipt_ref TEXT DEFAULT \'\',created_at TEXT NOT NULL,account_id INTEGER REFERENCES fund_accounts(id) ON DELETE SET NULL,FOREIGN KEY(fund_id) REFERENCES funds(id) ON DELETE CASCADE)');if(oldVersion<18){
 final fundColumns=await d.rawQuery('PRAGMA table_info(funds)');
 if(!fundColumns.any((column)=>column['name']=='membership_entry_fee_enabled')){await d.execute('ALTER TABLE funds ADD COLUMN membership_entry_fee_enabled INTEGER NOT NULL DEFAULT 0');}
 if(!fundColumns.any((column)=>column['name']=='membership_entry_fee_amount')){await d.execute('ALTER TABLE funds ADD COLUMN membership_entry_fee_amount INTEGER NOT NULL DEFAULT 5000');}
 final memberColumns=await d.rawQuery('PRAGMA table_info(members)');
 if(!memberColumns.any((column)=>column['name']=='entry_fee_collected')){await d.execute('ALTER TABLE members ADD COLUMN entry_fee_collected INTEGER NOT NULL DEFAULT 0');}
 await d.execute("UPDATE members SET entry_fee_collected=1 WHERE id IN (SELECT DISTINCT member_id FROM transactions WHERE member_id IS NOT NULL AND type IN ('share','saving_in','grant'))");
 await d.execute("UPDATE funds SET membership_entry_fee_enabled=1,membership_entry_fee_amount=5000 WHERE name LIKE '%جوانان جوشقان%'");
}
if(oldVersion<19){
 await d.execute('CREATE TABLE historical_loan_totals(fund_id INTEGER PRIMARY KEY,amount INTEGER NOT NULL DEFAULT 0,updated_at TEXT NOT NULL,FOREIGN KEY(fund_id) REFERENCES funds(id) ON DELETE CASCADE)');
 await d.execute('CREATE TABLE historical_loan_entries(id INTEGER PRIMARY KEY AUTOINCREMENT,fund_id INTEGER NOT NULL,amount INTEGER NOT NULL CHECK(amount>0),issued_date TEXT DEFAULT \'\',note TEXT DEFAULT \'\',created_at TEXT NOT NULL,FOREIGN KEY(fund_id) REFERENCES funds(id) ON DELETE CASCADE)');
}

} 
if(oldVersion<20){
 await d.execute('CREATE TABLE IF NOT EXISTS historical_loan_totals(fund_id INTEGER PRIMARY KEY,amount INTEGER NOT NULL DEFAULT 0,updated_at TEXT NOT NULL,FOREIGN KEY(fund_id) REFERENCES funds(id) ON DELETE CASCADE)');
 await d.execute("CREATE TABLE IF NOT EXISTS historical_loan_entries(id INTEGER PRIMARY KEY AUTOINCREMENT,fund_id INTEGER NOT NULL,amount INTEGER NOT NULL CHECK(amount>0),issued_date TEXT DEFAULT '',note TEXT DEFAULT '',created_at TEXT NOT NULL,FOREIGN KEY(fund_id) REFERENCES funds(id) ON DELETE CASCADE)");
}
if(oldVersion<21){
 // حذف رکورد شخصیِ اشتباهاً ثبت‌شده در وام‌های صندوق متفرقه؛ فقط با تطبیق هم‌زمان
 // نام دقیق، اصل مبلغ، نوع رکورد و اتصال به صندوق متفرقه. گردش بانکیِ ساختگیِ
 // متصل به همین رکورد نیز حذف می‌شود تا در مانده بانک باقی نماند.
 final selfLoans=await d.query('legacy_loan_records',
  where:"TRIM(borrower_name)=? AND principal=? AND record_kind=? AND auxiliary_fund_id IS NOT NULL",
  whereArgs:['خودم',120000000,'miscellaneous']);
 for(final loan in selfLoans){
  final id=(loan['id'] as num).toInt();
  final linked=await d.query('transactions',
   where:'period LIKE ? OR period LIKE ? OR period LIKE ?',
   whereArgs:['managed-legacy-loan:$id%','managed-legacy-loan-adjustment:$id:%','auxiliary-legacy-loan:$id:%']);
  for(final row in linked){
   await d.insert('audit_log',{'entity':'transaction','entity_id':row['id'],'action':'remove_misclassified_personal_loan','details':'self loan $id • ${row['type']}:${row['amount']}','created_at':DateTime.now().toIso8601String()});
  }
  final auxiliaryLinked=await d.query('auxiliary_fund_transactions',where:'legacy_loan_id=?',whereArgs:[id]);
  for(final row in auxiliaryLinked){
   await d.insert('audit_log',{'entity':'auxiliary_transaction','entity_id':row['id'],'action':'remove_misclassified_personal_loan','details':'self loan $id • ${row['type']}:${row['amount']}','created_at':DateTime.now().toIso8601String()});
  }
  await d.delete('transactions',
   where:'period LIKE ? OR period LIKE ? OR period LIKE ?',
   whereArgs:['managed-legacy-loan:$id%','managed-legacy-loan-adjustment:$id:%','auxiliary-legacy-loan:$id:%']);
  await d.delete('auxiliary_fund_transactions',where:'legacy_loan_id=?',whereArgs:[id]);
  await d.insert('audit_log',{'entity':'legacy_loan','entity_id':id,'action':'remove_misclassified_personal_loan','details':'fund:${loan['fund_id']} • borrower:خودم • principal:120000000','created_at':DateTime.now().toIso8601String()});
  await d.delete('legacy_loan_records',where:'id=? AND auxiliary_fund_id IS NOT NULL',whereArgs:[id]);
 }
}
if(oldVersion<22){
 // فقط رکورد شخصیِ اشتباهِ صندوق امام حسن مجتبی (ع):
 // عنوان دقیق «خودم»، مبلغ اصل ۱۲۰ میلیون تومان، نوع miscellaneous،
 // بدون اتصال به صندوق فرعی. سایر صندوق‌ها و وام‌های هم‌نام دست‌نخورده می‌مانند.
 final selfLoans=await d.query('legacy_loan_records',
  where:"fund_id IN (SELECT id FROM funds WHERE name LIKE ?) AND TRIM(borrower_name)=? AND principal=? AND record_kind=? AND auxiliary_fund_id IS NULL",
  whereArgs:['%امام حسن%','خودم',120000000,'miscellaneous']);
 for(final loan in selfLoans){
  final id=(loan['id'] as num).toInt();
  final linked=await d.query('transactions',
   where:'period LIKE ? OR period LIKE ? OR period LIKE ?',
   whereArgs:['managed-legacy-loan:$id:%','managed-legacy-loan-adjustment:$id:%','member-legacy-loan:$id:%']);
  for(final row in linked){
   await d.insert('audit_log',{'entity':'transaction','entity_id':row['id'],'action':'remove_imam_hasan_self_loan','details':'self loan $id • ${row['type']}:${row['amount']}','created_at':DateTime.now().toIso8601String()});
  }
  // گردش‌های بانکی حذف نمی‌شوند؛ حذف رکورد وام نباید موجودی واقعی حساب را تغییر دهد.
  // آن‌ها در دفتر تراکنش‌ها باقی می‌مانند تا مانده بانک قبل و بعد از حذف یکسان باشد.
  await d.insert('audit_log',{'entity':'legacy_loan','entity_id':id,'action':'remove_imam_hasan_self_loan','details':'fund:${loan['fund_id']} • borrower:خودم • principal:120000000','created_at':DateTime.now().toIso8601String()});
  await d.delete('legacy_loan_records',where:'id=? AND fund_id=? AND record_kind=? AND auxiliary_fund_id IS NULL',whereArgs:[id,loan['fund_id'],'miscellaneous']);
 }
}

if(oldVersion<23){
 // سوابق قدیمی با مانده صفر، چه مربوط به عضو و چه غیرعضو/صندوق فرعی،
 // باید در سوابق تسویه‌شده باشند و هرگز به فهرست وام فعال وارد نشوند.
 await d.execute("UPDATE legacy_loan_records SET record_kind='legacy_settled' WHERE COALESCE(remaining,0)=0 AND record_kind IN ('legacy','miscellaneous')");
}
if(oldVersion<24){
 // پاک‌سازی قطعی و محدودِ وام اشتباه «خودم» فقط در صندوق امام حسن مجتبی (ع).
 // محدودیت مبلغ، نام دقیق وام‌گیرنده و غیرعضو بودن مانع حذف سوابق دیگر می‌شود.
 final selfLoans=await d.query('legacy_loan_records',
  where:"fund_id IN (SELECT id FROM funds WHERE name LIKE ?) AND TRIM(borrower_name)=? AND principal=? AND member_id IS NULL AND auxiliary_fund_id IS NULL",
  whereArgs:['%امام حسن%','خودم',120000000]);
 for(final loan in selfLoans){
  final id=(loan['id'] as num).toInt();
  final linked=await d.query('transactions',
   where:'period LIKE ? OR period LIKE ? OR period LIKE ?',
   whereArgs:['managed-legacy-loan:$id:%','managed-legacy-loan-adjustment:$id:%','member-legacy-loan:$id:%']);
  for(final row in linked){
   await d.insert('audit_log',{'entity':'transaction','entity_id':row['id'],'action':'imam_hasan_self_loan_v24_review','details':'linked transaction retained to preserve bank ledger • loan:$id • ${row['type']}:${row['amount']}','created_at':DateTime.now().toIso8601String()});
  }
  await d.insert('audit_log',{'entity':'legacy_loan','entity_id':id,'action':'remove_imam_hasan_self_loan_v24','details':'fund:${loan['fund_id']} • borrower:خودم • principal:120000000','created_at':DateTime.now().toIso8601String()});
  await d.delete('legacy_loan_records',where:'id=? AND fund_id=? AND member_id IS NULL AND auxiliary_fund_id IS NULL',whereArgs:[id,loan['fund_id']]);
 }
}

if(oldVersion<25){
 final memberColumns=await d.rawQuery('PRAGMA table_info(members)');
 if(!memberColumns.any((column)=>column['name']=='exit_status'))await d.execute('ALTER TABLE members ADD COLUMN exit_status INTEGER NOT NULL DEFAULT 0');
 if(!memberColumns.any((column)=>column['name']=='exited_at'))await d.execute("ALTER TABLE members ADD COLUMN exited_at TEXT NOT NULL DEFAULT ''");
 if(!memberColumns.any((column)=>column['name']=='exit_note'))await d.execute("ALTER TABLE members ADD COLUMN exit_note TEXT NOT NULL DEFAULT ''");
 await d.execute("CREATE TABLE IF NOT EXISTS member_exit_records(id INTEGER PRIMARY KEY AUTOINCREMENT,fund_id INTEGER NOT NULL,member_id INTEGER NOT NULL,exit_date TEXT NOT NULL,share_refund INTEGER NOT NULL DEFAULT 0,saving_refund INTEGER NOT NULL DEFAULT 0,grant_refund INTEGER NOT NULL DEFAULT 0,total_refund INTEGER NOT NULL DEFAULT 0,note TEXT DEFAULT '',created_at TEXT NOT NULL,FOREIGN KEY(fund_id) REFERENCES funds(id),FOREIGN KEY(member_id) REFERENCES members(id))");
}


if(oldVersion<26){
 final fundColumns=await d.rawQuery('PRAGMA table_info(funds)');
 if(!fundColumns.any((column)=>column['name']=='petty_cash_in_bank_balance')){
  await d.execute('ALTER TABLE funds ADD COLUMN petty_cash_in_bank_balance INTEGER NOT NULL DEFAULT 0');
 }
}
if(oldVersion<27){
 // وام‌های صندوق متفرقه با مانده صفر، به‌صورت خودکار در سوابق تسویه‌شده همان صندوق قرار می‌گیرند.
 await d.execute("UPDATE legacy_loan_records SET record_kind='auxiliary_settled' WHERE auxiliary_fund_id IS NOT NULL AND member_id IS NULL AND COALESCE(remaining,0)=0");
}
if(oldVersion<28){
 final auxiliaryColumns=await d.rawQuery('PRAGMA table_info(auxiliary_fund_transactions)');
 if(!auxiliaryColumns.any((column)=>column['name']=='account_id'))await d.execute('ALTER TABLE auxiliary_fund_transactions ADD COLUMN account_id INTEGER REFERENCES fund_accounts(id) ON DELETE SET NULL');
 final pettyColumns=await d.rawQuery('PRAGMA table_info(petty_cash_transactions)');
 if(!pettyColumns.any((column)=>column['name']=='account_id'))await d.execute('ALTER TABLE petty_cash_transactions ADD COLUMN account_id INTEGER REFERENCES fund_accounts(id) ON DELETE SET NULL');
}

if(oldVersion<29){ final controlColumns=await d.rawQuery('PRAGMA table_info(fund_control_settings)'); if(!controlColumns.any((column)=>column['name']=='accepted_shortage'))await d.execute('ALTER TABLE fund_control_settings ADD COLUMN accepted_shortage INTEGER NOT NULL DEFAULT 0'); await d.execute("CREATE TABLE IF NOT EXISTS unclaimed_money(id INTEGER PRIMARY KEY AUTOINCREMENT,fund_id INTEGER NOT NULL,amount INTEGER NOT NULL CHECK(amount>0),remaining INTEGER NOT NULL CHECK(remaining>=0),date TEXT NOT NULL,account_id INTEGER NOT NULL,note TEXT DEFAULT '',created_at TEXT NOT NULL,FOREIGN KEY(fund_id) REFERENCES funds(id) ON DELETE CASCADE,FOREIGN KEY(account_id) REFERENCES fund_accounts(id))"); await d.execute('CREATE INDEX IF NOT EXISTS idx_unclaimed_money_fund_remaining ON unclaimed_money(fund_id,remaining,date)'); }
if(oldVersion<30){ final controlColumns=await d.rawQuery('PRAGMA table_info(fund_control_settings)'); if(!controlColumns.any((c)=>c['name']=='accepted_shortage')) await d.execute('ALTER TABLE fund_control_settings ADD COLUMN accepted_shortage INTEGER NOT NULL DEFAULT 0'); await d.execute("CREATE TABLE IF NOT EXISTS unclaimed_money(id INTEGER PRIMARY KEY AUTOINCREMENT,fund_id INTEGER NOT NULL,amount INTEGER NOT NULL CHECK(amount>0),remaining INTEGER NOT NULL CHECK(remaining>=0),date TEXT NOT NULL,account_id INTEGER NOT NULL,transaction_id INTEGER REFERENCES transactions(id) ON DELETE SET NULL,note TEXT DEFAULT '',created_at TEXT NOT NULL,FOREIGN KEY(fund_id) REFERENCES funds(id) ON DELETE CASCADE,FOREIGN KEY(account_id) REFERENCES fund_accounts(id))"); final cols=await d.rawQuery('PRAGMA table_info(unclaimed_money)'); if(!cols.any((c)=>c['name']=='transaction_id'))await d.execute('ALTER TABLE unclaimed_money ADD COLUMN transaction_id INTEGER REFERENCES transactions(id) ON DELETE SET NULL'); await d.execute('UPDATE unclaimed_money SET transaction_id=(SELECT t.id FROM transactions t WHERE t.fund_id=unclaimed_money.fund_id AND t.type=\'unclaimed_in\' AND t.period=\'unclaimed-money\' AND t.amount=unclaimed_money.amount AND t.date=unclaimed_money.date AND t.account_id=unclaimed_money.account_id ORDER BY t.id DESC LIMIT 1) WHERE transaction_id IS NULL'); await d.execute('UPDATE fund_control_settings SET accepted_shortage=ABS(accepted_shortage) WHERE accepted_shortage<0'); final funds=await d.query('funds',columns:['id','name']); for(final fund in funds){final name=(fund['name']??'').toString();final id=(fund['id'] as num).toInt();final rows=await d.query('fund_control_settings',where:'fund_id=?',whereArgs:[id],limit:1);final current=rows.isEmpty?0:(rows.first['accepted_shortage'] as num?)?.toInt()??0;final legacyAdjustment=rows.isEmpty?0:(rows.first['unclaimed_adjustment'] as num?)?.toInt()??0;final expected=name.contains('امام حسن مجتبی')?205000:(name.contains('جوانان جوشقان')?2580000:0);if(expected>0){if(current==0){await d.insert('fund_control_settings',{'fund_id':id,'accepted_shortage':expected},conflictAlgorithm:ConflictAlgorithm.ignore);await d.update('fund_control_settings',{'accepted_shortage':expected,'unclaimed_adjustment':legacyAdjustment==-expected?0:legacyAdjustment},where:'fund_id=? AND accepted_shortage=0',whereArgs:[id]);}else if(current==expected&&legacyAdjustment==-expected){await d.update('fund_control_settings',{'unclaimed_adjustment':0},where:'fund_id=?',whereArgs:[id]);}}} }
if(oldVersion<31){ await d.execute("CREATE TABLE IF NOT EXISTS unclaimed_money(id INTEGER PRIMARY KEY AUTOINCREMENT,fund_id INTEGER NOT NULL,amount INTEGER NOT NULL CHECK(amount>0),remaining INTEGER NOT NULL CHECK(remaining>=0),date TEXT NOT NULL,account_id INTEGER NOT NULL,transaction_id INTEGER REFERENCES transactions(id) ON DELETE SET NULL,note TEXT DEFAULT '',created_at TEXT NOT NULL,FOREIGN KEY(fund_id) REFERENCES funds(id) ON DELETE CASCADE,FOREIGN KEY(account_id) REFERENCES fund_accounts(id))"); final cols=await d.rawQuery('PRAGMA table_info(unclaimed_money)'); if(!cols.any((c)=>c['name']=='transaction_id')) await d.execute('ALTER TABLE unclaimed_money ADD COLUMN transaction_id INTEGER REFERENCES transactions(id) ON DELETE SET NULL'); await d.execute('CREATE INDEX IF NOT EXISTS idx_unclaimed_money_fund_remaining ON unclaimed_money(fund_id,remaining,date)'); }
if(oldVersion<32){
 await d.execute("CREATE TABLE IF NOT EXISTS fund_control_settings(fund_id INTEGER PRIMARY KEY,bank_balance INTEGER NOT NULL DEFAULT 0,unclaimed_adjustment INTEGER NOT NULL DEFAULT 0,personal_capital INTEGER NOT NULL DEFAULT 0,accepted_shortage INTEGER NOT NULL DEFAULT 0,FOREIGN KEY(fund_id) REFERENCES funds(id) ON DELETE CASCADE)");
 final controlColumns=await d.rawQuery('PRAGMA table_info(fund_control_settings)');
 if(!controlColumns.any((c)=>c['name']=='bank_balance')) await d.execute('ALTER TABLE fund_control_settings ADD COLUMN bank_balance INTEGER NOT NULL DEFAULT 0');
 if(!controlColumns.any((c)=>c['name']=='unclaimed_adjustment')) await d.execute('ALTER TABLE fund_control_settings ADD COLUMN unclaimed_adjustment INTEGER NOT NULL DEFAULT 0');
 if(!controlColumns.any((c)=>c['name']=='personal_capital')) await d.execute('ALTER TABLE fund_control_settings ADD COLUMN personal_capital INTEGER NOT NULL DEFAULT 0');
 if(!controlColumns.any((c)=>c['name']=='accepted_shortage')) await d.execute('ALTER TABLE fund_control_settings ADD COLUMN accepted_shortage INTEGER NOT NULL DEFAULT 0');
 await d.execute("CREATE TABLE IF NOT EXISTS unclaimed_money(id INTEGER PRIMARY KEY AUTOINCREMENT,fund_id INTEGER NOT NULL,amount INTEGER NOT NULL CHECK(amount>0),remaining INTEGER NOT NULL CHECK(remaining>=0),date TEXT NOT NULL,account_id INTEGER NOT NULL,transaction_id INTEGER REFERENCES transactions(id) ON DELETE SET NULL,note TEXT DEFAULT '',created_at TEXT NOT NULL,FOREIGN KEY(fund_id) REFERENCES funds(id) ON DELETE CASCADE,FOREIGN KEY(account_id) REFERENCES fund_accounts(id))");
 final unclaimedColumns=await d.rawQuery('PRAGMA table_info(unclaimed_money)');
 if(!unclaimedColumns.any((c)=>c['name']=='transaction_id')) await d.execute('ALTER TABLE unclaimed_money ADD COLUMN transaction_id INTEGER REFERENCES transactions(id) ON DELETE SET NULL');
 await d.execute('CREATE INDEX IF NOT EXISTS idx_unclaimed_money_fund_remaining ON unclaimed_money(fund_id,remaining,date)');
}
if(oldVersion<33){
 // One-time repair of Excel-imported opening balances only. Later real bank transactions remain intact.
 await d.execute("UPDATE fund_accounts SET opening_balance=opening_balance+28000000 WHERE name='حساب پیش‌فرض' AND opening_balance=33215000 AND fund_id IN (SELECT id FROM funds WHERE name LIKE '%امام حسن مجتبی%')");
 await d.execute("UPDATE fund_control_settings SET bank_balance=61215000 WHERE bank_balance=33215000 AND fund_id IN (SELECT id FROM funds WHERE name LIKE '%امام حسن مجتبی%')");
 // National account opening had incorrectly subtracted the Excel miscellaneous-loan principal total.
 await d.execute("UPDATE fund_accounts SET opening_balance=opening_balance+39820000 WHERE name='ملی' AND opening_balance=-34491000 AND fund_id IN (SELECT id FROM funds WHERE name LIKE '%جوانان جوشقان%')");
}
if(oldVersion<34){await d.execute('ALTER TABLE fund_accounts ADD COLUMN current_balance INTEGER NOT NULL DEFAULT 0');await d.execute("UPDATE fund_accounts SET current_balance=opening_balance+COALESCE((SELECT SUM(CASE WHEN t.type IN ('bank_deposit','unclaimed_in','shortage_repayment') THEN t.amount WHEN t.type='bank_withdrawal' THEN -t.amount ELSE 0 END) FROM transactions t WHERE t.account_id=fund_accounts.id AND t.fund_id=fund_accounts.fund_id),0)+COALESCE((SELECT SUM(CASE WHEN x.to_account_id=fund_accounts.id THEN x.amount WHEN x.from_account_id=fund_accounts.id THEN -x.amount ELSE 0 END) FROM account_transfers x WHERE x.fund_id=fund_accounts.fund_id AND (x.from_account_id=fund_accounts.id OR x.to_account_id=fund_accounts.id)),0)");}
if(oldVersion<35){await d.execute('ALTER TABLE transactions ADD COLUMN account_balance_effect INTEGER NOT NULL DEFAULT 0');}
if(oldVersion<36){await d.execute('CREATE TABLE IF NOT EXISTS fund_accounts(id INTEGER PRIMARY KEY AUTOINCREMENT,fund_id INTEGER NOT NULL,name TEXT NOT NULL,opening_balance INTEGER NOT NULL DEFAULT 0,current_balance INTEGER NOT NULL DEFAULT 0,is_default INTEGER NOT NULL DEFAULT 0,active INTEGER NOT NULL DEFAULT 1,created_at TEXT NOT NULL,FOREIGN KEY(fund_id) REFERENCES funds(id) ON DELETE CASCADE)');final accountColumns=await d.rawQuery('PRAGMA table_info(fund_accounts)');if(!accountColumns.any((column)=>column['name']=='current_balance')){
 await d.execute('ALTER TABLE fund_accounts ADD COLUMN current_balance INTEGER NOT NULL DEFAULT 0');
 // موجودی آغازین هر حساب همان رقم واردشده از فایل اکسل است؛
 // از bank_balance کلی صندوق یا گردش‌های داخلی برنامه استفاده نکن.
 await d.execute("UPDATE fund_accounts SET current_balance=opening_balance");
}if(!accountColumns.any((column)=>column['name']=='opening_balance')){await d.execute('ALTER TABLE fund_accounts ADD COLUMN opening_balance INTEGER NOT NULL DEFAULT 0');}if(!accountColumns.any((column)=>column['name']=='is_default')){await d.execute('ALTER TABLE fund_accounts ADD COLUMN is_default INTEGER NOT NULL DEFAULT 0');}if(!accountColumns.any((column)=>column['name']=='active')){await d.execute('ALTER TABLE fund_accounts ADD COLUMN active INTEGER NOT NULL DEFAULT 1');}if(!accountColumns.any((column)=>column['name']=='created_at')){await d.execute("ALTER TABLE fund_accounts ADD COLUMN created_at TEXT NOT NULL DEFAULT ''");}}if(oldVersion<37){
 // فقط صفرهای آسیب‌دیده را از افتتاحیه همان حساب (منبع اکسل) بازیابی کن.
 // مانده‌های غیرصفر و گردش‌های بعدی کاربر را دست‌نخورده نگه می‌داریم.
 await d.execute("UPDATE fund_accounts SET current_balance=opening_balance WHERE current_balance=0 AND opening_balance<>0");
}},onCreate:(d,v)async{
await d.execute('CREATE TABLE funds(id INTEGER PRIMARY KEY AUTOINCREMENT,name TEXT NOT NULL,description TEXT DEFAULT \'\',currency TEXT NOT NULL DEFAULT \'تومان\',share_period TEXT NOT NULL DEFAULT \'monthly\',start_date TEXT NOT NULL,archived INTEGER DEFAULT 0,share_amount INTEGER DEFAULT 0,score_lookback INTEGER DEFAULT 12,score_target INTEGER DEFAULT 10000000,weight_saving REAL DEFAULT 50,weight_share REAL DEFAULT 20,weight_repayment REAL DEFAULT 30,loan_multiplier REAL DEFAULT 3,loan_cap INTEGER DEFAULT 0,grant_counts_saving INTEGER DEFAULT 0,share_effective_from TEXT,membership_entry_fee_enabled INTEGER NOT NULL DEFAULT 0,membership_entry_fee_amount INTEGER NOT NULL DEFAULT 5000,petty_cash_in_bank_balance INTEGER NOT NULL DEFAULT 0)');await d.execute('CREATE TABLE fund_accounts(id INTEGER PRIMARY KEY AUTOINCREMENT,fund_id INTEGER NOT NULL,name TEXT NOT NULL,opening_balance INTEGER NOT NULL DEFAULT 0,current_balance INTEGER NOT NULL DEFAULT 0,is_default INTEGER NOT NULL DEFAULT 0,active INTEGER NOT NULL DEFAULT 1,created_at TEXT NOT NULL,FOREIGN KEY(fund_id) REFERENCES funds(id) ON DELETE CASCADE)');
await d.execute('CREATE TABLE member_groups(id INTEGER PRIMARY KEY AUTOINCREMENT,fund_id INTEGER NOT NULL,name TEXT NOT NULL,color INTEGER NOT NULL DEFAULT 0xFF147D72,sort_order INTEGER NOT NULL DEFAULT 0,FOREIGN KEY(fund_id) REFERENCES funds(id) ON DELETE CASCADE)');
await d.execute("CREATE TABLE members(id INTEGER PRIMARY KEY AUTOINCREMENT,fund_id INTEGER NOT NULL,code TEXT NOT NULL,name TEXT NOT NULL,phone TEXT,joined_at TEXT NOT NULL DEFAULT '1400-01-01',note TEXT,active INTEGER NOT NULL DEFAULT 1,group_id INTEGER,entry_fee_collected INTEGER NOT NULL DEFAULT 0,exit_status INTEGER NOT NULL DEFAULT 0,exited_at TEXT,exit_note TEXT,FOREIGN KEY(fund_id) REFERENCES funds(id),FOREIGN KEY(group_id) REFERENCES member_groups(id) ON DELETE SET NULL)");
await d.execute("CREATE TABLE member_exit_records(id INTEGER PRIMARY KEY AUTOINCREMENT,fund_id INTEGER NOT NULL,member_id INTEGER NOT NULL,exit_date TEXT NOT NULL,share_refund INTEGER NOT NULL DEFAULT 0,saving_refund INTEGER NOT NULL DEFAULT 0,grant_refund INTEGER NOT NULL DEFAULT 0,total_refund INTEGER NOT NULL DEFAULT 0,note TEXT DEFAULT '',created_at TEXT NOT NULL,FOREIGN KEY(fund_id) REFERENCES funds(id),FOREIGN KEY(member_id) REFERENCES members(id))");
await d.execute('CREATE TABLE transactions(id INTEGER PRIMARY KEY AUTOINCREMENT,fund_id INTEGER NOT NULL,member_id INTEGER,type TEXT NOT NULL,amount INTEGER NOT NULL CHECK(amount>0),date TEXT NOT NULL,period TEXT DEFAULT \'\',method TEXT DEFAULT \'نقدی\',note TEXT DEFAULT \'\',created_at TEXT NOT NULL,account_id INTEGER REFERENCES fund_accounts(id) ON DELETE SET NULL,loan_id INTEGER REFERENCES loans(id) ON DELETE CASCADE,installment_id INTEGER,account_balance_effect INTEGER NOT NULL DEFAULT 0,FOREIGN KEY(fund_id) REFERENCES funds(id),FOREIGN KEY(member_id) REFERENCES members(id))');
await d.execute('CREATE TABLE loans(id INTEGER PRIMARY KEY AUTOINCREMENT,fund_id INTEGER NOT NULL,member_id INTEGER NOT NULL,principal INTEGER NOT NULL,issued_at TEXT NOT NULL,installment_count INTEGER NOT NULL,interval_months INTEGER DEFAULT 1,note TEXT DEFAULT \'\',status TEXT DEFAULT \'active\')');
await d.execute('CREATE TABLE installments(id INTEGER PRIMARY KEY AUTOINCREMENT,loan_id INTEGER NOT NULL,due_date TEXT NOT NULL,amount INTEGER NOT NULL,paid_amount INTEGER DEFAULT 0,paid_at TEXT,FOREIGN KEY(loan_id) REFERENCES loans(id) ON DELETE CASCADE)');
await d.execute('CREATE TABLE audit_log(id INTEGER PRIMARY KEY AUTOINCREMENT,entity TEXT NOT NULL,entity_id INTEGER NOT NULL,action TEXT NOT NULL,details TEXT DEFAULT \'\',created_at TEXT NOT NULL)');
await d.execute('CREATE TABLE app_settings(key TEXT PRIMARY KEY,value TEXT NOT NULL)');await d.execute('CREATE TABLE historical_loan_totals(fund_id INTEGER PRIMARY KEY,amount INTEGER NOT NULL DEFAULT 0,updated_at TEXT NOT NULL,FOREIGN KEY(fund_id) REFERENCES funds(id) ON DELETE CASCADE)');await d.execute('CREATE TABLE historical_loan_entries(id INTEGER PRIMARY KEY AUTOINCREMENT,fund_id INTEGER NOT NULL,amount INTEGER NOT NULL CHECK(amount>0),issued_date TEXT DEFAULT \'\',note TEXT DEFAULT \'\',created_at TEXT NOT NULL,FOREIGN KEY(fund_id) REFERENCES funds(id) ON DELETE CASCADE)');await d.execute('CREATE TABLE fund_control_settings(fund_id INTEGER PRIMARY KEY,bank_balance INTEGER NOT NULL DEFAULT 0,unclaimed_adjustment INTEGER NOT NULL DEFAULT 0,personal_capital INTEGER NOT NULL DEFAULT 0,accepted_shortage INTEGER NOT NULL DEFAULT 0,FOREIGN KEY(fund_id) REFERENCES funds(id) ON DELETE CASCADE)');await d.execute('CREATE TABLE import_batches(id INTEGER PRIMARY KEY AUTOINCREMENT,source_key TEXT NOT NULL UNIQUE,source_name TEXT NOT NULL,imported_at TEXT NOT NULL,member_count INTEGER NOT NULL DEFAULT 0,source_row_count INTEGER NOT NULL DEFAULT 0)');await d.execute('CREATE TABLE imported_source_rows(id INTEGER PRIMARY KEY AUTOINCREMENT,batch_id INTEGER NOT NULL,sheet_name TEXT NOT NULL,row_number INTEGER NOT NULL,cells_json TEXT NOT NULL,FOREIGN KEY(batch_id) REFERENCES import_batches(id) ON DELETE CASCADE,UNIQUE(batch_id,sheet_name,row_number))');await d.execute('CREATE TABLE legacy_loan_records(id INTEGER PRIMARY KEY AUTOINCREMENT,fund_id INTEGER NOT NULL,member_id INTEGER,borrower_name TEXT NOT NULL,guarantor_name TEXT DEFAULT \'\',loan_label TEXT DEFAULT \'\',principal INTEGER,remaining INTEGER,issued_at_raw TEXT DEFAULT \'\',source_sheet TEXT NOT NULL,source_row INTEGER NOT NULL,record_kind TEXT NOT NULL DEFAULT \'legacy\',schedule_json TEXT DEFAULT \'[]\',auxiliary_fund_id INTEGER REFERENCES auxiliary_funds(id) ON DELETE SET NULL,FOREIGN KEY(fund_id) REFERENCES funds(id) ON DELETE CASCADE,FOREIGN KEY(member_id) REFERENCES members(id) ON DELETE SET NULL)');
await d.execute('CREATE TABLE auxiliary_funds(id INTEGER PRIMARY KEY AUTOINCREMENT,fund_id INTEGER NOT NULL,name TEXT NOT NULL,opening_balance INTEGER NOT NULL DEFAULT 0,active INTEGER NOT NULL DEFAULT 1,created_at TEXT NOT NULL,FOREIGN KEY(fund_id) REFERENCES funds(id) ON DELETE CASCADE)');await d.execute('CREATE TABLE auxiliary_fund_transactions(id INTEGER PRIMARY KEY AUTOINCREMENT,fund_id INTEGER NOT NULL,auxiliary_fund_id INTEGER NOT NULL,type TEXT NOT NULL,amount INTEGER NOT NULL CHECK(amount>0),date TEXT NOT NULL,note TEXT DEFAULT \'\',created_at TEXT NOT NULL,legacy_loan_id INTEGER REFERENCES legacy_loan_records(id) ON DELETE SET NULL,account_id INTEGER REFERENCES fund_accounts(id) ON DELETE SET NULL,FOREIGN KEY(fund_id) REFERENCES funds(id) ON DELETE CASCADE,FOREIGN KEY(auxiliary_fund_id) REFERENCES auxiliary_funds(id) ON DELETE CASCADE)');await d.execute("CREATE TABLE unclaimed_money(id INTEGER PRIMARY KEY AUTOINCREMENT,fund_id INTEGER NOT NULL,amount INTEGER NOT NULL CHECK(amount>0),remaining INTEGER NOT NULL CHECK(remaining>=0),date TEXT NOT NULL,account_id INTEGER NOT NULL,transaction_id INTEGER REFERENCES transactions(id) ON DELETE SET NULL,note TEXT DEFAULT '',created_at TEXT NOT NULL,FOREIGN KEY(fund_id) REFERENCES funds(id) ON DELETE CASCADE,FOREIGN KEY(account_id) REFERENCES fund_accounts(id))");await d.execute('CREATE INDEX IF NOT EXISTS idx_unclaimed_money_fund_remaining ON unclaimed_money(fund_id,remaining,date)');await d.execute('CREATE TABLE fund_share_rates(id INTEGER PRIMARY KEY AUTOINCREMENT,fund_id INTEGER NOT NULL,amount INTEGER NOT NULL CHECK(amount>=0),effective_from TEXT NOT NULL,created_at TEXT NOT NULL,FOREIGN KEY(fund_id) REFERENCES funds(id) ON DELETE CASCADE,UNIQUE(fund_id,effective_from))');await d.execute('CREATE INDEX IF NOT EXISTS idx_transactions_fund_member_date ON transactions(fund_id,member_id,date,id)');
await d.execute('CREATE INDEX IF NOT EXISTS idx_transactions_fund_member_type_date ON transactions(fund_id,member_id,type,date)');
await d.execute('CREATE TABLE fund_accounts(id INTEGER PRIMARY KEY AUTOINCREMENT,fund_id INTEGER NOT NULL,name TEXT NOT NULL,opening_balance INTEGER NOT NULL DEFAULT 0,is_default INTEGER NOT NULL DEFAULT 0,active INTEGER NOT NULL DEFAULT 1,created_at TEXT NOT NULL,FOREIGN KEY(fund_id) REFERENCES funds(id) ON DELETE CASCADE)');await d.execute("CREATE TABLE account_transfers(id INTEGER PRIMARY KEY AUTOINCREMENT,fund_id INTEGER NOT NULL,from_account_id INTEGER NOT NULL,to_account_id INTEGER NOT NULL,amount INTEGER NOT NULL CHECK(amount>0),date TEXT NOT NULL,note TEXT DEFAULT '',created_at TEXT NOT NULL,FOREIGN KEY(fund_id) REFERENCES funds(id) ON DELETE CASCADE,FOREIGN KEY(from_account_id) REFERENCES fund_accounts(id),FOREIGN KEY(to_account_id) REFERENCES fund_accounts(id))");await d.execute('CREATE TABLE miscellaneous_loans(id INTEGER PRIMARY KEY AUTOINCREMENT,fund_id INTEGER NOT NULL,account_id INTEGER NOT NULL,lender_name TEXT NOT NULL,principal INTEGER NOT NULL CHECK(principal>0),received_date TEXT NOT NULL,note TEXT DEFAULT \'\',created_at TEXT NOT NULL,FOREIGN KEY(fund_id) REFERENCES funds(id) ON DELETE CASCADE,FOREIGN KEY(account_id) REFERENCES fund_accounts(id))');await d.execute('CREATE TABLE miscellaneous_loan_payments(id INTEGER PRIMARY KEY AUTOINCREMENT,loan_id INTEGER NOT NULL,account_id INTEGER NOT NULL,amount INTEGER NOT NULL CHECK(amount>0),date TEXT NOT NULL,note TEXT DEFAULT \'\',created_at TEXT NOT NULL,FOREIGN KEY(loan_id) REFERENCES miscellaneous_loans(id) ON DELETE CASCADE,FOREIGN KEY(account_id) REFERENCES fund_accounts(id))');await d.execute('CREATE TABLE petty_cash_transactions(id INTEGER PRIMARY KEY AUTOINCREMENT,fund_id INTEGER NOT NULL,type TEXT NOT NULL CHECK(type IN (\'in\',\'out\')),amount INTEGER NOT NULL CHECK(amount>0),date TEXT NOT NULL,source TEXT DEFAULT \'\',title TEXT DEFAULT \'\',note TEXT DEFAULT \'\',receipt_ref TEXT DEFAULT \'\',created_at TEXT NOT NULL,account_id INTEGER REFERENCES fund_accounts(id) ON DELETE SET NULL,FOREIGN KEY(fund_id) REFERENCES funds(id) ON DELETE CASCADE)');final fundId=await d.insert('funds',{'name':'صندوق اصلی','description':'صندوق پیش‌فرض','currency':'تومان','start_date':DateTime.now().toIso8601String()});await d.insert('fund_accounts',{'fund_id':fundId,'name':'حساب پیش‌فرض','opening_balance':0,'is_default':1,'active':1,'created_at':DateTime.now().toIso8601String()}); });
Future<void> _removeSqliteSidecars(String path) async { for(final suffix in ['-wal','-shm','-journal']) { final file=File('$path$suffix'); if(await file.exists())await file.delete(); } }
Future<void> saveDraftChanges() async { final d=await database; if(_databaseMaintenance!=null)await _databaseMaintenance!.future; final gate=Completer<void>(); _databaseMaintenance=gate; final root=await getDatabasesPath(); final mainPath=p.join(root,'sandogh_yar.db'); final draftPath=p.join(root,'sandogh_yar.draft.db'); try { await d.update('operation_history',{'is_saved':1}); await d.close(); _db=null; await _removeSqliteSidecars(mainPath); await File(draftPath).copy(mainPath); _db=await _openDatabaseAt(draftPath); } catch(error) { if(_db==null) { try { _db=await _openDatabaseAt(draftPath); } catch(_) {} } rethrow; } finally { gate.complete(); if(identical(_databaseMaintenance,gate))_databaseMaintenance=null; } }
Future<void> discardDraftChanges() async { final d=await database; if(_databaseMaintenance!=null)await _databaseMaintenance!.future; final gate=Completer<void>(); _databaseMaintenance=gate; final root=await getDatabasesPath(); final mainPath=p.join(root,'sandogh_yar.db'); final draftPath=p.join(root,'sandogh_yar.draft.db'); try { await d.close(); _db=null; await _removeSqliteSidecars(draftPath); final draft=File(draftPath); if(await draft.exists())await draft.delete(); await _removeSqliteSidecars(mainPath); await File(mainPath).copy(draftPath); _db=await _openDatabaseAt(draftPath); } catch(error) { if(_db==null) { try { _db=await _openDatabaseAt(draftPath); } catch(_) {} } rethrow; } finally { gate.complete(); if(identical(_databaseMaintenance,gate))_databaseMaintenance=null; } }

Future<List<Map<String,Object?>>> accounts(int fundId,{bool includeInactive=false})async{
 final d=await database;
 // مانده بانک فقط از موجودی افتتاحیه و عملیات بانکی واقعی به دست می‌آید.
 // تراکنش‌های دفتری اعضا، وام‌ها، تنخواه و صندوق‌های فرعی در این محاسبه دخالت ندارند.
 final rows=await d.rawQuery("SELECT a.*,a.current_balance balance FROM fund_accounts a WHERE a.fund_id=? ${includeInactive?'':'AND a.active=1'} ORDER BY a.is_default DESC,a.id",[fundId]);
 return rows;
}
Future<int> defaultAccountId(int fundId)async{final d=await database;final rows=await d.query('fund_accounts',where:'fund_id=? AND active=1',whereArgs:[fundId],orderBy:'is_default DESC,id',limit:1);if(rows.isNotEmpty)return rows.first['id'] as int;return d.insert('fund_accounts',{'fund_id':fundId,'name':'حساب پیش‌فرض','opening_balance':0,'is_default':1,'active':1,'created_at':DateTime.now().toIso8601String()});}
Future<int> addAccount(int fundId,String name)async{final d=await database;return d.insert('fund_accounts',{'fund_id':fundId,'name':name.trim(),'opening_balance':0,'is_default':0,'active':1,'created_at':DateTime.now().toIso8601String()});}
Future<void> updateAccount(int id,{required String name,required int currentBalance})async{if(currentBalance<0)throw ArgumentError('موجودی حساب نمی‌تواند منفی باشد.');final d=await database;await d.transaction((tx)async{final rows=await tx.query('fund_accounts',where:'id=?',whereArgs:[id],limit:1);if(rows.isEmpty)throw StateError('حساب پیدا نشد.');final row=rows.first;final oldOpening=(row['opening_balance'] as num).toInt();final fundId=(row['fund_id'] as num).toInt();final activity=await tx.rawQuery("SELECT COALESCE((SELECT SUM(CASE WHEN t.type IN ('bank_deposit','unclaimed_in','shortage_repayment') THEN t.amount WHEN t.type='bank_withdrawal' THEN -t.amount ELSE 0 END) FROM transactions t WHERE t.account_id=?),0)+COALESCE((SELECT SUM(CASE WHEN x.to_account_id=? THEN x.amount WHEN x.from_account_id=? THEN -x.amount ELSE 0 END) FROM account_transfers x WHERE x.fund_id=? AND (x.from_account_id=? OR x.to_account_id=?)),0) net",[id,id,id,fundId,id,id]);final net=(activity.first['net'] as num).toInt();final newOpening=currentBalance-net;await tx.update('fund_accounts',{'name':name.trim(),'opening_balance':newOpening,'current_balance':currentBalance},where:'id=?',whereArgs:[id]);await tx.insert('audit_log',{'entity':'fund_account','entity_id':id,'action':'edit_name_and_balance','details':'name:${row['name']} -> ${name.trim()}; balance:${oldOpening+net} -> $currentBalance; opening:$oldOpening -> $newOpening','created_at':DateTime.now().toIso8601String()});});}
Future<void> deleteEmptyAccount(int id)async{final d=await database;await d.transaction((tx)async{final rows=await tx.query('fund_accounts',where:'id=?',whereArgs:[id],limit:1);if(rows.isEmpty)throw StateError('حساب موردنظر پیدا نشد.');final row=rows.first;if((row['is_default'] as int)==1)throw StateError('حساب پیش‌فرض قابل حذف نیست.');final used=(await tx.rawQuery('SELECT (SELECT COUNT(*) FROM transactions WHERE account_id=?)+(SELECT COUNT(*) FROM petty_cash_transactions WHERE account_id=?)+(SELECT COUNT(*) FROM auxiliary_fund_transactions WHERE account_id=?)+(SELECT COUNT(*) FROM miscellaneous_loans WHERE account_id=?)+(SELECT COUNT(*) FROM miscellaneous_loan_payments WHERE account_id=?) n',[id,id,id,id,id])).first['n'] as int;final transfers=(await tx.rawQuery('SELECT COUNT(*) n FROM account_transfers WHERE from_account_id=? OR to_account_id=?',[id,id])).first['n'] as int;if(used>0||transfers>0)throw StateError('این حساب سابقه مالی یا انتقال دارد؛ برای حفظ سوابق، حذف آن مجاز نیست.');await tx.delete('fund_accounts',where:'id=?',whereArgs:[id]);});}
Future<void> setDefaultAccount(int fundId,int accountId)async{final d=await database;await d.transaction((tx)async{await tx.update('fund_accounts',{'is_default':0},where:'fund_id=?',whereArgs:[fundId]);await tx.update('fund_accounts',{'is_default':1,'active':1},where:'id=? AND fund_id=?',whereArgs:[accountId,fundId]);});}
Future<void> archiveAccount(int id)async{final d=await database;final row=(await d.query('fund_accounts',where:'id=?',whereArgs:[id])).first;if((row['is_default'] as int)==1)throw StateError('حساب پیش‌فرض قابل غیرفعال‌سازی نیست.');final accountRows=await accounts(row['fund_id'] as int);final current=accountRows.firstWhere((x)=>x['id']==id);if((current['balance'] as num).toInt()!=0)throw StateError('ابتدا موجودی این حساب را به حساب دیگری منتقل کنید.');final used=(await d.rawQuery('SELECT (SELECT COUNT(*) FROM transactions WHERE account_id=?)+(SELECT COUNT(*) FROM petty_cash_transactions WHERE account_id=?)+(SELECT COUNT(*) FROM auxiliary_fund_transactions WHERE account_id=?)+(SELECT COUNT(*) FROM miscellaneous_loans WHERE account_id=?)+(SELECT COUNT(*) FROM miscellaneous_loan_payments WHERE account_id=?) n',[id,id,id,id,id])).first['n'] as int;final transfers=(await d.rawQuery('SELECT COUNT(*) n FROM account_transfers WHERE from_account_id=? OR to_account_id=?',[id,id])).first['n'] as int;if(used>0||transfers>0)throw StateError('این حساب سابقه تراکنش یا انتقال دارد و فقط می‌توان آن را غیرفعال کرد.');await d.update('fund_accounts',{'active':0},where:'id=?',whereArgs:[id]);}
Future<int> transferBetweenAccounts({required int fundId,required int fromAccountId,required int toAccountId,required int amount,required DateTime date,String note=''})async{if(fromAccountId==toAccountId||amount<=0)throw ArgumentError('حساب‌ها یا مبلغ انتقال معتبر نیستند.');final d=await database;return d.transaction((tx)async{final rows=await tx.rawQuery("SELECT a.id,a.opening_balance + COALESCE((SELECT SUM(CASE WHEN t.type IN ('bank_deposit','unclaimed_in','shortage_repayment') THEN t.amount WHEN t.type='bank_withdrawal' THEN -t.amount ELSE 0 END) FROM transactions t WHERE t.account_id=a.id),0) + COALESCE((SELECT SUM(CASE WHEN x.to_account_id=a.id THEN x.amount WHEN x.from_account_id=a.id THEN -x.amount ELSE 0 END) FROM account_transfers x WHERE x.from_account_id=a.id OR x.to_account_id=a.id),0) balance FROM fund_accounts a WHERE a.fund_id=? AND a.active=1",[fundId]);final from=rows.firstWhere((r)=>r['id']==fromAccountId,orElse:()=>{});final to=rows.firstWhere((r)=>r['id']==toAccountId,orElse:()=>{});if(from.isEmpty||to.isEmpty)throw StateError('حساب انتخاب‌شده معتبر نیست.');if((from['balance'] as num).toInt()<amount)throw StateError('موجودی حساب مبدأ کافی نیست.');await tx.rawUpdate('UPDATE fund_accounts SET current_balance=current_balance-? WHERE id=?',[amount,fromAccountId]);await tx.rawUpdate('UPDATE fund_accounts SET current_balance=current_balance+? WHERE id=?',[amount,toAccountId]);await tx.rawUpdate('UPDATE fund_accounts SET current_balance=current_balance-? WHERE id=?',[amount,fromAccountId]);await tx.rawUpdate('UPDATE fund_accounts SET current_balance=current_balance+? WHERE id=?',[amount,toAccountId]);return tx.insert('account_transfers',{'fund_id':fundId,'from_account_id':fromAccountId,'to_account_id':toAccountId,'amount':amount,'date':date.toIso8601String(),'note':note.trim(),'created_at':DateTime.now().toIso8601String()});});}
Future<List<Map<String,Object?>>> accountTransfers(int fundId)=>database.then((d)=>d.rawQuery('SELECT x.*,f.name from_name,t.name to_name FROM account_transfers x JOIN fund_accounts f ON f.id=x.from_account_id JOIN fund_accounts t ON t.id=x.to_account_id WHERE x.fund_id=? ORDER BY x.date DESC,x.id DESC',[fundId]));
Future<int> totalAccountBalance(int fundId)async{final rows=await accounts(fundId);return rows.fold<int>(0,(sum,row)=>sum+(row['balance'] as num).toInt());}
Future<List<Map<String,Object?>>> funds()=>database.then((d)=>d.query('funds',where:'archived=0',orderBy:'id DESC'));
Future<List<Map<String,Object?>>> members(int id,{bool includeInactive=false})=>database.then((d)=>d.rawQuery('SELECT m.*,g.name group_name,g.color group_color,CASE WHEN m.id=(SELECT MIN(m2.id) FROM members m2 WHERE m2.group_id=m.group_id AND m2.fund_id=m.fund_id AND m2.active=1 AND m2.exit_status=0) THEN 1 ELSE 0 END is_group_leader FROM members m LEFT JOIN member_groups g ON g.id=m.group_id WHERE m.fund_id=? ${includeInactive?'':'AND m.active=1'} ORDER BY g.sort_order,g.name,CASE WHEN m.group_id IS NULL THEN 1 ELSE 0 END,is_group_leader DESC,m.active DESC,m.id',[id]));
Future<List<Map<String,Object?>>> groups(int fundId)=>database.then((d)=>d.query('member_groups',where:'fund_id=?',whereArgs:[fundId],orderBy:'sort_order,name'));
Future<int> addGroup(int fundId,String name,{int color=0xFF147D72})=>database.then((d)=>d.insert('member_groups',{'fund_id':fundId,'name':name.trim(),'color':color}));
Future<void> updateMemberGroup(int memberId,int? groupId)=>database.then((d)=>d.update('members',{'group_id':groupId},where:'id=?',whereArgs:[memberId]));
Future<void> renameGroup(int groupId,String name)=>database.then((d)=>d.update('member_groups',{'name':name.trim()},where:'id=?',whereArgs:[groupId]));
Future<void> deleteGroup(int groupId)=>database.then((d)=>d.delete('member_groups',where:'id=?',whereArgs:[groupId]));
Future<List<Map<String,Object?>>> transactions(int id)=>database.then((d)=>d.rawQuery('SELECT t.*,m.name member_name,a.name account_name FROM transactions t LEFT JOIN members m ON m.id=t.member_id LEFT JOIN fund_accounts a ON a.id=t.account_id WHERE t.fund_id=? ORDER BY t.date DESC,t.id DESC',[id]));
Future<Map<String,int>> totals(int id)async{final rows=await (await database).rawQuery('SELECT type,SUM(amount) total FROM transactions WHERE fund_id=? GROUP BY type',[id]);return {for(final r in rows)r['type'] as String:(r['total'] as num).toInt()};}
Future<Map<String,int>> fundControlSettings(int id)async{final d=await database;final rows=await d.query('fund_control_settings',where:'fund_id=?',whereArgs:[id],limit:1);if(rows.isNotEmpty)return {for(final e in rows.first.entries)if(e.key!='fund_id')e.key:(e.value as num).toInt()};return {'bank_balance':0,'unclaimed_adjustment':0,'personal_capital':0,'accepted_shortage':0};}
Future<void> saveFundControl(int id,{required int bankBalance,required int unclaimedAdjustment,required int personalCapital})async{final d=await database;final values={'bank_balance':bankBalance,'unclaimed_adjustment':unclaimedAdjustment,'personal_capital':personalCapital};final rows=await d.query('fund_control_settings',where:'fund_id=?',whereArgs:[id],limit:1);if(rows.isEmpty){await d.insert('fund_control_settings',{'fund_id':id,...values,'accepted_shortage':0});}else{await d.update('fund_control_settings',values,where:'fund_id=?',whereArgs:[id]);}}

Future<void> saveAcceptedShortage(int fundId,int amount)async{if(amount<0)throw ArgumentError('مانده کسری باید صفر یا مثبت باشد.');final d=await database;final rows=await d.query('fund_control_settings',where:'fund_id=?',whereArgs:[fundId],limit:1);if(rows.isEmpty){await d.insert('fund_control_settings',{'fund_id':fundId,'accepted_shortage':amount});}else{await d.update('fund_control_settings',{'accepted_shortage':amount},where:'fund_id=?',whereArgs:[fundId]);}await d.insert('audit_log',{'entity':'fund_control','entity_id':fundId,'action':'accepted_shortage_update','details':'remaining:$amount','created_at':DateTime.now().toIso8601String()});}
Future<List<Map<String,Object?>>> shortageRepayments(int fundId)async{final d=await database;return d.query('transactions',where:'fund_id=? AND type=?',whereArgs:[fundId,'shortage_repayment'],orderBy:'date DESC,id DESC');}
Future<void> recordShortageRepayment({required int fundId,required int accountId,required int amount,required DateTime date,String note=''})async{if(amount<=0)throw ArgumentError('مبلغ جبران باید بیشتر از صفر باشد.');final d=await database;await d.transaction((tx)async{final settings=await tx.query('fund_control_settings',where:'fund_id=?',whereArgs:[fundId],limit:1);final remaining=settings.isEmpty?0:(settings.first['accepted_shortage'] as num?)?.toInt()??0;if(amount>remaining)throw StateError('مبلغ جبران از مانده کسری بیشتر است.');final account=await tx.query('fund_accounts',where:'id=? AND fund_id=? AND active=1',whereArgs:[accountId,fundId],limit:1);if(account.isEmpty)throw StateError('حساب انتخاب‌شده معتبر نیست.');final now=DateTime.now().toIso8601String();await tx.insert('transactions',{'fund_id':fundId,'member_id':null,'type':'shortage_repayment','amount':amount,'date':date.toIso8601String(),'period':'accepted-shortage-repayment','method':'جبران کسری قدیمی','note':note.trim(),'account_id':accountId,'created_at':now});await tx.update('fund_control_settings',{'accepted_shortage':remaining-amount},where:'fund_id=?',whereArgs:[fundId]);await tx.insert('audit_log',{'entity':'fund_control','entity_id':fundId,'action':'shortage_repayment','details':'amount:$amount; account:$accountId; remaining:${remaining-amount}','created_at':now});});}
Future<List<Map<String,Object?>>> unclaimedMoney(int fundId)async{final d=await database;return d.rawQuery('SELECT u.*,a.name account_name FROM unclaimed_money u JOIN fund_accounts a ON a.id=u.account_id WHERE u.fund_id=? ORDER BY u.date DESC,u.id DESC',[fundId]);}
Future<void> updateUnclaimedMoney({required int id,required int amount,required int accountId,required DateTime date,String note=''})async{if(amount<=0)throw ArgumentError('مبلغ باید بیشتر از صفر باشد.');final d=await database;await d.transaction((tx)async{final rows=await tx.query('unclaimed_money',where:'id=?',whereArgs:[id],limit:1);if(rows.isEmpty)throw StateError('مورد پول بی‌صاحب پیدا نشد.');final row=rows.first;final oldAmount=(row['amount'] as num).toInt();final oldRemaining=(row['remaining'] as num).toInt();final allocated=oldAmount-oldRemaining;if(amount<allocated)throw StateError('مبلغ جدید از مبلغی که قبلاً به عضو تخصیص یافته کمتر است.');final fundId=(row['fund_id'] as num).toInt();final account=await tx.query('fund_accounts',where:'id=? AND fund_id=? AND active=1',whereArgs:[accountId,fundId],limit:1);if(account.isEmpty)throw StateError('حساب انتخاب‌شده معتبر نیست.');final txId=(row['transaction_id'] as num?)?.toInt();final oldAccountId=(row['account_id'] as num).toInt();await tx.rawUpdate('UPDATE fund_accounts SET current_balance=current_balance-? WHERE id=? AND fund_id=?',[oldAmount,oldAccountId,fundId]);await tx.rawUpdate('UPDATE fund_accounts SET current_balance=current_balance+? WHERE id=? AND fund_id=?',[amount,accountId,fundId]);await tx.update('unclaimed_money',{'amount':amount,'remaining':amount-allocated,'account_id':accountId,'date':date.toIso8601String(),'note':note.trim()},where:'id=?',whereArgs:[id]);if(txId!=null)await tx.update('transactions',{'amount':amount,'account_id':accountId,'account_balance_effect':amount,'date':date.toIso8601String(),'note':note.trim()},where:'id=?',whereArgs:[txId]);await tx.insert('audit_log',{'entity':'unclaimed_money','entity_id':id,'action':'update','details':'amount:$amount; account:$accountId; date:${date.toIso8601String()}','created_at':DateTime.now().toIso8601String()});});}
Future<void> deleteUnclaimedMoney(int id)async{final d=await database;await d.transaction((tx)async{final rows=await tx.query('unclaimed_money',where:'id=?',whereArgs:[id],limit:1);if(rows.isEmpty)return;final row=rows.first;final amount=(row['amount'] as num).toInt();final remaining=(row['remaining'] as num).toInt();if(amount!=remaining)throw StateError('این پول بخشی تخصیص یافته است؛ ابتدا تخصیص‌ها را بررسی کنید.');final txId=(row['transaction_id'] as num?)?.toInt();final accountId=(row['account_id'] as num).toInt();await tx.rawUpdate('UPDATE fund_accounts SET current_balance=current_balance-? WHERE id=? AND fund_id=?',[amount,accountId,row['fund_id']]);if(txId!=null)await tx.delete('transactions',where:'id=?',whereArgs:[txId]);await tx.insert('audit_log',{'entity':'unclaimed_money','entity_id':id,'action':'delete','details':'amount:$amount','created_at':DateTime.now().toIso8601String()});await tx.delete('unclaimed_money',where:'id=?',whereArgs:[id]);});}
Future<int> addUnclaimedMoney({required int fundId,required int accountId,required int amount,required DateTime date,String note=''})async{if(amount<=0)throw ArgumentError('مبلغ باید بیشتر از صفر باشد.');final d=await database;return d.transaction((tx)async{final account=await tx.query('fund_accounts',where:'id=? AND fund_id=? AND active=1',whereArgs:[accountId,fundId],limit:1);if(account.isEmpty)throw StateError('حساب انتخاب‌شده معتبر نیست.');final now=DateTime.now().toIso8601String();await tx.rawUpdate('UPDATE fund_accounts SET current_balance=current_balance+? WHERE id=? AND fund_id=?',[amount,accountId,fundId]);final transactionId=await tx.insert('transactions',{'fund_id':fundId,'member_id':null,'type':'unclaimed_in','amount':amount,'date':date.toIso8601String(),'period':'unclaimed-money','method':'واریز نامشخص','note':note.trim(),'account_id':accountId,'account_balance_effect':amount,'created_at':now});final id=await tx.insert('unclaimed_money',{'fund_id':fundId,'amount':amount,'remaining':amount,'date':date.toIso8601String(),'account_id':accountId,'transaction_id':transactionId,'note':note.trim(),'created_at':now});await tx.insert('audit_log',{'entity':'unclaimed_money','entity_id':id,'action':'create','details':'amount:$amount; account:$accountId; transaction:$transactionId','created_at':now});return id;});}
Future<void> allocateUnclaimedMoney({required int id,required int memberId,required String type,required int amount})async{if(!{'share','saving_in','grant'}.contains(type)||amount<=0)throw ArgumentError('نوع یا مبلغ تخصیص معتبر نیست.');final d=await database;await d.transaction((tx)async{final rows=await tx.query('unclaimed_money',where:'id=?',whereArgs:[id],limit:1);if(rows.isEmpty)throw StateError('مورد پول بی‌صاحب پیدا نشد.');final item=rows.first;final remaining=(item['remaining'] as num).toInt();if(amount>remaining)throw StateError('مبلغ تخصیص از مانده پول بی‌صاحب بیشتر است.');final fundId=(item['fund_id'] as num).toInt();final member=await tx.query('members',where:'id=? AND fund_id=?',whereArgs:[memberId,fundId],limit:1);if(member.isEmpty)throw StateError('عضو انتخاب‌شده معتبر نیست.');final now=DateTime.now().toIso8601String();await tx.insert('transactions',{'fund_id':fundId,'member_id':memberId,'type':type,'amount':amount,'date':DateTime.now().toIso8601String(),'period':'unclaimed-allocation:$id','method':'تعیین صاحب پول بی‌صاحب','note':'تخصیص از پول بی‌صاحب شماره $id','account_id':null,'created_at':now});await tx.update('unclaimed_money',{'remaining':remaining-amount},where:'id=?',whereArgs:[id]);await tx.insert('audit_log',{'entity':'unclaimed_money','entity_id':id,'action':'allocate','details':'member:$memberId; type:$type; amount:$amount','created_at':now});});}

Future<List<Map<String,Object?>>> memberDebtBreakdown(int fundId)async{
 final d=await database;
 final byMember=<int,Map<String,Object?>>{};
 final legacyRows=await memberOutstandingLegacyLoans(fundId);
 for(final loan in legacyRows){
  final memberId=(loan['member_id'] as num?)?.toInt();
  if(memberId==null)continue;
  final item=byMember.putIfAbsent(memberId,()=>{'member_id':memberId,'name':(loan['member_name']??loan['borrower_name']??'عضو') as String,'previous':0,'active':0,'total':0});
  item['previous']=((item['previous'] as int)+((loan['remaining'] as num?)?.toInt()??0));
 }
 final activeRows=await d.rawQuery("SELECT l.member_id,m.name member_name,COALESCE(SUM(i.amount-i.paid_amount),0) active_debt FROM loans l JOIN members m ON m.id=l.member_id LEFT JOIN installments i ON i.loan_id=l.id WHERE l.fund_id=? AND l.status='active' GROUP BY l.member_id,m.name",[fundId]);
 for(final loan in activeRows){
  final memberId=(loan['member_id'] as num).toInt();
  final item=byMember.putIfAbsent(memberId,()=>{'member_id':memberId,'name':loan['member_name'] as String,'previous':0,'active':0,'total':0});
  item['active']=((item['active'] as int)+((loan['active_debt'] as num?)?.toInt()??0));
 }
 for(final item in byMember.values){
  item['total']=(item['previous'] as int)+(item['active'] as int);
 }
 final result=byMember.values.where((row)=>(row['total'] as int)>0).toList();
 result.sort((a,b)=>(a['name'] as String).compareTo(b['name'] as String));
 return result;
}

Future<Map<String,int>> fundReconciliation(int id)async{
 final d=await database;
 final t=await totals(id);
 final control=await fundControlSettings(id);
 // بدهی اعضا از یک منبع واحد و بدون دوباره‌شماری محاسبه می‌شود:
 // ریزوام‌های قبلی در اولویت‌اند و opening_loan فقط برای اعضای فاقد ریزوام استفاده می‌شود.
 final memberDebtRows=await memberDebtBreakdown(id);
 final memberDebt=memberDebtRows.fold<int>(0,(sum,row)=>sum+((row['total'] as num?)?.toInt()??0));
 final memberDebtPrevious=memberDebtRows.fold<int>(0,(sum,row)=>sum+((row['previous'] as num?)?.toInt()??0));
 final memberDebtActive=memberDebtRows.fold<int>(0,(sum,row)=>sum+((row['active'] as num?)?.toInt()??0));
 final ordinary=(await d.rawQuery("SELECT COALESCE(SUM(remaining),0) total FROM legacy_loan_records WHERE fund_id=? AND member_id IS NULL AND auxiliary_fund_id IS NULL AND ((record_kind='legacy' AND source_sheet LIKE 'شماره%' AND source_sheet NOT LIKE '%حسین زاده%' AND source_sheet NOT LIKE '%شماره4%' AND source_sheet NOT LIKE '%شماره 4%') OR record_kind='miscellaneous')",[id])).first['total'] as num;
 // مانده هر سرفصل مستقیماً از تراکنش‌های همان سرفصل محاسبه می‌شود.
 final shareTotal=(t['share']??0)+(t['opening_share']??0)-(t['share_out']??0);
 final grantTotal=(t['grant']??0)-(t['grant_out']??0);
 final shareGrant=shareTotal+grantTotal;
 final memberSaving=(t['saving_in']??0)+(t['opening_saving']??0)-(t['saving_out']??0);
 final miscellaneousLoanOutstanding=await miscellaneousLoanBalance(id);
 final saving=memberSaving;
 final ordinaryDebt=ordinary.toInt();
 final auxiliaryRowsForDebt=await auxiliaryFunds(id,includeInactive:true);
 var personalCapital=0;
 var personalOutstanding=0;
 var personalAvailable=0;
 for(final auxiliary in auxiliaryRowsForDebt){
  final auxiliaryBalance=await auxiliaryFundBalance((auxiliary['id'] as num).toInt());
  personalCapital+=auxiliaryBalance['capital']??0;
  personalOutstanding+=auxiliaryBalance['loanOutstanding']??0;
  personalAvailable+=auxiliaryBalance['balance']??auxiliaryBalance['capitalAvailable']??0;
 }
 final unclaimedLegacy=control['unclaimed_adjustment']??0; final unclaimedRows=await d.rawQuery('SELECT COALESCE(SUM(remaining),0) total FROM unclaimed_money WHERE fund_id=?',[id]); final unclaimedLedger=(unclaimedRows.first['total'] as num).toInt(); final unclaimed=unclaimedLegacy+unclaimedLedger; final acceptedShortage=control['accepted_shortage']??0;
 final miscDonation=(t['misc_donation']??t['donation']??0)-(t['misc_donation_out']??0);
 // سرمایه صندوق‌های فرعی هم در personalAvailable محاسبه می‌شود؛
 // تراکنش متناظر بانکی نباید بار دوم به سرمایه اصلی/تراز اضافه شود.
 final auxiliaryCapitalRows=await d.rawQuery("SELECT COALESCE(SUM(CASE WHEN type='adjustment_in' THEN amount WHEN type='adjustment_out' THEN -amount ELSE 0 END),0) total FROM transactions WHERE fund_id=? AND period LIKE 'auxiliary-capital:%'",[id]);
 final auxiliaryCapitalAdjustment=(auxiliaryCapitalRows.first['total'] as num).toInt();
 final adjustment=(t['adjustment_in']??0)-(t['adjustment_out']??0)-auxiliaryCapitalAdjustment;
 final pettyCash=await pettyCashSummary(id);final pettyCashBalance=pettyCash['balance']??0;
 final mainCapital=shareGrant+miscDonation+adjustment+unclaimed+pettyCashBalance;
 // Cash reconciliation: positive capital sources once, then debts and accepted shortage are subtracted.
 final formulaParts=<String,int>{
  'memberShares':shareTotal,'memberGrants':grantTotal,'miscDonations':miscDonation,
  'memberSavings':memberSaving,'auxiliaryCapital':personalCapital,
  'miscLoans':miscellaneousLoanOutstanding,'memberDebt':memberDebt,
  'ordinaryLoanDebt':ordinaryDebt,'husseinzadehBalance':personalAvailable,
  'pettyCash':pettyCashBalance,'acceptedShortage':acceptedShortage,
  'previousAcceptedShortage':0,'unclaimedMoney':unclaimed,
  'personalOutstanding':personalOutstanding,'otherAdjustments':adjustment,
 };
 final formulaDefaults=<String,int>{
  'memberShares':1,'memberGrants':1,'miscDonations':1,'memberSavings':1,
  'auxiliaryCapital':1,'miscLoans':-1,'memberDebt':-1,'ordinaryLoanDebt':-1,
  'husseinzadehBalance':0,'pettyCash':1,'acceptedShortage':-1,
  'previousAcceptedShortage':0,'unclaimedMoney':1,'personalOutstanding':-1,
  'otherAdjustments':1,
 };
 final formulaSettingsRows=await d.query('app_settings',where:'key=?',whereArgs:['fund_formula_$id'],limit:1);
 Map<String,dynamic> formulaSettings={};
 if(formulaSettingsRows.isNotEmpty){try{formulaSettings=jsonDecode(formulaSettingsRows.first['value'] as String) as Map<String,dynamic>;}catch(_){formulaSettings={};}}
 var calculated=0;
 for(final entry in formulaParts.entries){
  final setting=formulaSettings[entry.key] is Map?Map<String,dynamic>.from(formulaSettings[entry.key] as Map):<String,dynamic>{};
  final enabled=setting['enabled'] is bool?setting['enabled'] as bool:true;
  final sign=(setting['sign'] as num?)?.toInt()??formulaDefaults[entry.key]??1;
  final adjustmentValue=(setting['adjustment'] as num?)?.toInt()??0;
  if(enabled)calculated+=entry.value*sign+adjustmentValue;
 }

 final bank=await totalAccountBalance(id);
 final fundRows=await d.query('funds',columns:['petty_cash_in_bank_balance'],where:'id=?',whereArgs:[id],limit:1);
 final pettyCashIncludedInBank=fundRows.isNotEmpty&&((fundRows.first['petty_cash_in_bank_balance'] as num?)?.toInt()??0)==1;
 final reconciliationTarget=bank+(pettyCashIncludedInBank?0:pettyCashBalance);
 final auxiliaryRows=await auxiliaryFunds(id,includeInactive:true);
 var auxiliaryLoanOutstanding=0;
 for(final auxiliary in auxiliaryRows){
  final balance=await auxiliaryFundBalance((auxiliary['id'] as num).toInt());
  auxiliaryLoanOutstanding+=balance['loanOutstanding']??0;
 }
 final totalIssued=await totalLoansIssued(id);
 return {'bankBalance':bank,'pettyCashIncludedInBank':pettyCashIncludedInBank?1:0,'calculatedBalance':calculated,'difference':calculated-reconciliationTarget,'rawDifference':calculated-reconciliationTarget,'acceptedShortage':acceptedShortage,'unclaimedLedger':unclaimedLedger,'shareGrant':shareGrant,'shareTotal':shareTotal,'grantTotal':grantTotal,'totalLoansIssued':totalIssued,'mainCapital':mainCapital,'otherAdjustments':adjustment,'pettyCashBalance':pettyCashBalance,'temporaryCapital':memberSaving,'saving':saving,'memberSaving':memberSaving,'miscellaneousLoanOutstanding':miscellaneousLoanOutstanding,'memberDebt':memberDebt,'memberDebtPrevious':memberDebtPrevious,'memberDebtActive':memberDebtActive,'ordinaryLoanDebt':ordinaryDebt,'unclaimedAdjustment':unclaimed,'miscDonations':miscDonation,'personalCapital':personalCapital,'personalOutstanding':personalOutstanding,'personalAvailable':personalAvailable,'auxiliaryBalance':0,'combinedBalance':bank,'auxiliaryLoanOutstanding':auxiliaryLoanOutstanding,'auxiliaryFundCount':auxiliaryRows.length};
}

Future<List<Map<String,Object?>>> auxiliaryFunds(int fundId,{bool includeInactive=false})=>database.then((d)=>d.query('auxiliary_funds',where:'fund_id=? ${includeInactive?'':'AND active=1'}',whereArgs:[fundId],orderBy:'name'));
Future<int> addAuxiliaryFund(int fundId,String name,{int openingBalance=0})async{if(name.trim().isEmpty)throw ArgumentError('نام صندوق را وارد کنید.');final d=await database;return d.insert('auxiliary_funds',{'fund_id':fundId,'name':name.trim(),'opening_balance':openingBalance,'active':1,'created_at':DateTime.now().toIso8601String()});}
Future<void> updateAuxiliaryFund(int id,{required String name,required int openingBalance})async{if(name.trim().isEmpty)throw ArgumentError('نام صندوق را وارد کنید.');final d=await database;await d.update('auxiliary_funds',{'name':name.trim(),'opening_balance':openingBalance},where:'id=?',whereArgs:[id]);}
Future<void> archiveAuxiliaryFund(int id)async{final d=await database;final rows=await d.query('auxiliary_funds',where:'id=?',whereArgs:[id]);if(rows.isEmpty)return;await d.update('auxiliary_funds',{'active':0},where:'id=?',whereArgs:[id]);}
Future<List<Map<String,Object?>>> auxiliaryFundLedger(int id)async{final d=await database;return d.rawQuery("SELECT id,fund_id,auxiliary_fund_id,type,amount,date,date issued_at_raw,amount remaining,'[]' schedule_json,note,created_at,NULL principal,NULL borrower_name,NULL guarantor_name,NULL record_kind,NULL source_sheet FROM auxiliary_fund_transactions WHERE auxiliary_fund_id=? UNION ALL SELECT id,fund_id,auxiliary_fund_id,'legacy_loan' type,COALESCE(remaining,0) amount,issued_at_raw date,issued_at_raw,COALESCE(remaining,0),schedule_json,borrower_name note,'' created_at,principal,borrower_name,guarantor_name,record_kind,source_sheet FROM legacy_loan_records WHERE auxiliary_fund_id=? ORDER BY date DESC,id DESC",[id,id]);}
Future<void> setAuxiliaryLoanSettled(int id,{required bool settled})async{final d=await database;await d.transaction((tx)async{final rows=await tx.query('legacy_loan_records',where:'id=? AND auxiliary_fund_id IS NOT NULL AND member_id IS NULL',whereArgs:[id],limit:1);if(rows.isEmpty)throw StateError('وام صندوق متفرقه پیدا نشد.');final loan=rows.first;final remaining=(loan['remaining'] as num?)?.toInt()??0;if(settled&&remaining!=0)throw StateError('برای انتقال به وام‌های تسویه‌شده، ابتدا مانده وام باید صفر شود.');final kind=(loan['record_kind'] as String?)??'miscellaneous';final auxiliaryId=(loan['auxiliary_fund_id'] as num?)?.toInt();final auxiliaryRows=auxiliaryId==null?const <Map<String,Object?>>[]:await tx.query('auxiliary_funds',columns:['name'],where:'id=? AND fund_id=?',whereArgs:[auxiliaryId,loan['fund_id']],limit:1);final auxiliaryName=auxiliaryRows.isEmpty?'':(auxiliaryRows.first['name'] as String? ?? '');final isHusseinzadeh=auxiliaryName.contains('حسین');final nextKind=settled?'auxiliary_settled':(kind=='auxiliary_settled'?(isHusseinzadeh?'husseinzadeh':'miscellaneous'):kind);await tx.update('legacy_loan_records',{'record_kind':nextKind},where:'id=?',whereArgs:[id]);await tx.insert('audit_log',{'entity':'auxiliary_loan','entity_id':id,'action':settled?'move_to_settled':'move_to_active','details':'record_kind:$kind->$nextKind','created_at':DateTime.now().toIso8601String()});});}
Future<Map<String,int>> auxiliaryFundBalance(int id)async{
 final d=await database;
 final f=(await d.query('auxiliary_funds',where:'id=?',whereArgs:[id])).first;
 final legacyRows=(await d.rawQuery('SELECT COALESCE(SUM(principal),0) principal,COALESCE(SUM(remaining),0) remaining FROM legacy_loan_records WHERE auxiliary_fund_id=?',[id])).first;
 final legacyPrincipal=(legacyRows['principal'] as num).toInt();
 final legacyOutstanding=(legacyRows['remaining'] as num).toInt();
 final issued=(await d.rawQuery("SELECT COALESCE(SUM(amount),0) total FROM auxiliary_fund_transactions WHERE auxiliary_fund_id=? AND type='loan_given'",[id])).first['total'] as num;
 final repaid=(await d.rawQuery("SELECT COALESCE(SUM(amount),0) total FROM auxiliary_fund_transactions WHERE auxiliary_fund_id=? AND type='loan_payment'",[id])).first['total'] as num;
 final opening=(f['opening_balance'] as num).toInt();
 final capitalIn=(await d.rawQuery("SELECT COALESCE(SUM(amount),0) total FROM auxiliary_fund_transactions WHERE auxiliary_fund_id=? AND type='capital_in'",[id])).first['total'] as num;
 final capitalOut=(await d.rawQuery("SELECT COALESCE(SUM(amount),0) total FROM auxiliary_fund_transactions WHERE auxiliary_fund_id=? AND type='capital_out'",[id])).first['total'] as num;
 // حسين‌زاده's original 57.5m capital was imported into app_settings, not opening_balance.
 // Display it here without creating a second main-bank transaction.
 final fundId=(f['fund_id'] as num).toInt();
 var legacyCapital=0;
 if(((f['name'] as String?)??'').contains('حسین')){
  final rows=await d.query('app_settings',columns:['value'],where:'key=?',whereArgs:['legacy_hz_capital_$fundId'],limit:1);
  if(rows.isNotEmpty)legacyCapital=int.tryParse(rows.first['value'] as String? ?? '')??0;
 }
 final capital=opening+capitalIn.toInt()-capitalOut.toInt()+legacyCapital;
 final loanOutstanding=legacyOutstanding+issued.toInt()-repaid.toInt();
 // مانده حسابداری صندوق فرعی می‌تواند منفی شود؛ اصل سرمایه مستقل و ثابت می‌ماند.
 final balance=capital-loanOutstanding;
 final income=(await d.rawQuery("SELECT COALESCE(SUM(amount),0) total FROM auxiliary_fund_transactions WHERE auxiliary_fund_id=? AND type='income'",[id])).first['total'] as num;
 final expenses=(await d.rawQuery("SELECT COALESCE(SUM(amount),0) total FROM auxiliary_fund_transactions WHERE auxiliary_fund_id=? AND type='expense'",[id])).first['total'] as num;
 return {
  'opening':opening,'capital':capital,'capitalIn':capitalIn.toInt(),'capitalOut':capitalOut.toInt(),'income':income.toInt(),'expenses':expenses.toInt(),
  'loanIssued':issued.toInt()+legacyPrincipal,
  'loanRepaid':repaid.toInt()+(legacyPrincipal-legacyOutstanding).clamp(0,legacyPrincipal),
  'loanOutstanding':loanOutstanding,
  'capitalAvailable':balance,
  'balance':balance,
 };
}
Future<void> adjustAuxiliaryCapital({required int fundId,required int auxiliaryFundId,required String type,required int amount,required DateTime date,String note='',int? accountId})async{
 if(!{'capital_in','capital_out'}.contains(type)||amount<=0)throw ArgumentError('نوع یا مبلغ تغییر سرمایه معتبر نیست.');
 final d=await database;
 await d.transaction((tx)async{
  final auxRows=await tx.query('auxiliary_funds',where:'id=? AND fund_id=?',whereArgs:[auxiliaryFundId,fundId],limit:1);
  if(auxRows.isEmpty)throw StateError('صندوق متفرقه پیدا نشد.');
  // تغییر اصل سرمایه فقط از مسیر ثبت سرمایه انجام می‌شود؛ پرداخت وام و وصول قسط
  // موجودی حسابداری را تغییر می‌دهد، نه اصل سرمایه را.
  final accounts=await tx.query('fund_accounts',where:'fund_id=? AND active=1',whereArgs:[fundId],orderBy:'is_default DESC,id',limit:1);
  if(accounts.isEmpty)throw StateError('حساب بانکی فعال برای صندوق پیدا نشد.');
  // تغییر سرمایه صندوق فرعی یک ثبت دفتری است و موجودی حساب بانکی را تغییر نمی‌دهد.
  final selectedAccountId=accountId??(accounts.first['id'] as int);
  final auxTxn=await tx.insert('auxiliary_fund_transactions',{'fund_id':fundId,'auxiliary_fund_id':auxiliaryFundId,'type':type,'amount':amount,'date':date.toIso8601String(),'note':note.trim(),'account_id':selectedAccountId,'created_at':DateTime.now().toIso8601String()});
  await tx.insert('transactions',{'fund_id':fundId,'member_id':null,'type':type=='capital_in'?'adjustment_in':'adjustment_out','amount':amount,'date':date.toIso8601String(),'period':'auxiliary-capital:$auxiliaryFundId','method':'سرمایه صندوق متفرقه','note':'${type=='capital_in'?'افزایش':'برداشت'} اصل سرمایه ${auxRows.first['name']} • ${note.trim()}','account_id':selectedAccountId,'created_at':DateTime.now().toIso8601String()});
  await tx.insert('audit_log',{'entity':'auxiliary_fund','entity_id':auxiliaryFundId,'action':type,'details':'amount:$amount • transaction:$auxTxn • note:$note','created_at':DateTime.now().toIso8601String()});
 });
}
Future<void> deleteAuxiliaryCapitalEntry({required int fundId,required int auxiliaryFundId,required int transactionId})async{
 final d=await database;
 await d.transaction((tx)async{
  final rows=await tx.query('auxiliary_fund_transactions',where:"id=? AND fund_id=? AND auxiliary_fund_id=? AND type IN ('capital_in','capital_out')",whereArgs:[transactionId,fundId,auxiliaryFundId],limit:1);
  if(rows.isEmpty)throw StateError('ثبت سرمایه برای حذف پیدا نشد.');
  final entry=rows.first;
  final type=entry['type'] as String;
  final mainType=type=='capital_in'?'adjustment_in':'adjustment_out';
  final amount=(entry['amount'] as num).toInt();
  final date=entry['date'] as String;
  final linked=await tx.query('transactions',where:'fund_id=? AND type=? AND amount=? AND date=? AND period=?',whereArgs:[fundId,mainType,amount,date,'auxiliary-capital:$auxiliaryFundId'],orderBy:'id',limit:1);
  if(linked.isNotEmpty)await tx.delete('transactions',where:'id=?',whereArgs:[linked.first['id']]);
  await tx.delete('auxiliary_fund_transactions',where:'id=?',whereArgs:[transactionId]);
  await tx.insert('audit_log',{'entity':'auxiliary_fund','entity_id':auxiliaryFundId,'action':'delete_capital_entry','details':'transaction:$transactionId • amount:$amount • type:$type','created_at':DateTime.now().toIso8601String()});
 });
}
Future<void> setFundShareRate(int fundId,int amount,DateTime effectiveFrom)async{
 if(amount<0)throw ArgumentError('مبلغ سهم نمی‌تواند منفی باشد.');
 final d=await database;final date=DateTime(effectiveFrom.year,effectiveFrom.month,effectiveFrom.day).toIso8601String();
 await d.transaction((tx)async{
  await tx.update('funds',{'share_amount':amount,'share_effective_from':date},where:'id=?',whereArgs:[fundId]);
  await tx.insert('fund_share_rates',{'fund_id':fundId,'amount':amount,'effective_from':date,'created_at':DateTime.now().toIso8601String()},conflictAlgorithm:ConflictAlgorithm.replace);
 });
}
Future<int> shareAmountForDate(int fundId,DateTime date)async{
 final d=await database;final rows=await d.query('fund_share_rates',where:'fund_id=? AND effective_from<=?',whereArgs:[fundId,date.toIso8601String()],orderBy:'effective_from DESC,id DESC',limit:1);
 if(rows.isNotEmpty)return (rows.first['amount'] as num).toInt();
 final funds=await d.query('funds',columns:['share_amount'],where:'id=?',whereArgs:[fundId],limit:1);
 return funds.isEmpty?0:(funds.first['share_amount'] as num?)?.toInt()??0;
}
Future<void> payAuxiliaryLegacyLoan(int id,int amount,DateTime date,{int? accountId})async{
 final d=await database;
 await d.transaction((tx)async{
  final rows=await tx.query('legacy_loan_records',where:'id=? AND auxiliary_fund_id IS NOT NULL',whereArgs:[id],limit:1);
  if(rows.isEmpty)throw StateError('وام صندوق متفرقه پیدا نشد.');
  final loan=rows.first;final remaining=(loan['remaining'] as num?)?.toInt()??0;
  if(amount<=0||amount>remaining)throw ArgumentError('مبلغ پرداخت باید بیشتر از صفر و حداکثر برابر مانده وام باشد.');
  final auxiliaryId=(loan['auxiliary_fund_id'] as num).toInt();var scheduleJson=loan['schedule_json'] as String?;
  try{
   final decoded=jsonDecode(scheduleJson??'[]');
   if(decoded is List){
    final schedule=decoded.map((e)=>e is Map?Map<String,dynamic>.from(e):<String,dynamic>{}).toList();var left=amount;
    for(final item in schedule){
     int number(dynamic value){if(value is Map&&value['cached']!=null)return number(value['cached']);if(value is num)return value.toInt();var raw=value?.toString()??'';const fa='۰۱۲۳۴۵۶۷۸۹',ar='٠١٢٣٤٥٦٧٨٩',en='0123456789';for(var i=0;i<10;i++){raw=raw.replaceAll(fa[i],en[i]).replaceAll(ar[i],en[i]);}return int.tryParse(raw.replaceAll(',','').replaceAll('٬','').replaceAll(' ',''))??0;}
     final factor=item['unit']=='toman'?1:1000,full=number(item['amount'])*factor;final paid=(item['paid_amount'] as num?)?.toInt()??(item['paid']==null?0:full);final open=(full-paid).clamp(0,1<<60).toInt();if(open<=0||left<=0)continue;final now=left<open?left:open;item['paid_amount']=paid+now;if(paid+now>=full)item['paid']=date.toIso8601String();left-=now;
    }
    scheduleJson=jsonEncode(schedule);
   }
  }catch(_){}
  await tx.update('legacy_loan_records',{'remaining':remaining-amount,'schedule_json':scheduleJson,if(remaining-amount==0)'record_kind':'auxiliary_settled'},where:'id=?',whereArgs:[id]);
  final accounts=await tx.query('fund_accounts',where:'fund_id=? AND active=1',whereArgs:[loan['fund_id']],orderBy:'is_default DESC,id',limit:1);if(accounts.isEmpty)throw StateError('حساب بانکی فعال برای صندوق تعریف نشده است.');
  final resolvedAccount=accountId??(accounts.first['id'] as int);
  await tx.insert('auxiliary_fund_transactions',{'fund_id':loan['fund_id'],'auxiliary_fund_id':auxiliaryId,'legacy_loan_id':id,'type':'legacy_loan_payment','amount':amount,'date':date.toIso8601String(),'note':'بازپرداخت وام ${loan['borrower_name']??''}','account_id':resolvedAccount,'created_at':DateTime.now().toIso8601String()});
  await tx.rawUpdate('UPDATE fund_accounts SET current_balance=current_balance+? WHERE id=? AND fund_id=?',[amount,resolvedAccount,loan['fund_id']]);await tx.insert('transactions',{'fund_id':loan['fund_id'],'member_id':null,'type':'loan_payment','amount':amount,'date':date.toIso8601String(),'period':'auxiliary-legacy-loan:$id:payment:${DateTime.now().microsecondsSinceEpoch}','method':'بازپرداخت وام صندوق متفرقه','note':'بازپرداخت وام ${loan['borrower_name']??''}','account_id':resolvedAccount,'account_balance_effect':amount,'created_at':DateTime.now().toIso8601String()});
  await tx.insert('audit_log',{'entity':'auxiliary_loan','entity_id':id,'action':'payment','details':'$amount • remaining:${remaining-amount}','created_at':DateTime.now().toIso8601String()});
 });
}
Future<void> deleteAuxiliaryLegacyLoanPayment({required int transactionId,required bool affectAccountBalance})async{
 final db=await database;
 await db.transaction((tx)async{
  final rows=await tx.query('auxiliary_fund_transactions',where:"id=? AND type='legacy_loan_payment' AND legacy_loan_id IS NOT NULL",whereArgs:[transactionId],limit:1);
  if(rows.isEmpty)throw StateError('سابقه پرداخت وام صندوق متفرقه پیدا نشد.');
  final p=rows.first;final loanId=(p['legacy_loan_id'] as num).toInt();final amount=(p['amount'] as num).toInt();final accountId=(p['account_id'] as num?)?.toInt();
  final loans=await tx.query('legacy_loan_records',where:'id=? AND auxiliary_fund_id IS NOT NULL',whereArgs:[loanId],limit:1);if(loans.isEmpty)throw StateError('وام صندوق متفرقه پیدا نشد.');
  final loan=loans.first;final fundId=(loan['fund_id'] as num).toInt();
  if(affectAccountBalance&&accountId!=null)await tx.rawUpdate('UPDATE fund_accounts SET current_balance=current_balance-? WHERE id=? AND fund_id=?',[amount,accountId,fundId]);
  final linked=await tx.query('transactions',where:"fund_id=? AND type='loan_payment' AND amount=? AND date=? AND period LIKE ?",whereArgs:[fundId,amount,p['date'],'auxiliary-legacy-loan:$loanId:payment:%'],orderBy:'id DESC',limit:1);
  if(linked.isNotEmpty){if(affectAccountBalance)await tx.delete('transactions',where:'id=?',whereArgs:[linked.first['id']]);else await tx.update('transactions',{'account_balance_effect':0},where:'id=?',whereArgs:[linked.first['id']]);}
  await tx.delete('auxiliary_fund_transactions',where:'id=?',whereArgs:[transactionId]);
  final payments=await tx.query('auxiliary_fund_transactions',where:"legacy_loan_id=? AND type='legacy_loan_payment'",whereArgs:[loanId],orderBy:'date,id');
  var schedule=jsonDecode((loan['schedule_json'] as String?)??'[]');if(schedule is List){schedule=schedule.map((e)=>e is Map?Map<String,dynamic>.from(e):<String,dynamic>{}).toList();int n(dynamic v){if(v is num)return v.toInt();return int.tryParse(v?.toString()??'')??0;}final paid=List<int>.filled(schedule.length,0);final dates=List<String?>.filled(schedule.length,null);for(final pay in payments){var left=(pay['amount'] as num).toInt();for(var i=0;i<schedule.length&&left>0;i++){final item=schedule[i];final full=n(item['amount'])*(item['unit']=='toman'?1:1000);final open=full-paid[i];if(open<=0)continue;final take=left<open?left:open;paid[i]+=take;left-=take;if(paid[i]>=full)dates[i]=(pay['date']??'').toString();}}for(var i=0;i<schedule.length;i++){final item=schedule[i];final full=n(item['amount'])*(item['unit']=='toman'?1:1000);item['paid_amount']=paid[i];item['paid']=paid[i]>=full&&paid[i]>0?(dates[i]??''):'';}await tx.update('legacy_loan_records',{'remaining':((loan['remaining'] as num?)?.toInt()??0)+amount,'schedule_json':jsonEncode(schedule)},where:'id=?',whereArgs:[loanId]);}
  await tx.insert('audit_log',{'entity':'auxiliary_loan_payment','entity_id':transactionId,'action':'delete','details':'amount:$amount • accountBalance:$affectAccountBalance','created_at':DateTime.now().toIso8601String()});
 });
}
Future<void> updateAuxiliaryLegacyLoanPayment({required int transactionId,required int amount,required DateTime date,int? accountId,required bool affectAccountBalance})async{
 if(amount<=0)throw ArgumentError('مبلغ پرداخت باید بیشتر از صفر باشد.');
 final d=await database;
 await d.transaction((tx)async{
  final rows=await tx.query('auxiliary_fund_transactions',where:"id=? AND type='legacy_loan_payment' AND legacy_loan_id IS NOT NULL",whereArgs:[transactionId],limit:1);
  if(rows.isEmpty)throw StateError('سابقه بازپرداخت وام صندوق متفرقه پیدا نشد.');
  final old=rows.first;final loanId=(old['legacy_loan_id'] as num).toInt();final oldAmount=(old['amount'] as num).toInt();final delta=amount-oldAmount;
  final loans=await tx.query('legacy_loan_records',where:'id=? AND auxiliary_fund_id IS NOT NULL',whereArgs:[loanId],limit:1);if(loans.isEmpty)throw StateError('وام صندوق متفرقه پیدا نشد.');
  final loan=loans.first;final remaining=(loan['remaining'] as num?)?.toInt()??0;if(remaining-delta<0)throw ArgumentError('اصلاح مبلغ از مانده وام بیشتر است.');
  final oldAccount=(old['account_id'] as num?)?.toInt();final newAccount=accountId??oldAccount;final fundId=(loan['fund_id'] as num).toInt();
  final accounts=await tx.query('fund_accounts',where:'id=? AND fund_id=? AND active=1',whereArgs:[newAccount,fundId],limit:1);if(accounts.isEmpty)throw StateError('حساب انتخاب‌شده معتبر نیست.');
  if(affectAccountBalance){if(oldAccount!=null)await tx.rawUpdate('UPDATE fund_accounts SET current_balance=current_balance-? WHERE id=? AND fund_id=?',[oldAmount,oldAccount,fundId]);await tx.rawUpdate('UPDATE fund_accounts SET current_balance=current_balance+? WHERE id=? AND fund_id=?',[amount,newAccount,fundId]);}
  await tx.update('auxiliary_fund_transactions',{'amount':amount,'date':date.toIso8601String(),'account_id':newAccount},where:'id=?',whereArgs:[transactionId]);
  final linked=await tx.query('transactions',where:"period LIKE ? AND type='loan_payment' AND amount=? AND date=?",whereArgs:['auxiliary-legacy-loan:$loanId:payment:%',oldAmount,old['date']],orderBy:'id DESC',limit:1);
  if(linked.isNotEmpty){final t=linked.first;await tx.update('transactions',{'amount':amount,'date':date.toIso8601String(),'account_id':affectAccountBalance?newAccount:(t['account_id'] as num?)?.toInt(),'account_balance_effect':affectAccountBalance?amount:(t['account_balance_effect'] as num?)?.toInt()??0},where:'id=?',whereArgs:[t['id']]);}
  var schedule=jsonDecode((loan['schedule_json'] as String?)??'[]');if(schedule is List){schedule=schedule.map((e)=>e is Map?Map<String,dynamic>.from(e):<String,dynamic>{}).toList();int n(dynamic v){if(v is Map&&v['cached']!=null)return n(v['cached']);if(v is num)return v.toInt();var s=v?.toString()??'';const fa='۰۱۲۳۴۵۶۷۸۹',ar='٠١٢٣٤٥٦٧٨٩',en='0123456789';for(var i=0;i<10;i++){s=s.replaceAll(fa[i],en[i]).replaceAll(ar[i],en[i]);}return int.tryParse(s.replaceAll(',','').replaceAll('٬','').replaceAll(' ',''))??0;}
   final paid=List<int>.filled(schedule.length,0);final dates=List<String?>.filled(schedule.length,null);final payments=await tx.query('auxiliary_fund_transactions',where:"legacy_loan_id=? AND type='legacy_loan_payment'",whereArgs:[loanId],orderBy:'date,id');for(final p in payments){var left=(p['amount'] as num).toInt();for(var i=0;i<schedule.length&&left>0;i++){final item=schedule[i];final full=n(item['amount'])*(item['unit']=='toman'?1:1000);final open=full-paid[i];if(open<=0)continue;final take=left<open?left:open;paid[i]+=take;left-=take;if(paid[i]>=full)dates[i]=(p['date']??'').toString();}}for(var i=0;i<schedule.length;i++){final item=schedule[i];final full=n(item['amount'])*(item['unit']=='toman'?1:1000);item['paid_amount']=paid[i];item['paid']=paid[i]>=full&&paid[i]>0?(dates[i]??''):'';}await tx.update('legacy_loan_records',{'remaining':remaining-delta,'schedule_json':jsonEncode(schedule),if(remaining-delta==0)'record_kind':'auxiliary_settled'},where:'id=?',whereArgs:[loanId]);}
  await tx.insert('audit_log',{'entity':'auxiliary_loan_payment','entity_id':transactionId,'action':'edit','details':'old:$oldAmount • new:$amount • delta:$delta • accountBalance:$affectAccountBalance','created_at':DateTime.now().toIso8601String()});
 });
}
Future<void> deleteAuxiliaryFundTransaction({required int fundId,required int auxiliaryFundId,required int transactionId})async{
 final d=await database;
 await d.transaction((tx)async{
  final rows=await tx.query('auxiliary_fund_transactions',where:'id=? AND fund_id=? AND auxiliary_fund_id=? AND type IN (?,?)',whereArgs:[transactionId,fundId,auxiliaryFundId,'loan_given','loan_payment'],limit:1);
  if(rows.isEmpty)throw StateError('ثبت وام متفرقه برای حذف پیدا نشد.');
  final entry=rows.first;
  final type=entry['type'] as String;
  final amount=(entry['amount'] as num).toInt();
  final date=entry['date'] as String;
  final note=(entry['note'] as String?)??'';
  final mainNote='${type=='loan_given'?'پرداخت':'بازپرداخت'} وام متفرقه • ${note.trim()}';
  final linked=await tx.query('transactions',where:'fund_id=? AND type=? AND amount=? AND date=? AND period=? AND note=?',whereArgs:[fundId,type,amount,date,'aux-loan:$auxiliaryFundId',mainNote],orderBy:'id',limit:1);
  if(linked.isNotEmpty){
   await tx.insert('audit_log',{'entity':'transaction','entity_id':linked.first['id'],'action':'delete_auxiliary_loan_entry','details':'auxiliary:$auxiliaryFundId • amount:$amount • type:$type','created_at':DateTime.now().toIso8601String()});
   await tx.delete('transactions',where:'id=?',whereArgs:[linked.first['id']]);
  }
  await tx.insert('audit_log',{'entity':'auxiliary_fund','entity_id':auxiliaryFundId,'action':'delete_loan_entry','details':'transaction:$transactionId • amount:$amount • type:$type • $note','created_at':DateTime.now().toIso8601String()});
  await tx.delete('auxiliary_fund_transactions',where:'id=?',whereArgs:[transactionId]);
 });
}

Future<int> addAuxiliaryFundTransaction({required int fundId,required int auxiliaryFundId,required String type,required int amount,required DateTime date,String note='',int? accountId})async{
 if(!{'loan_given','loan_payment'}.contains(type)||amount<=0)throw ArgumentError('نوع یا مبلغ تراکنش معتبر نیست.');
 final d=await database;
 return d.transaction((tx)async{
  final accounts=await tx.query('fund_accounts',where:'fund_id=? AND active=1',whereArgs:[fundId],orderBy:'is_default DESC,id',limit:1);
   if(accounts.isEmpty)throw StateError('حساب بانکی فعال برای صندوق تعریف نشده است.');
   final resolvedAccount=accountId??(accounts.first['id'] as int);
   final auxId=await tx.insert('auxiliary_fund_transactions',{'fund_id':fundId,'auxiliary_fund_id':auxiliaryFundId,'type':type,'amount':amount,'date':date.toIso8601String(),'note':note.trim(),'account_id':resolvedAccount,'created_at':DateTime.now().toIso8601String()});
   final effect=type=='loan_payment'?amount:-amount;await tx.rawUpdate('UPDATE fund_accounts SET current_balance=current_balance+? WHERE id=? AND fund_id=?',[effect,resolvedAccount,fundId]);
   await tx.insert('transactions',{'fund_id':fundId,'member_id':null,'type':type,'amount':amount,'date':date.toIso8601String(),'period':'aux-loan:$auxiliaryFundId','method':'نقدی','note':'${type=='loan_given'?'پرداخت':'بازپرداخت'} وام متفرقه • ${note.trim()}','account_id':resolvedAccount,'account_balance_effect':effect,'created_at':DateTime.now().toIso8601String()});
   return auxId;
 });
}

Future<List<Map<String,Object?>>> miscellaneousLoans(int fundId)async{
 final d=await database;
 return d.rawQuery('SELECT l.*,COALESCE(SUM(p.amount),0) repaid,l.principal-COALESCE(SUM(p.amount),0) remaining FROM miscellaneous_loans l LEFT JOIN miscellaneous_loan_payments p ON p.loan_id=l.id WHERE l.fund_id=? GROUP BY l.id ORDER BY l.received_date DESC,l.id DESC',[fundId]);
}
Future<List<Map<String,Object?>>> miscellaneousLoanPayments(int loanId)async{
 final d=await database;
 return d.query('miscellaneous_loan_payments',where:'loan_id=?',whereArgs:[loanId],orderBy:'date DESC,id DESC');
}
Future<int> miscellaneousLoanBalance(int fundId)async{
 final d=await database;
 final row=(await d.rawQuery('SELECT COALESCE(SUM(l.principal-COALESCE(p.total,0)),0) total FROM miscellaneous_loans l LEFT JOIN (SELECT loan_id,SUM(amount) total FROM miscellaneous_loan_payments GROUP BY loan_id) p ON p.loan_id=l.id WHERE l.fund_id=?',[fundId])).first;
 return (row['total'] as num).toInt();
}
Future<int> addMiscellaneousLoan({required int fundId,required String lenderName,required int principal,required DateTime receivedDate,String note='',int? accountId})async{
 if(lenderName.trim().isEmpty||principal<=0)throw ArgumentError('نام قرض‌دهنده و مبلغ معتبر الزامی است.');
 final d=await database;final account=accountId??await defaultAccountId(fundId);
 return d.transaction((tx)async{
  final accountRows=await tx.query('fund_accounts',where:'id=? AND fund_id=? AND active=1',whereArgs:[account,fundId],limit:1);if(accountRows.isEmpty)throw StateError('حساب انتخاب‌شده معتبر نیست.');final id=await tx.insert('miscellaneous_loans',{'fund_id':fundId,'account_id':account,'lender_name':lenderName.trim(),'principal':principal,'received_date':receivedDate.toIso8601String(),'note':note.trim(),'created_at':DateTime.now().toIso8601String()});await tx.rawUpdate('UPDATE fund_accounts SET current_balance=current_balance+? WHERE id=? AND fund_id=?',[principal,account,fundId]);
  await tx.insert('audit_log',{'entity':'misc_loan','entity_id':id,'action':'create','details':'دریافت '+principal.toString()+' از '+lenderName.trim(),'created_at':DateTime.now().toIso8601String()});
  return id;
 });
}
Future<void> updateMiscellaneousLoan({required int id,required String lenderName,required int principal,required DateTime receivedDate,String note='',int? accountId})async{
 if(lenderName.trim().isEmpty||principal<=0)throw ArgumentError('نام قرض‌دهنده و مبلغ معتبر الزامی است.');
 final d=await database;
 await d.transaction((tx)async{
  final paid=(await tx.rawQuery('SELECT COALESCE(SUM(amount),0) total FROM miscellaneous_loan_payments WHERE loan_id=?',[id])).first['total'] as num;
  if(principal<paid.toInt())throw StateError('اصل قرض نمی‌تواند از مجموع بازپرداخت‌های ثبت‌شده کمتر باشد.');
  final oldRows=await tx.query('miscellaneous_loans',where:'id=?',whereArgs:[id],limit:1);if(oldRows.isEmpty)return;final old=oldRows.first;final oldPrincipal=(old['principal'] as num).toInt();final oldAccount=(old['account_id'] as num).toInt();final newAccount=accountId??oldAccount;final accountRows=await tx.query('fund_accounts',where:'id=? AND fund_id=? AND active=1',whereArgs:[newAccount,old['fund_id']],limit:1);if(accountRows.isEmpty)throw StateError('حساب انتخاب‌شده معتبر نیست.');await tx.rawUpdate('UPDATE fund_accounts SET current_balance=current_balance-? WHERE id=? AND fund_id=?',[oldPrincipal,oldAccount,old['fund_id']]);await tx.rawUpdate('UPDATE fund_accounts SET current_balance=current_balance+? WHERE id=? AND fund_id=?',[principal,newAccount,old['fund_id']]);await tx.update('miscellaneous_loans',{'lender_name':lenderName.trim(),'principal':principal,'received_date':receivedDate.toIso8601String(),'note':note.trim(),'account_id':newAccount},where:'id=?',whereArgs:[id]);
  await tx.insert('audit_log',{'entity':'misc_loan','entity_id':id,'action':'update','details':'ویرایش قرض: اصل '+principal.toString()+' • '+lenderName.trim(),'created_at':DateTime.now().toIso8601String()});
 });
}
Future<void> deleteMiscellaneousLoan(int id)async{
 final d=await database;
 await d.transaction((tx)async{
  final rows=await tx.query('miscellaneous_loans',where:'id=?',whereArgs:[id],limit:1);
  if(rows.isEmpty)return;
  await tx.insert('audit_log',{'entity':'misc_loan','entity_id':id,'action':'delete','details':'حذف قرض '+rows.first['lender_name'].toString()+' • اصل '+rows.first['principal'].toString(),'created_at':DateTime.now().toIso8601String()});
  await tx.delete('miscellaneous_loans',where:'id=?',whereArgs:[id]);
 });
}
Future<int> addMiscellaneousLoanPayment({required int loanId,required int amount,required DateTime date,String note='',int? accountId})async{
 if(amount<=0)throw ArgumentError('مبلغ بازپرداخت باید بیشتر از صفر باشد.');
 final d=await database;
 return d.transaction((tx)async{
  final loans=await tx.query('miscellaneous_loans',where:'id=?',whereArgs:[loanId],limit:1);
  if(loans.isEmpty)throw StateError('قرض موردنظر پیدا نشد.');
  final paid=(await tx.rawQuery('SELECT COALESCE(SUM(amount),0) total FROM miscellaneous_loan_payments WHERE loan_id=?',[loanId])).first['total'] as num;
  final remaining=(loans.first['principal'] as num).toInt()-paid.toInt();
  if(amount>remaining)throw StateError('مبلغ بازپرداخت از مانده بدهی بیشتر است.');
  final accounts=await tx.query('fund_accounts',where:'fund_id=? AND active=1',whereArgs:[loans.first['fund_id']],orderBy:'is_default DESC,id',limit:1);
  if(accounts.isEmpty)throw StateError('حساب بانکی فعال برای صندوق تعریف نشده است.');
  final resolved=accountId??(accounts.first['id'] as int);
  final accountRows=await tx.query('fund_accounts',where:'id=? AND fund_id=? AND active=1',whereArgs:[resolved,loans.first['fund_id']],limit:1);if(accountRows.isEmpty)throw StateError('حساب انتخاب‌شده معتبر نیست.');final id=await tx.insert('miscellaneous_loan_payments',{'loan_id':loanId,'account_id':resolved,'amount':amount,'date':date.toIso8601String(),'note':note.trim(),'created_at':DateTime.now().toIso8601String()});await tx.rawUpdate('UPDATE fund_accounts SET current_balance=current_balance-? WHERE id=? AND fund_id=?',[amount,resolved,loans.first['fund_id']]);
  await tx.insert('audit_log',{'entity':'misc_loan_payment','entity_id':id,'action':'create','details':'بازپرداخت قرض شماره '+loanId.toString()+' • '+amount.toString(),'created_at':DateTime.now().toIso8601String()});
  return id;
 });
}
Future<void> updateMiscellaneousLoanPayment({required int id,required int amount,required DateTime date,String note='',int? accountId})async{
 if(amount<=0)throw ArgumentError('مبلغ بازپرداخت باید بیشتر از صفر باشد.');
 final d=await database;
 await d.transaction((tx)async{
  final rows=await tx.query('miscellaneous_loan_payments',where:'id=?',whereArgs:[id],limit:1);
  if(rows.isEmpty)return;
  final loanId=(rows.first['loan_id'] as num).toInt();
  final paid=(await tx.rawQuery('SELECT COALESCE(SUM(amount),0) total FROM miscellaneous_loan_payments WHERE loan_id=? AND id<>?',[loanId,id])).first['total'] as num;
  final loan=(await tx.query('miscellaneous_loans',where:'id=?',whereArgs:[loanId],limit:1)).first;
  if(amount>(loan['principal'] as num).toInt()-paid.toInt())throw StateError('مبلغ بازپرداخت از مانده بدهی بیشتر است.');
  final oldPayment=rows.first;final oldAmount=(oldPayment['amount'] as num).toInt();final oldAccount=(oldPayment['account_id'] as num).toInt();final newAccount=accountId??oldAccount;final fundId=(loan['fund_id'] as num).toInt();final accountRows=await tx.query('fund_accounts',where:'id=? AND fund_id=? AND active=1',whereArgs:[newAccount,fundId],limit:1);if(accountRows.isEmpty)throw StateError('حساب انتخاب‌شده معتبر نیست.');await tx.rawUpdate('UPDATE fund_accounts SET current_balance=current_balance+? WHERE id=? AND fund_id=?',[oldAmount,oldAccount,fundId]);await tx.rawUpdate('UPDATE fund_accounts SET current_balance=current_balance-? WHERE id=? AND fund_id=?',[amount,newAccount,fundId]);await tx.update('miscellaneous_loan_payments',{'amount':amount,'date':date.toIso8601String(),'note':note.trim(),'account_id':newAccount},where:'id=?',whereArgs:[id]);
  await tx.insert('audit_log',{'entity':'misc_loan_payment','entity_id':id,'action':'update','details':'ویرایش بازپرداخت قرض شماره '+loanId.toString()+' • '+amount.toString(),'created_at':DateTime.now().toIso8601String()});
 });
}
Future<void> deleteMiscellaneousLoanPayment(int id,{bool affectAccountBalance=true})async{
 final d=await database;
 await d.transaction((tx)async{
  final rows=await tx.query('miscellaneous_loan_payments',where:'id=?',whereArgs:[id],limit:1);
  if(rows.isEmpty)return;
  await tx.insert('audit_log',{'entity':'misc_loan_payment','entity_id':id,'action':'delete','details':'حذف بازپرداخت قرض شماره '+rows.first['loan_id'].toString()+' • '+rows.first['amount'].toString()+' • accountBalance:$affectAccountBalance','created_at':DateTime.now().toIso8601String()});
  final payment=rows.first;final loanRows=await tx.query('miscellaneous_loans',where:'id=?',whereArgs:[payment['loan_id']],limit:1);if(loanRows.isNotEmpty){final fundId=(loanRows.first['fund_id'] as num).toInt();if(affectAccountBalance)await tx.rawUpdate('UPDATE fund_accounts SET current_balance=current_balance+? WHERE id=? AND fund_id=?',[(payment['amount'] as num).toInt(),payment['account_id'],fundId]);}await tx.delete('miscellaneous_loan_payments',where:'id=?',whereArgs:[id]);
 });
}
Future<int> addFund(String name,String description,String currency)async{final d=await database;final id=await d.insert('funds',{'name':name,'description':description,'currency':currency,'start_date':DateTime.now().toIso8601String()});await d.insert('fund_accounts',{'fund_id':id,'name':'حساب پیش‌فرض','opening_balance':0,'is_default':1,'active':1,'created_at':DateTime.now().toIso8601String()});return id;}
Future<int> updateFund(int id,Map<String,Object?> values)=>database.then((d)=>d.update('funds',values,where:'id=?',whereArgs:[id]));
Future<int> archiveFund(int id)=>database.then((d)=>d.update('funds',{'archived':1},where:'id=?',whereArgs:[id]));
Future<int> addMember(int fundId,String name,String phone,String note)=>(database).then((d)=>d.insert('members',{'fund_id':fundId,'code':'SY-${DateTime.now().microsecondsSinceEpoch}','name':name,'phone':phone,'note':note,'joined_at':DateTime.now().toIso8601String()}));
Future<int> updateMember(int id,Map<String,Object?> values)=>database.then((d)=>d.update('members',values,where:'id=?',whereArgs:[id]));

Future<Map<String,int>> memberExitPreview(int fundId,int memberId)async{
 final d=await database;
 final rows=await d.query('members',where:'id=? AND fund_id=?',whereArgs:[memberId,fundId],limit:1);
 if(rows.isEmpty)throw StateError('عضو پیدا نشد.');
 final sums=(await d.rawQuery("SELECT COALESCE(SUM(CASE WHEN type IN ('share','opening_share') THEN amount WHEN type='share_out' THEN -amount ELSE 0 END),0) share_balance,COALESCE(SUM(CASE WHEN type IN ('opening_saving','saving_in') THEN amount WHEN type='saving_out' THEN -amount ELSE 0 END),0) saving_balance,COALESCE(SUM(CASE WHEN type='grant' THEN amount WHEN type='grant_out' THEN -amount ELSE 0 END),0) grant_balance FROM transactions WHERE fund_id=? AND member_id=?",[fundId,memberId])).first;
 final current=(await d.rawQuery("SELECT COALESCE(SUM(i.amount-i.paid_amount),0) total FROM loans l LEFT JOIN installments i ON i.loan_id=l.id WHERE l.fund_id=? AND l.member_id=?",[fundId,memberId])).first['total'] as num;
 final legacy=(await d.rawQuery('SELECT COALESCE(SUM(CASE WHEN remaining>0 THEN remaining ELSE 0 END),0) total FROM legacy_loan_records WHERE fund_id=? AND member_id=?',[fundId,memberId])).first['total'] as num;
 int positive(dynamic value)=>(value as num).toInt().clamp(0,1<<60).toInt();
 return {'share':positive(sums['share_balance']),'saving':positive(sums['saving_balance']),'grant':positive(sums['grant_balance']),'current_debt':positive(current),'legacy_debt':positive(legacy)};
}
Future<Map<String,int>> exitMember(int fundId,int memberId,{DateTime? date,String note='',int? accountId})async{
 final d=await database;
 return d.transaction((tx)async{
  final members=await tx.query('members',where:'id=? AND fund_id=?',whereArgs:[memberId,fundId],limit:1);
  if(members.isEmpty)throw StateError('عضو پیدا نشد.');
  final member=members.first;
  if((member['exit_status'] as num?)?.toInt()==1)throw StateError('این عضو قبلاً انصراف داده است.');
  final sums=(await tx.rawQuery("SELECT COALESCE(SUM(CASE WHEN type IN ('share','opening_share') THEN amount WHEN type='share_out' THEN -amount ELSE 0 END),0) share_balance,COALESCE(SUM(CASE WHEN type IN ('opening_saving','saving_in') THEN amount WHEN type='saving_out' THEN -amount ELSE 0 END),0) saving_balance,COALESCE(SUM(CASE WHEN type='grant' THEN amount WHEN type='grant_out' THEN -amount ELSE 0 END),0) grant_balance FROM transactions WHERE fund_id=? AND member_id=?",[fundId,memberId])).first;
  final current=(await tx.rawQuery("SELECT COALESCE(SUM(i.amount-i.paid_amount),0) total FROM loans l LEFT JOIN installments i ON i.loan_id=l.id WHERE l.fund_id=? AND l.member_id=? AND l.status='active'",[fundId,memberId])).first['total'] as num;
  final legacy=(await tx.rawQuery('SELECT COALESCE(SUM(CASE WHEN remaining>0 THEN remaining ELSE 0 END),0) total FROM legacy_loan_records WHERE fund_id=? AND member_id=?',[fundId,memberId])).first['total'] as num;
  final debt=current.toInt()+legacy.toInt();
  if(debt>0)throw StateError('انصراف ممکن نیست؛ عضو هنوز $debt بدهی تسویه‌نشده دارد. ابتدا همه وام‌های باز را تسویه کنید.');
  int positive(dynamic value)=>(value as num).toInt().clamp(0,1<<60).toInt();
  final share=positive(sums['share_balance']),saving=positive(sums['saving_balance']),grant=positive(sums['grant_balance']);
  final total=share+saving+grant;
  final accounts=await tx.query('fund_accounts',columns:['id'],where:'fund_id=? AND active=1',whereArgs:[fundId],orderBy:'is_default DESC,id',limit:1);
  if(total>0&&accounts.isEmpty)throw StateError('برای ثبت استرداد، حساب بانکی فعال صندوق لازم است.');
  final resolvedAccountId=total<=0?null:(accountId??accounts.first['id']);
  final when=(date??DateTime.now()).toIso8601String();
  final batch='member-exit:$memberId:${DateTime.now().microsecondsSinceEpoch}';
  Future<void> refund(String type,int amount,String label)async{
   if(amount<=0)return;
   await tx.rawUpdate('UPDATE fund_accounts SET current_balance=current_balance-? WHERE id=? AND fund_id=?',[amount,resolvedAccountId,fundId]);await tx.insert('transactions',{'fund_id':fundId,'member_id':memberId,'type':type,'amount':amount,'date':when,'period':batch,'method':'استرداد وجه انصراف','note':'استرداد $label هنگام انصراف عضو','account_id':resolvedAccountId,'account_balance_effect':-amount,'created_at':DateTime.now().toIso8601String()});
  }
  await refund('share_out',share,'سهم');
  await refund('saving_out',saving,'پس‌انداز');
  await refund('grant_out',grant,'بلاعوض');
  await tx.insert('member_exit_records',{'fund_id':fundId,'member_id':memberId,'exit_date':when,'share_refund':share,'saving_refund':saving,'grant_refund':grant,'total_refund':total,'note':note.trim(),'created_at':DateTime.now().toIso8601String()});
  await tx.update('members',{'active':0,'exit_status':1,'exited_at':when,'exit_note':note.trim()},where:'id=? AND fund_id=?',whereArgs:[memberId,fundId]);
  await tx.insert('audit_log',{'entity':'member','entity_id':memberId,'action':'exit','details':'share:$share • saving:$saving • grant:$grant • total:$total • entry fee retained in petty cash','created_at':DateTime.now().toIso8601String()});
  return {'share':share,'saving':saving,'grant':grant,'total':total};
 });
}
Future<List<Map<String,Object?>>> exitedMembers(int fundId)async{
 final d=await database;
 return d.rawQuery('SELECT m.*,r.exit_date,r.share_refund,r.saving_refund,r.grant_refund,r.total_refund FROM members m LEFT JOIN member_exit_records r ON r.id=(SELECT MAX(r2.id) FROM member_exit_records r2 WHERE r2.member_id=m.id AND r2.fund_id=m.fund_id) WHERE m.fund_id=? AND m.exit_status=1 ORDER BY r.exit_date DESC,m.name',[fundId]);
}

Future<int> addTransaction({required int fundId,int? memberId,int? accountId,required String type,required int amount,required DateTime date,String period='',String method='نقدی',String note='',bool affectAccountBalance=true})async{
 if(amount<=0)throw ArgumentError('مبلغ باید بیشتر از صفر باشد.');
 final d=await database;final resolvedAccount=accountId??await defaultAccountId(fundId);
 return d.transaction((tx)async{
  // حساب انتخاب‌شده باید فعال و متعلق به همین صندوق باشد؛ هرگز تراکنش بانکی را به حساب پیش‌فرض منتقل نکن.
  final accountRows=await tx.query('fund_accounts',where:'id=? AND fund_id=? AND active=1',whereArgs:[resolvedAccount,fundId],limit:1);
  if(accountRows.isEmpty)throw StateError('حساب انتخاب‌شده فعال نیست یا متعلق به این صندوق نیست.');
  if(type=='bank_withdrawal'){
   final balanceRows=await tx.query('fund_accounts',columns:['current_balance'],where:'id=? AND fund_id=? AND active=1',whereArgs:[resolvedAccount,fundId],limit:1);
   if(balanceRows.isEmpty)throw StateError('حساب بانکی فعال برای صندوق پیدا نشد.');final current=(balanceRows.first['current_balance'] as num).toInt();
   if(amount>current)throw StateError('موجودی حساب انتخاب‌شده برای برداشت کافی نیست.');
  }
  var netAmount=amount;var fee=0;var feeApplied=false;
  if(memberId!=null&&{'share','saving_in','grant'}.contains(type)){
   final memberRows=await tx.query('members',columns:['entry_fee_collected'],where:'id=? AND fund_id=?',whereArgs:[memberId,fundId],limit:1);
   if(memberRows.isNotEmpty&&(memberRows.first['entry_fee_collected'] as num?)?.toInt()!=1){
    final fundRows=await tx.query('funds',columns:['membership_entry_fee_enabled','membership_entry_fee_amount'],where:'id=?',whereArgs:[fundId],limit:1);
    final enabled=fundRows.isNotEmpty&&(fundRows.first['membership_entry_fee_enabled'] as num?)?.toInt()==1;
    final configured=(fundRows.isEmpty?0:(fundRows.first['membership_entry_fee_amount'] as num?)?.toInt()??0);
    if(enabled&&configured>0){fee=amount<configured?amount:configured;netAmount=amount-fee;feeApplied=fee>0;}
    await tx.update('members',{'entry_fee_collected':1},where:'id=?',whereArgs:[memberId]);
   }
  }
  int? firstId;
  final accountEffectTypes={'share','saving_in','grant','loan_payment','bank_deposit','unclaimed_in','shortage_repayment','adjustment_in'};
  final accountReductionTypes={'share_out','saving_out','grant_out','loan_given','bank_withdrawal','adjustment_out'};
  final accountBalanceEffect=!affectAccountBalance?0:accountEffectTypes.contains(type)?netAmount:accountReductionTypes.contains(type)?-netAmount:0;
  if(accountBalanceEffect!=0)await tx.rawUpdate('UPDATE fund_accounts SET current_balance=current_balance+? WHERE id=? AND fund_id=?',[accountBalanceEffect,resolvedAccount,fundId]);
  if(netAmount>0){
   firstId=await tx.insert('transactions',{'fund_id':fundId,'member_id':memberId,'type':type,'amount':netAmount,'date':date.toIso8601String(),'period':period,'method':method,'note':note,'account_id':resolvedAccount,'account_balance_effect':accountBalanceEffect,'created_at':DateTime.now().toIso8601String()});
   await tx.insert('audit_log',{'entity':'transaction','entity_id':firstId,'action':'create','details':'$type:$netAmount','created_at':DateTime.now().toIso8601String()});
  }
  if(feeApplied){
   final feeId=await tx.insert('transactions',{'fund_id':fundId,'member_id':memberId,'type':'membership_entry_fee','amount':fee,'date':date.toIso8601String(),'period':'membership-entry-fee','method':method,'note':'هزینه ورودی عضویت؛ کسر از اولین واریزی','account_id':null,'created_at':DateTime.now().toIso8601String()});
   await tx.insert('petty_cash_transactions',{'fund_id':fundId,'type':'in','amount':fee,'date':date.toIso8601String(),'source':'هزینه ورودی عضویت','title':'هزینه ورودی عضو','note':'انتقال خودکار از اولین واریزی عضو','receipt_ref':'','account_id':null,'created_at':DateTime.now().toIso8601String()});
   await tx.insert('audit_log',{'entity':'transaction','entity_id':feeId,'action':'membership_entry_fee','details':'member:$memberId • amount:$fee • petty cash','created_at':DateTime.now().toIso8601String()});
   firstId??=feeId;
  }
  return firstId??0;
 });
}
Future<void> updateTransaction(int id,Map<String,Object?> values)async{
 final db=await database;
 await db.transaction((tx)async{
  final oldRows=await tx.query('transactions',where:'id=?',whereArgs:[id],limit:1);
  if(oldRows.isEmpty)return;
  final old=oldRows.first;
  final storedOldEffect=(old['account_balance_effect'] as num?)?.toInt();
  final oldType=(old['type']??'').toString();
  final oldAmount=(old['amount'] as num?)?.toInt()??0;
  const oldInflows={'share','saving_in','grant','loan_payment','bank_deposit','unclaimed_in','shortage_repayment','adjustment_in'};
  const oldOutflows={'share_out','saving_out','grant_out','loan_given','bank_withdrawal','adjustment_out'};
  final oldEffect=storedOldEffect??(oldInflows.contains(oldType)?oldAmount:oldOutflows.contains(oldType)?-oldAmount:0);
  final oldAccount=(old['account_id'] as num?)?.toInt();
  final skipBalance=values.remove('skip_account_balance_update')==true;
  final newType=(values['type']??old['type']??'').toString();
  final newAmount=(values['amount'] as num?)?.toInt()??(old['amount'] as num?)?.toInt()??0;
  final newAccount=(values['account_id'] as num?)?.toInt()??oldAccount;
  const inflows={'share','saving_in','grant','loan_payment','bank_deposit','unclaimed_in','shortage_repayment','adjustment_in'};
  const outflows={'share_out','saving_out','grant_out','loan_given','bank_withdrawal','adjustment_out'};
  final calculatedEffect=inflows.contains(newType)?newAmount:outflows.contains(newType)?-newAmount:0;
  final newEffect=skipBalance?oldEffect:calculatedEffect;
  if(!skipBalance){
   if(oldEffect!=0&&oldAccount!=null)await tx.rawUpdate('UPDATE fund_accounts SET current_balance=current_balance-? WHERE id=?',[oldEffect,oldAccount]);
   if(newEffect!=0&&newAccount!=null)await tx.rawUpdate('UPDATE fund_accounts SET current_balance=current_balance+? WHERE id=?',[newEffect,newAccount]);
  }
  values['account_balance_effect']=newEffect;
  await tx.update('transactions',values,where:'id=?',whereArgs:[id]);
  await tx.insert('audit_log',{'entity':'transaction','entity_id':id,'action':'update','details':'skip_account_balance:' + skipBalance.toString() + ' • ' + values.toString(),'created_at':DateTime.now().toIso8601String()});
 });
}
Future<void> editLoanPaymentTransaction({required int transactionId,required int amount,required DateTime date,int? accountId,required bool affectAccountBalance})async{
 if(amount<=0)throw ArgumentError('مبلغ پرداخت باید بیشتر از صفر باشد.');
 final d=await database;
 final rows=await d.query('transactions',where:'id=?',whereArgs:[transactionId],limit:1);
 if(rows.isEmpty)throw StateError('سابقه پرداخت پیدا نشد.');
 final old=rows.first;
 if((old['type']??'')!='loan_payment')throw StateError('این ردیف، پرداخت وام نیست.');
 final oldAmount=(old['amount'] as num?)?.toInt()??0;
 final delta=amount-oldAmount;
 final loanId=(old['loan_id'] as num?)?.toInt();
 final installmentId=(old['installment_id'] as num?)?.toInt();
 final period=(old['period']??'').toString();
 final legacyMatch=RegExp(r'^(member-legacy-loan|managed-legacy-loan|auxiliary-legacy-loan):(\d+):').firstMatch(period);
 final legacyId=legacyMatch==null?null:int.tryParse(legacyMatch.group(2)??'');
 if(loanId!=null&&installmentId!=null){
  final check=await d.query('installments',where:'id=?',whereArgs:[installmentId],limit:1);
  if(check.isEmpty)throw StateError('قسط مرتبط با پرداخت پیدا نشد.');
  final paid=(check.first['paid_amount'] as num?)?.toInt()??0;final full=(check.first['amount'] as num).toInt();if(paid+delta<0||paid+delta>full)throw ArgumentError('مبلغ اصلاحی از محدوده پرداخت قسط خارج می‌شود.');
 }
 if(legacyId!=null){
  final check=await d.query('legacy_loan_records',where:'id=?',whereArgs:[legacyId],limit:1);
  if(check.isNotEmpty){final remaining=(check.first['remaining'] as num?)?.toInt()??0;if(remaining-delta<0)throw ArgumentError('اصلاح مبلغ از مانده وام بیشتر است.');}
 }
 await updateTransaction(transactionId,{'amount':amount,'date':date.toIso8601String(),'account_id':affectAccountBalance?(accountId??(old['account_id'] as num?)?.toInt()):((old['account_id'] as num?)?.toInt()),'skip_account_balance_update':!affectAccountBalance});
 await d.transaction((tx)async{
  if(loanId!=null){
   final installments=await tx.query('installments',where:'loan_id=?',whereArgs:[loanId],orderBy:'due_date,id');
   // Rebuild every installment allocation from the payment ledger after each edit.
   // This prevents stale partial-payment fragments from surviving an edit/undo.
   final payments=await tx.query('transactions',where:"loan_id=? AND type='loan_payment'",whereArgs:[loanId],orderBy:'date,id');
   final paidAmounts=<int,int>{for(final row in installments)(row['id'] as num).toInt():0};
   final paidDates=<int,String>{};
   for(final payment in payments){
    var left=(payment['amount'] as num).toInt();
    final target=(payment['installment_id'] as num?)?.toInt();
    var start=0;
    if(target!=null){final targetIndex=installments.indexWhere((r)=>(r['id'] as num).toInt()==target);if(targetIndex>=0)start=targetIndex;}
    for(var i=start;i<installments.length&&left>0;i++){
     final item=installments[i];final iid=(item['id'] as num).toInt();final full=(item['amount'] as num).toInt();final cur=paidAmounts[iid]??0;final open=full-cur;if(open<=0)continue;
     final take=left<open?left:open;paidAmounts[iid]=cur+take;left-=take;
     if(cur+take>=full)paidDates[iid]=(payment['date']??'').toString();
    }
   }
   for(final item in installments){final iid=(item['id'] as num).toInt();final paid=paidAmounts[iid]??0;await tx.update('installments',{'paid_amount':paid,'paid_at':paid>=(item['amount'] as num).toInt()&&paid>0?paidDates[iid]:null},where:'id=?',whereArgs:[iid]);}
   final open=(await tx.rawQuery('SELECT COUNT(*) count FROM installments WHERE loan_id=? AND paid_amount<amount',[loanId])).first['count'] as int;
   await tx.update('loans',{'status':open==0?'closed':'active'},where:'id=?',whereArgs:[loanId]);
  }else if(legacyId!=null){
   final loans=await tx.query('legacy_loan_records',where:'id=?',whereArgs:[legacyId],limit:1);
   if(loans.isNotEmpty){
    final loan=loans.first;final remaining=(loan['remaining'] as num?)?.toInt()??0;final nextRemaining=remaining-delta;
    final principal=(loan['principal'] as num?)?.toInt();
    if(nextRemaining<0||(principal!=null&&nextRemaining>principal))throw ArgumentError('مبلغ اصلاحی باعث می‌شود مانده وام خارج از محدوده صفر تا اصل وام شود.');
    var schedule=jsonDecode((loan['schedule_json'] as String?)??'[]');
    if(schedule is List){
     schedule=schedule.map((e)=>e is Map?Map<String,dynamic>.from(e):<String,dynamic>{}).toList();
     int n(dynamic v){if(v is Map&&v['cached']!=null)return n(v['cached']);if(v is num)return v.toInt();var s=v?.toString()??'';const fa='۰۱۲۳۴۵۶۷۸۹',ar='٠١٢٣٤٥٦٧٨٩',en='0123456789';for(var i=0;i<10;i++){s=s.replaceAll(fa[i],en[i]).replaceAll(ar[i],en[i]);}return int.tryParse(s.replaceAll(',','').replaceAll('٬','').replaceAll(' ',''))??0;}
     final paidAmounts=List<int>.filled(schedule.length,0);final paidDates=List<String?>.filled(schedule.length,null);
     final payments=await tx.query('transactions',where:"type='loan_payment' AND (period LIKE ? OR period LIKE ? OR period LIKE ?)",whereArgs:['member-legacy-loan:$legacyId:%','managed-legacy-loan:$legacyId:%','auxiliary-legacy-loan:$legacyId:%'],orderBy:'date,id');
     for(final payment in payments){
      var left=(payment['amount'] as num?)?.toInt()??0;final p=(payment['period']??'').toString();
      final m=RegExp(r':installment:(\d+):payment:').firstMatch(p);var start=m==null?0:(int.tryParse(m.group(1)??'0')??0);
      if(start<0||start>=schedule.length)start=0;
      for(var i=start;i<schedule.length&&left>0;i++){
       final item=schedule[i];final full=n(item['amount'])*(item['unit']=='toman'?1:1000);final open=full-paidAmounts[i];if(open<=0)continue;
       final take=left<open?left:open;paidAmounts[i]+=take;left-=take;if(paidAmounts[i]>=full)paidDates[i]=(payment['date']??'').toString();
      }
     }
     for(var i=0;i<schedule.length;i++){final item=schedule[i];item['paid_amount']=paidAmounts[i];item['paid']=paidAmounts[i]>0&&paidAmounts[i]>=n(item['amount'])*(item['unit']=='toman'?1:1000)?(paidDates[i]??''):'';}
    }
    final memberId=(loan['member_id'] as num?)?.toInt();
    final auxiliary=(loan['auxiliary_fund_id'] as num?)?.toInt()!=null;
    final nextKind=memberId!=null?(nextRemaining==0?'legacy_settled':'legacy'):(auxiliary?(nextRemaining==0?'auxiliary_settled':'miscellaneous'):(nextRemaining==0?'legacy_settled':'legacy'));
    await tx.update('legacy_loan_records',{'remaining':nextRemaining,'schedule_json':jsonEncode(schedule),'record_kind':nextKind},where:'id=?',whereArgs:[legacyId]);
    if(memberId!=null&&delta!=0)await _syncMemberLegacyLoanBalance(tx,(loan['fund_id'] as num).toInt(),memberId,-delta);
   }
  }
  await tx.insert('audit_log',{'entity':'transaction','entity_id':transactionId,'action':'edit_loan_payment','details':'old:$oldAmount • new:$amount • delta:$delta • accountBalance:$affectAccountBalance','created_at':DateTime.now().toIso8601String()});
 });
}
Future<void> deleteTransaction(int id,{bool affectAccountBalance=true})async{
 final db=await database;
 await db.transaction((tx)async{
  final found=await tx.query('transactions',where:'id=?',whereArgs:[id],limit:1);
  if(found.isEmpty)return;
  final payment=found.first;
  final type=(payment['type']??'').toString();
  final amount=(payment['amount'] as num?)?.toInt()??0;
  final period=(payment['period']??'').toString();
  final loanId=(payment['loan_id'] as num?)?.toInt();
  if(type=='loan_payment'&&amount>0){
   if(loanId!=null){
    await tx.delete('transactions',where:'id=?',whereArgs:[id]);
    final installments=await tx.query('installments',where:'loan_id=?',whereArgs:[loanId],orderBy:'due_date,id');
    final payments=await tx.query('transactions',where:"loan_id=? AND type='loan_payment'",whereArgs:[loanId],orderBy:'date,id');
    for(final item in installments){await tx.update('installments',{'paid_amount':0,'paid_at':null},where:'id=?',whereArgs:[item['id']]);}
    final paidAmounts=<int,int>{for(final row in installments)(row['id'] as num).toInt():0};
    final paidDates=<int,String>{};
    for(final paymentRow in payments){
     var left=(paymentRow['amount'] as num).toInt();
     final targetId=(paymentRow['installment_id'] as num?)?.toInt();
     if(targetId!=null){
      final targetRows=installments.where((row)=>(row['id'] as num).toInt()==targetId);
      if(targetRows.isNotEmpty){
       final target=targetRows.first;final full=(target['amount'] as num).toInt();final current=paidAmounts[targetId]??0;
       final take=left<(full-current)?left:(full-current);if(take>0){paidAmounts[targetId]=current+take;if(current+take>=full)paidDates[targetId]=(paymentRow['date']??'').toString();}
      }
     }else{
      for(final installment in installments){
       if(left<=0)break;
       final installmentId=(installment['id'] as num).toInt();final full=(installment['amount'] as num).toInt();final current=paidAmounts[installmentId]??0;final open=full-current;if(open<=0)continue;
       final take=left<open?left:open;paidAmounts[installmentId]=current+take;left-=take;if(current+take>=full)paidDates[installmentId]=(paymentRow['date']??'').toString();
      }
     }
    }
    for(final installment in installments){final installmentId=(installment['id'] as num).toInt();final paid=paidAmounts[installmentId]??0;await tx.update('installments',{'paid_amount':paid,'paid_at':paid>0&&paid>=(installment['amount'] as num).toInt()?paidDates[installmentId]:null},where:'id=?',whereArgs:[installmentId]);}
    final open=(await tx.rawQuery('SELECT COUNT(*) count FROM installments WHERE loan_id=? AND paid_amount<amount',[loanId])).first['count'] as int;
    await tx.update('loans',{'status':open==0?'closed':'active'},where:'id=?',whereArgs:[loanId]);
   }else{
    final legacyMatch=RegExp(r'^(member-legacy-loan|managed-legacy-loan|auxiliary-legacy-loan):(\d+):').firstMatch(period);
    if(legacyMatch!=null){
     final kind=legacyMatch.group(1)!;final legacyId=int.parse(legacyMatch.group(2)!);
     final legacyRows=await tx.query('legacy_loan_records',where:'id=?',whereArgs:[legacyId],limit:1);
     if(legacyRows.isNotEmpty){
      final loan=legacyRows.first;
      final remaining=(loan['remaining'] as num?)?.toInt()??0;
      final decoded=jsonDecode((loan['schedule_json'] as String?)??'[]');
      if(decoded is List){
       final schedule=decoded.map((e)=>e is Map?Map<String,dynamic>.from(e):<String,dynamic>{}).toList();
       int rawAmount(dynamic value){if(value is Map&&value['cached']!=null)return rawAmount(value['cached']);if(value is num)return value.toInt();var raw=value?.toString()??'';const fa='۰۱۲۳۴۵۶۷۸۹',ar='٠١٢٣٤٥٦٧٨٩',en='0123456789';for(var i=0;i<10;i++){raw=raw.replaceAll(fa[i],en[i]).replaceAll(ar[i],en[i]);}return int.tryParse(raw.replaceAll(',','').replaceAll('٬','').replaceAll(' ','').trim())??0;}
       final payments=await tx.query('transactions',where:"type='loan_payment' AND (period LIKE ? OR period LIKE ? OR period LIKE ?)",whereArgs:['member-legacy-loan:$legacyId:%','managed-legacy-loan:$legacyId:%','auxiliary-legacy-loan:$legacyId:%'],orderBy:'date,id');
       final paidAmounts=List<int>.filled(schedule.length,0);
       final paidDates=List<String?>.filled(schedule.length,null);
       for(final paymentRow in payments){
        var left=(paymentRow['amount'] as num?)?.toInt()??0;
        final paymentPeriod=(paymentRow['period']??'').toString();
        final target=RegExp(r':installment:(\d+):payment:').firstMatch(paymentPeriod);
        var start=target==null?0:(int.tryParse(target.group(1)??'0')??0);
        if(start<0||start>=schedule.length)start=0;
        for(var i=start;i<schedule.length&&left>0;i++){
         final item=schedule[i];final full=rawAmount(item['amount'])*(item['unit']=='toman'?1:1000);
         final open=full-paidAmounts[i];if(open<=0)continue;
         final take=left<open?left:open;paidAmounts[i]+=take;left-=take;
         if(paidAmounts[i]>=full)paidDates[i]=(paymentRow['date']??'').toString();
        }
       }
       for(var i=0;i<schedule.length;i++){
        final item=schedule[i];final full=rawAmount(item['amount'])*(item['unit']=='toman'?1:1000);
        item['paid_amount']=paidAmounts[i];item['paid']=paidAmounts[i]>=full&&paidAmounts[i]>0?(paidDates[i]??''):'';
       }
       final nextRemaining=remaining+amount;
       final principal=(loan['principal'] as num?)?.toInt();
       if(principal!=null&&nextRemaining>principal)throw StateError('حذف این پرداخت مانده وام را از اصل ثبت‌شده بیشتر می‌کند؛ ابتدا اصل وام را بررسی کنید.');
       final memberId=(loan['member_id'] as num?)?.toInt();
       final auxiliary=(loan['auxiliary_fund_id'] as num?)?.toInt()!=null;
       final nextKind=memberId!=null?(nextRemaining==0?'legacy_settled':'legacy'):(auxiliary?(nextRemaining==0?'auxiliary_settled':'miscellaneous'):(nextRemaining==0?'legacy_settled':'legacy'));
       await tx.update('legacy_loan_records',{'remaining':nextRemaining,'schedule_json':jsonEncode(schedule),'record_kind':nextKind},where:'id=?',whereArgs:[legacyId]);
       if(memberId!=null)await _syncMemberLegacyLoanBalance(tx,(loan['fund_id'] as num).toInt(),memberId,amount);
      }else{
       await tx.update('legacy_loan_records',{'remaining':remaining+amount},where:'id=?',whereArgs:[legacyId]);
      }
      final memberId=(loan['member_id'] as num?)?.toInt();
      if(memberId!=null)await _syncMemberLegacyLoanBalance(tx,(loan['fund_id'] as num).toInt(),memberId,amount);
      if(kind=='auxiliary-legacy-loan'){
       final auxRows=await tx.query('auxiliary_fund_transactions',where:'legacy_loan_id=? AND type=? AND amount=? AND date=?',whereArgs:[legacyId,'legacy_loan_payment',amount,payment['date']],orderBy:'id DESC',limit:1);
       if(auxRows.isNotEmpty)await tx.delete('auxiliary_fund_transactions',where:'id=?',whereArgs:[auxRows.first['id']]);
      }
     }
    }
    await tx.delete('transactions',where:'id=?',whereArgs:[id]);
   }
  }else{
   await tx.delete('transactions',where:'id=?',whereArgs:[id]);
  }
  final accountEffect=(payment['account_balance_effect'] as num?)?.toInt()??0;final accountId=(payment['account_id'] as num?)?.toInt();if(affectAccountBalance&&accountEffect!=0&&accountId!=null)await tx.rawUpdate('UPDATE fund_accounts SET current_balance=current_balance-? WHERE id=?',[accountEffect,accountId]);
  await tx.insert('audit_log',{'entity':'transaction','entity_id':id,'action':'delete','details':'$type:$amount • accountBalance:$affectAccountBalance','created_at':DateTime.now().toIso8601String()});
 });
}
Future<int> addLoan(int fundId,int memberId,int principal,DateTime date,int count,int interval,String note,{List<int>? installmentAmounts,int? accountId})async{if(principal<=0||count<=0||interval<=0)throw ArgumentError('مقادیر وام معتبر نیستند');if(installmentAmounts!=null&&(installmentAmounts.length!=count||installmentAmounts.any((v)=>v<=0)||installmentAmounts.fold<int>(0,(a,b)=>a+b)!=principal))throw ArgumentError('مجموع مبالغ اقساط باید با اصل وام برابر باشد.');final db=await database;final resolvedAccount=accountId??await defaultAccountId(fundId);return db.transaction((tx)async{final id=await tx.insert('loans',{'fund_id':fundId,'member_id':memberId,'principal':principal,'issued_at':date.toIso8601String(),'installment_count':count,'interval_months':interval,'note':note});await tx.rawUpdate('UPDATE fund_accounts SET current_balance=current_balance-? WHERE id=? AND fund_id=?',[principal,resolvedAccount,fundId]);await tx.insert('transactions',{'fund_id':fundId,'member_id':memberId,'type':'loan_given','amount':principal,'loan_id':id,'date':date.toIso8601String(),'period':'','method':'پرداخت وام','note':'وام شماره $id - $note','account_id':resolvedAccount,'account_balance_effect':-principal,'created_at':DateTime.now().toIso8601String()});final base=principal~/count,rem=principal%count;for(var i=0;i<count;i++){final monthDate=DateTime(date.year,date.month+(i+1)*interval,1);final lastDay=DateTime(monthDate.year,monthDate.month+1,0).day;final due=DateTime(monthDate.year,monthDate.month,date.day>lastDay?lastDay:date.day);await tx.insert('installments',{'loan_id':id,'due_date':due.toIso8601String(),'amount':installmentAmounts==null?base+(i==count-1?rem:0):installmentAmounts[i]});}await tx.insert('audit_log',{'entity':'loan','entity_id':id,'action':'create','details':'member:$memberId • principal:$principal • installments:$count','created_at':DateTime.now().toIso8601String()});return id;});}
Future<void> deleteLoan(int loanId)async{
 final db=await database;
 await db.transaction((tx)async{
  final rows=await tx.query('loans',where:'id=?',whereArgs:[loanId]);
  if(rows.isEmpty)return;
  final loan=rows.first;
  final linked=await tx.rawQuery("SELECT * FROM transactions WHERE fund_id=? AND member_id=? AND (loan_id=? OR (type='loan_given' AND note LIKE ?) OR (type='loan_payment' AND note=?))",[loan['fund_id'],loan['member_id'],loanId,'وام شماره $loanId - %','پرداخت قسط وام شماره $loanId']);
  for(final row in linked){
   final effect=(row['account_balance_effect'] as num?)?.toInt()??0;final accountId=(row['account_id'] as num?)?.toInt();if(effect!=0&&accountId!=null)await tx.rawUpdate('UPDATE fund_accounts SET current_balance=current_balance-? WHERE id=?',[effect,accountId]);
   await tx.insert('audit_log',{'entity':'transaction','entity_id':row['id'],'action':'delete_with_loan','details':'loan:$loanId • ${row['type']}:${row['amount']}','created_at':DateTime.now().toIso8601String()});
  }
  await tx.insert('audit_log',{'entity':'loan','entity_id':loanId,'action':'delete','details':'member:${loan['member_id']} • principal:${loan['principal']}','created_at':DateTime.now().toIso8601String()});
  await tx.delete('transactions',where:'fund_id=? AND member_id=? AND (loan_id=? OR (type=? AND note LIKE ?) OR (type=? AND note=?))',whereArgs:[loan['fund_id'],loan['member_id'],loanId,'loan_given','وام شماره $loanId - %','loan_payment','پرداخت قسط وام شماره $loanId']);
  await tx.delete('installments',where:'loan_id=?',whereArgs:[loanId]);
  await tx.delete('loans',where:'id=?',whereArgs:[loanId]);
 });
}
Future<void> updateLoan(int loanId,{required int principal,required DateTime issuedAt,required String note})async{
 if(principal<=0)throw ArgumentError('اصل وام باید بیشتر از صفر باشد.');
 final db=await database;
 await db.transaction((tx)async{
  final rows=await tx.query('loans',where:'id=?',whereArgs:[loanId]);
  if(rows.isEmpty)throw StateError('وام پیدا نشد.');
  final loan=rows.first;
  final installments=await tx.query('installments',where:'loan_id=?',whereArgs:[loanId],orderBy:'due_date,id');
  final paidTotal=installments.fold<int>(0,(sum,row)=>sum+(row['paid_amount'] as num).toInt());
  final unpaid=installments.where((row)=>(row['paid_amount'] as num).toInt()<(row['amount'] as num).toInt()).toList();
  if(installments.isEmpty)throw StateError('برای این وام برنامه اقساط ثبت نشده است.');
  if(unpaid.isEmpty&&principal!=paidTotal)throw ArgumentError('وام تسویه‌شده است؛ اصل آن باید با جمع اقساط پرداخت‌شده برابر باشد.');
  if(principal<paidTotal+unpaid.length)throw ArgumentError('اصل وام از مبالغ پرداخت‌شده و حداقل مانده اقساط کمتر است.');
  final distributable=principal-paidTotal;
  final base=unpaid.isEmpty?0:distributable~/unpaid.length;
  final remainder=unpaid.isEmpty?0:distributable%unpaid.length;
  final count=installments.length;
  var unpaidIndex=0;
  for(var i=0;i<installments.length;i++){
   final row=installments[i];
   final paid=(row['paid_amount'] as num).toInt();
   if(paid>=(row['amount'] as num).toInt())continue;
   final month=DateTime(issuedAt.year,issuedAt.month+(i+1)*(loan['interval_months'] as int),1);
   final last=DateTime(month.year,month.month+1,0).day;
   final due=DateTime(month.year,month.month,issuedAt.day>last?last:issuedAt.day);
   final amount=base+(unpaidIndex==unpaid.length-1?remainder:0);
   if(amount<paid)throw ArgumentError('مبلغ قسط جدید از مبلغ پرداخت‌شده آن کمتر می‌شود.');
   await tx.update('installments',{'amount':amount,'due_date':due.toIso8601String()},where:'id=?',whereArgs:[row['id']]);
   unpaidIndex++;
  }
  await tx.update('loans',{'principal':principal,'issued_at':issuedAt.toIso8601String(),'note':note,'status':unpaid.isEmpty?'closed':'active','installment_count':count},where:'id=?',whereArgs:[loanId]);
  await tx.update('transactions',{'amount':principal,'date':issuedAt.toIso8601String(),'note':'وام شماره $loanId - $note'},where:"fund_id=? AND member_id=? AND type='loan_given' AND (loan_id=? OR note LIKE ?)",whereArgs:[loan['fund_id'],loan['member_id'],loanId,'وام شماره $loanId - %']);
  await tx.insert('audit_log',{'entity':'loan','entity_id':loanId,'action':'update','details':'principal:$principal • note:$note','created_at':DateTime.now().toIso8601String()});
 });
}
Future<void> updateInstallmentSchedule(int id,{required int amount,required DateTime dueDate})async{
 if(amount<=0)throw ArgumentError('مبلغ قسط باید بیشتر از صفر باشد.');
 final d=await database;
 await d.transaction((tx)async{
  final rows=await tx.query('installments',where:'id=?',whereArgs:[id],limit:1);
  if(rows.isEmpty)throw StateError('قسط پیدا نشد.');
  final row=rows.first;
  final paid=(row['paid_amount'] as num?)?.toInt()??0;
  if(amount<paid)throw ArgumentError('مبلغ قسط نمی‌تواند از مبلغ پرداخت‌شده کمتر باشد.');
  final loanId=(row['loan_id'] as num).toInt();
  await tx.update('installments',{'amount':amount,'due_date':dueDate.toIso8601String()},where:'id=?',whereArgs:[id]);
  final sums=await tx.rawQuery('SELECT COALESCE(SUM(amount),0) principal FROM installments WHERE loan_id=?',[loanId]);
  final principal=(sums.first['principal'] as num).toInt();
  await tx.update('loans',{'principal':principal},where:'id=?',whereArgs:[loanId]);
  await tx.update('transactions',{'amount':principal},where:"loan_id=? AND type='loan_given'",whereArgs:[loanId]);
  await tx.insert('audit_log',{'entity':'installment','entity_id':id,'action':'update','details':'amount:$amount • due:${dueDate.toIso8601String()}','created_at':DateTime.now().toIso8601String()});
 });
}
Future<void> changeLoanInstallmentCount(int loanId,int newCount)async{
 if(newCount<=0)throw ArgumentError('تعداد اقساط باید بیشتر از صفر باشد.');
 final d=await database;
 await d.transaction((tx)async{
  final loanRows=await tx.query('loans',where:'id=?',whereArgs:[loanId],limit:1);
  if(loanRows.isEmpty)throw StateError('وام پیدا نشد.');
  final loan=loanRows.first;
  final oldRows=await tx.query('installments',where:'loan_id=?',whereArgs:[loanId],orderBy:'due_date,id');
  if(oldRows.isEmpty)throw StateError('برنامه اقساط این وام وجود ندارد.');
  final paidRows=oldRows.where((r)=>((r['paid_amount'] as num?)?.toInt()??0)>0).toList();
  if(newCount<paidRows.length)throw StateError('تعداد جدید از تعداد اقساطی که پرداخت روی آن‌ها ثبت شده کمتر است.');
  final principal=(loan['principal'] as num).toInt();
  // Paid rows stay intact (including partial payments). Their full scheduled
  // amounts remain part of the original principal; only unpaid rows are rebuilt.
  final retainedScheduled=paidRows.fold<int>(0,(sum,r)=>sum+((r['amount'] as num?)?.toInt()??0));
  final remaining=principal-retainedScheduled;
  if(remaining<0)throw StateError('مجموع پرداخت‌ها از اصل وام بیشتر شده است.');
  final countForRemaining=newCount-paidRows.length;
  if(remaining>0&&countForRemaining==0)throw StateError('برای مانده وام باید حداقل یک قسط پرداخت‌نشده باقی بماند.');
  for(final row in oldRows.where((r)=>((r['paid_amount'] as num?)?.toInt()??0)==0)){await tx.delete('installments',where:'id=?',whereArgs:[row['id']]);}
  final issue=DateTime.tryParse((loan['issued_at']??'').toString())??DateTime.now();
  final interval=(loan['interval_months'] as num?)?.toInt()??1;
  final base=countForRemaining==0?0:remaining~/countForRemaining;
  final extra=countForRemaining==0?0:remaining%countForRemaining;
  final paidCount=paidRows.length;
  for(var i=0;i<countForRemaining;i++){
   final sequence=paidCount+i+1;final month=DateTime(issue.year,issue.month+sequence*interval,1);final last=DateTime(month.year,month.month+1,0).day;final due=DateTime(month.year,month.month,issue.day>last?last:issue.day);
   await tx.insert('installments',{'loan_id':loanId,'due_date':due.toIso8601String(),'amount':base+(i==countForRemaining-1?extra:0),'paid_amount':0});
  }
  final all=await tx.query('installments',where:'loan_id=?',whereArgs:[loanId]);final total=all.fold<int>(0,(sum,r)=>sum+((r['amount'] as num).toInt()));
  if(total!=principal)throw StateError('جمع برنامه اقساط با اصل وام برابر نیست؛ تغییر ذخیره نشد.');
  // Changing the schedule must never rewrite the loan principal or its original
  // loan_given transaction, because neither represents a repayment schedule.
  await tx.update('loans',{'installment_count':all.length,'status':remaining==0?'closed':'active'},where:'id=?',whereArgs:[loanId]);
  await tx.insert('audit_log',{'entity':'loan','entity_id':loanId,'action':'change_installment_count','details':'from:' + oldRows.length.toString() + ' • to:' + all.length.toString() + ' • retained_schedule:' + retainedScheduled.toString() + ' • remaining:' + remaining.toString(),'created_at':DateTime.now().toIso8601String()});
 });
}
Future<void> updateMemberLegacyLoanSchedule(int id,{required String scheduleJson,required int principal,required int remaining})async{
 if(remaining<0||principal<=0||remaining>principal)throw ArgumentError('اصل یا مانده وام معتبر نیست.');
 final d=await database;
 await d.transaction((tx)async{
  final rows=await tx.query('legacy_loan_records',where:'id=? AND member_id IS NOT NULL',whereArgs:[id],limit:1);
  if(rows.isEmpty)throw StateError('وام پیدا نشد.');
  final loan=rows.first;
  final oldRemaining=(loan['remaining'] as num?)?.toInt()??0;
  await tx.update('legacy_loan_records',{'schedule_json':scheduleJson,'principal':principal,'remaining':remaining},where:'id=?',whereArgs:[id]);
  await _syncMemberLegacyLoanBalance(tx,(loan['fund_id'] as num).toInt(),(loan['member_id'] as num).toInt(),remaining-oldRemaining);
  await tx.insert('audit_log',{'entity':'member_legacy_loan','entity_id':id,'action':'schedule_update','details':'remaining:$remaining','created_at':DateTime.now().toIso8601String()});
 });
}
Future<void> ensureMemberLoanInstallments(int fundId,int memberId)async{
 final d=await database;
 await d.transaction((tx)async{
  final loans=await tx.query('loans',where:'fund_id=? AND member_id=?',whereArgs:[fundId,memberId],orderBy:'issued_at,id');
  for(final loan in loans){
   final loanId=(loan['id'] as num).toInt();
   var rows=await tx.query('installments',where:'loan_id=?',whereArgs:[loanId],orderBy:'due_date,id');
   if(rows.isEmpty){
    final principal=(loan['principal'] as num?)?.toInt()??0;
    final count=(loan['installment_count'] as num?)?.toInt()??0;
    final interval=(loan['interval_months'] as num?)?.toInt()??1;
    final issue=DateTime.tryParse((loan['issued_at']??'').toString());
    if(principal>0&&count>0&&interval>0&&issue!=null){
     final base=principal~/count,rem=principal%count;
     for(var i=0;i<count;i++){
      final month=DateTime(issue.year,issue.month+(i+1)*interval,1);
      final last=DateTime(month.year,month.month+1,0).day;
      final due=DateTime(month.year,month.month,issue.day>last?last:issue.day);
      await tx.insert('installments',{'loan_id':loanId,'due_date':due.toIso8601String(),'amount':base+(i==count-1?rem:0),'paid_amount':0});
     }
     rows=await tx.query('installments',where:'loan_id=?',whereArgs:[loanId],orderBy:'due_date,id');
    }
   }
   final expectedCount=(loan['installment_count'] as num?)?.toInt()??0;
   if(rows.isNotEmpty&&expectedCount>rows.length){
    final principal=(loan['principal'] as num?)?.toInt()??0;
    final scheduled=rows.fold<int>(0,(sum,row)=>sum+((row['amount'] as num?)?.toInt()??0));
    final missing=expectedCount-rows.length;
    final remainder=principal-scheduled;
    final interval=(loan['interval_months'] as num?)?.toInt()??1;
    final issue=DateTime.tryParse((loan['issued_at']??'').toString());
    if(remainder>=missing&&interval>0&&issue!=null){
     final base=remainder~/missing,rem=remainder%missing;
     for(var i=0;i<missing;i++){
      final n=rows.length+i+1;
      final month=DateTime(issue.year,issue.month+n*interval,1);
      final last=DateTime(month.year,month.month+1,0).day;
      final due=DateTime(month.year,month.month,issue.day>last?last:issue.day);
      await tx.insert('installments',{'loan_id':loanId,'due_date':due.toIso8601String(),'amount':base+(i==missing-1?rem:0),'paid_amount':0});
     }
     rows=await tx.query('installments',where:'loan_id=?',whereArgs:[loanId],orderBy:'due_date,id');
    }
   }
   final payments=await tx.query('transactions',where:"loan_id=? AND type='loan_payment'",whereArgs:[loanId],orderBy:'date,id');
   if(payments.isEmpty||rows.isEmpty)continue;
   final paymentTotal=payments.fold<int>(0,(sum,row)=>sum+((row['amount'] as num?)?.toInt()??0));
   final recordedTotal=rows.fold<int>(0,(sum,row)=>sum+((row['paid_amount'] as num?)?.toInt()??0));
   if(paymentTotal==recordedTotal)continue;
   var paymentIndex=0;
   var paymentLeft=(payments.first['amount'] as num?)?.toInt()??0;
   var lastPaymentDate=(payments.first['date']??'').toString();
   for(final installment in rows){
    final amount=(installment['amount'] as num?)?.toInt()??0;
    var allocated=0;
    var paidAt='';
    while(allocated<amount&&paymentIndex<payments.length){
     if(paymentLeft<=0){
      paymentIndex++;
      if(paymentIndex>=payments.length)break;
      paymentLeft=(payments[paymentIndex]['amount'] as num?)?.toInt()??0;
      lastPaymentDate=(payments[paymentIndex]['date']??'').toString();
      continue;
     }
     final take=(amount-allocated)<paymentLeft?(amount-allocated):paymentLeft;
     allocated+=take;
     paymentLeft-=take;
     paidAt=lastPaymentDate;
    }
    await tx.update('installments',{'paid_amount':allocated,'paid_at':allocated>=amount&&allocated>0?paidAt:null},where:'id=?',whereArgs:[installment['id']]);
   }
   final open=(await tx.rawQuery('SELECT COUNT(*) count FROM installments WHERE loan_id=? AND paid_amount<amount',[loanId])).first['count'] as int;
   await tx.update('loans',{'status':open==0?'closed':'active'},where:'id=?',whereArgs:[loanId]);
  }
 });
}
Future<void> payInstallment(int id,int amount,DateTime date,{int? accountId})async{final db=await database;final preRows=await db.query('installments',where:'id=?',whereArgs:[id]);if(preRows.isEmpty)throw StateError('قسط پیدا نشد');final pre=preRows.first;final preLoanRows=await db.query('loans',where:'id=?',whereArgs:[pre['loan_id']]);if(preLoanRows.isEmpty)throw StateError('وام مربوط به قسط پیدا نشد');final preLoan=preLoanRows.first;final resolvedAccount=accountId??await defaultAccountId(preLoan['fund_id'] as int);await db.transaction((tx)async{final rows=await tx.query('installments',where:'id=?',whereArgs:[id]);if(rows.isEmpty)throw StateError('قسط پیدا نشد');final r=rows.first;final due=(r['amount'] as num).toInt()-((r['paid_amount'] as num?)?.toInt()??0);if(amount<=0||due<=0||amount>due)throw ArgumentError('مبلغ پرداختی باید بیشتر از صفر و حداکثر برابر مانده همین قسط باشد.');final paid=((r['paid_amount'] as num?)?.toInt()??0)+amount;await tx.update('installments',{'paid_amount':paid,'paid_at':paid>=(r['amount'] as int)?date.toIso8601String():null},where:'id=?',whereArgs:[id]);final loan=(await tx.query('loans',where:'id=?',whereArgs:[r['loan_id']])).first;await tx.rawUpdate('UPDATE fund_accounts SET current_balance=current_balance+? WHERE id=? AND fund_id=?',[amount,resolvedAccount,loan['fund_id']]);await tx.insert('transactions',{'fund_id':loan['fund_id'],'member_id':loan['member_id'],'type':'loan_payment','amount':amount,'loan_id':loan['id'],'installment_id':id,'date':date.toIso8601String(),'period':'','method':'پرداخت قسط','note':'پرداخت قسط وام شماره ${r['loan_id']}','account_id':resolvedAccount,'account_balance_effect':amount,'created_at':DateTime.now().toIso8601String()});final open=(await tx.rawQuery('SELECT COUNT(*) count FROM installments WHERE loan_id=? AND paid_amount<amount',[r['loan_id']])).first['count'] as int;if(open==0){await tx.update('loans',{'status':'closed'},where:'id=?',whereArgs:[r['loan_id']]);}await tx.insert('audit_log',{'entity':'installment','entity_id':id,'action':'payment','details':'$amount','created_at':DateTime.now().toIso8601String()});});}


// مسیر واحد عملیات وام؛ تمام صفحات فقط از این درگاه استفاده می‌کنند.
Future<void> payLoanRecord({required String source,required int id,required int amount,required DateTime date,int? accountId,int? installmentId,int? installmentIndex,bool affectAccountBalance=true})async{
 final db=await database;
 // پرداخت جدید را با شناسهٔ تراکنشِ قبل از عملیات ردیابی می‌کنیم؛ جست‌وجوی صرفاً مبلغ/تاریخ ممکن بود ثبت قبلی را اشتباه انتخاب کند.
 int fundId;
 if(source=='standard'){
  final rows=await db.query('loans',columns:['fund_id'],where:'id=?',whereArgs:[id],limit:1);
  if(rows.isEmpty)throw StateError('وام پیدا نشد.');
  fundId=(rows.first['fund_id'] as num).toInt();
 }else{
  final rows=await db.query('legacy_loan_records',columns:['fund_id'],where:'id=?',whereArgs:[id],limit:1);
  if(rows.isEmpty)throw StateError('وام پیدا نشد.');
  fundId=(rows.first['fund_id'] as num).toInt();
 }
 final beforeRows=await db.query('transactions',columns:['id'],where:'fund_id=?',whereArgs:[fundId],orderBy:'id DESC',limit:1);
 final beforeId=beforeRows.isEmpty?0:(beforeRows.first['id'] as num).toInt();
 switch(source){
  case 'standard':
   if(installmentId!=null){await payInstallment(installmentId,amount,date,accountId:accountId);}else{await payLoanAmount(id,amount,date,accountId:accountId);}break;
  case 'member_legacy':
   if(installmentIndex!=null){await payMemberLegacyInstallment(id,installmentIndex,amount,date,accountId:accountId);}else{await payMemberLegacyLoan(id,amount,date,accountId:accountId);}break;
  case 'managed_legacy':
   if(installmentIndex!=null){await payManagedLegacyInstallment(id,installmentIndex,amount,date,accountId:accountId);}else{await payManagedLegacyLoan(id,amount,date,accountId:accountId);}break;
  case 'auxiliary_legacy':
   await payAuxiliaryLegacyLoan(id,amount,date,accountId:accountId);break;
  default: throw ArgumentError('نوع وام برای ثبت پرداخت شناخته‌شده نیست: $source');
 }
 if(!affectAccountBalance){
  final rows=await db.query('transactions',where:'fund_id=? AND id>? AND type=? AND amount=? AND date=?',whereArgs:[fundId,beforeId,'loan_payment',amount,date.toIso8601String()],orderBy:'id DESC',limit:1);
  if(rows.isEmpty)throw StateError('پرداخت ثبت شد اما تراکنش تازه برای خنثی‌کردن اثر حساب پیدا نشد.');
  final row=rows.first;final acc=(row['account_id'] as num?)?.toInt();
  if(acc!=null){await db.rawUpdate('UPDATE fund_accounts SET current_balance=current_balance-? WHERE id=? AND fund_id=?',[amount,acc,fundId]);}
  await db.update('transactions',{'account_balance_effect':0},where:'id=?',whereArgs:[row['id']]);
 }
}
Future<void> settleLoanRecord({required String source,required int id,DateTime? date,int? accountId})async{
 final when=date??DateTime.now();
 if(source=='standard'){
  final d=await database;final rows=await d.query('installments',where:'loan_id=?',whereArgs:[id]);
  final remaining=rows.fold<int>(0,(sum,row)=>sum+(((row['amount'] as num).toInt()-(row['paid_amount'] as num).toInt()).clamp(0,1<<60)).toInt());
  if(remaining>0){await payLoanAmount(id,remaining,when,accountId:accountId);}else{await settleCurrentLoanWithoutPayment(id);}return;
 }
 if(source=='auxiliary_legacy'){
  final d=await database;final rows=await d.query('legacy_loan_records',where:'id=? AND auxiliary_fund_id IS NOT NULL',whereArgs:[id],limit:1);
  if(rows.isEmpty)throw StateError('وام صندوق متفرقه پیدا نشد.');
  final remaining=(rows.first['remaining'] as num?)?.toInt()??0;
  if(remaining>0)await payAuxiliaryLegacyLoan(id,remaining,when,accountId:accountId);
  await setAuxiliaryLoanSettled(id,settled:true);
  return;
 }
 if(source=='member_legacy'||source=='managed_legacy'){await settleLegacyLoan(id,when,accountId:accountId);return;}
 throw ArgumentError('نوع وام برای تسویه شناخته‌شده نیست: $source');
}
Future<void> updateLoanRecord({required String source,required int id,required int principal,required int remaining,required DateTime issuedAt,required String note,String borrowerName='',String? scheduleJson})async{
 if(source=='standard'){await updateLoan(id,principal:principal,issuedAt:issuedAt,note:note);return;}
 if(source=='member_legacy'){await updateMemberLegacyLoan(id,borrowerName:borrowerName,principal:principal,remaining:remaining,issuedAt:issuedAt.toIso8601String(),note:note);return;}
 if(source=='managed_legacy'||source=='auxiliary_legacy'){await updateManagedLegacyLoan(id,borrowerName:borrowerName,principal:principal,remaining:remaining,issuedAt:issuedAt.toIso8601String(),note:note,scheduleJson:scheduleJson);return;}
 throw ArgumentError('نوع وام برای ویرایش شناخته‌شده نیست: $source');
}
Future<void> deleteLoanRecord({required String source,required int id,int? accountId})async{
 if(source=='standard'){await deleteLoan(id);return;}
 if(source=='member_legacy'){await deleteMemberLegacyLoan(id);return;}
 if(source=='managed_legacy'||source=='auxiliary_legacy'){await deleteManagedLegacyLoan(id,accountId:accountId);return;}
 throw ArgumentError('نوع وام برای حذف شناخته‌شده نیست: $source');
}
Future<int> historicalLoanTotal(int fundId)async{
 final d=await database;
 final rows=await d.query('historical_loan_totals',columns:['amount'],where:'fund_id=?',whereArgs:[fundId],limit:1);
 return rows.isEmpty?0:(rows.first['amount'] as num).toInt();
}
Future<void> setHistoricalLoanTotal(int fundId,int amount)async{
 if(amount<0)throw ArgumentError('مبلغ نمی‌تواند منفی باشد.');
 final d=await database;
 await d.insert('historical_loan_totals',{'fund_id':fundId,'amount':amount,'updated_at':DateTime.now().toIso8601String()},conflictAlgorithm:ConflictAlgorithm.replace);
}
Future<List<Map<String,Object?>>> historicalLoanEntries(int fundId)async{
 final d=await database;
 return d.query('historical_loan_entries',where:'fund_id=?',whereArgs:[fundId],orderBy:'id DESC');
}
Future<int> saveHistoricalLoanEntry({int? id,required int fundId,required int amount,String issuedDate='',String note=''})async{
 if(amount<=0)throw ArgumentError('مبلغ وام باید بیشتر از صفر باشد.');
 final d=await database;
 final values={'fund_id':fundId,'amount':amount,'issued_date':issuedDate.trim(),'note':note.trim(),'created_at':DateTime.now().toIso8601String()};
 if(id==null)return d.insert('historical_loan_entries',values);
 await d.update('historical_loan_entries',values,where:'id=? AND fund_id=?',whereArgs:[id,fundId]);
 return id;
}
Future<void> deleteHistoricalLoanEntry(int id,int fundId)async{
 final d=await database;
 await d.delete('historical_loan_entries',where:'id=? AND fund_id=?',whereArgs:[id,fundId]);
}
Future<int> totalLoansIssued(int fundId)async{
 final d=await database;
 // اصل وام‌های ثبت‌شده در جدول جاری
 final current=(await d.rawQuery(
  'SELECT COALESCE(SUM(principal),0) total FROM loans WHERE fund_id=?',[fundId]
 )).first['total'] as num;
 // همه سوابق وام قدیمی، اعم از عضو، غیرعضو و صندوق‌های متفرقه.
 // اصل وام فقط یک‌بار شمرده می‌شود و مانده/اقساط مبنای این شاخص نیست.
 final legacy=(await d.rawQuery(
  'SELECT COALESCE(SUM(principal),0) total FROM legacy_loan_records WHERE fund_id=?',[fundId]
 )).first['total'] as num;
 // وام‌های جدید صندوق‌های متفرقه که به‌صورت گردش مستقل ثبت شده‌اند.
 // ردیف‌های متصل به وام قدیمی در جدول بالا شمرده شده‌اند و دوباره اضافه نمی‌شوند.
 final auxiliary=(await d.rawQuery(
  "SELECT COALESCE(SUM(amount),0) total FROM auxiliary_fund_transactions WHERE fund_id=? AND type='loan_given' AND legacy_loan_id IS NULL",
  [fundId]
 )).first['total'] as num;
 final manualHistorical=(await d.rawQuery(
  'SELECT COALESCE(SUM(amount),0) total FROM historical_loan_entries WHERE fund_id=?',[fundId]
 )).first['total'] as num;
 final aggregateHistorical=(await d.rawQuery(
  'SELECT COALESCE(SUM(amount),0) total FROM historical_loan_totals WHERE fund_id=?',[fundId]
 )).first['total'] as num;
 // مبلغ تجمیعی فقط برای وام‌هایی است که جزئیاتشان در ثبت تکی موجود نیست؛
 // بنابراین دو روش مکمل‌اند و هر دو باید با هم جمع شوند.
 final historicalTotal=manualHistorical.toInt()+aggregateHistorical.toInt();
 return current.toInt()+legacy.toInt()+auxiliary.toInt()+historicalTotal;
}

Future<List<Map<String,Object?>>> memberOutstandingLegacyLoans(int fundId,{int? memberId})async{
 final d=await database;
 final memberWhere=memberId==null?'fund_id=?':'fund_id=? AND id=?';
 final members=await d.query('members',where:memberWhere,whereArgs:memberId==null?[fundId]:[fundId,memberId]);
 final result=<Map<String,Object?>>[];
 for(final member in members){
  final id=member['id'] as int;
  final summaryRows=await d.rawQuery("SELECT COALESCE(SUM(amount),0) total FROM transactions WHERE fund_id=? AND member_id=? AND type='opening_loan'",[fundId,id]);
  final summaryBalance=(summaryRows.first['total'] as num).toInt();
  final details=await d.query('legacy_loan_records',where:"fund_id=? AND member_id=? AND record_kind='legacy'",whereArgs:[fundId,id],orderBy:'source_sheet,source_row');
  // اگر ریزوام‌های عضو موجود است، هر وام مستقل نمایش داده می‌شود؛
  // جمع خلاصه فقط برای اعضایی استفاده می‌شود که هیچ ریزوامی ندارند.
  if(details.isNotEmpty){
   result.addAll(details.where((row)=>((row['remaining'] as num?)?.toInt()??0)!=0)
    .map((row)=>{...row,'member_name':member['name'],'is_summary':false}));
   continue;
  }
  if(summaryBalance>0){
   result.add({
    'fund_id':fundId,'member_id':id,'member_name':member['name'],'borrower_name':member['name'],
    'loan_label':'وام قبلی','principal':null,'remaining':summaryBalance,
    'issued_at_raw':'','source_sheet':'خلاصه اطلاعات عضو','source_row':0,
    'record_kind':'legacy_summary','schedule_json':'[]','is_summary':true,
   });
  }
 }
 return result;
}

Future<void> _syncMemberLegacyLoanBalance(Transaction tx,int fundId,int memberId,int delta)async{
 final rows=await tx.query('transactions',where:"fund_id=? AND member_id=? AND type='opening_loan'",whereArgs:[fundId,memberId],orderBy:'id');final current=rows.fold<int>(0,(s,r)=>s+((r['amount'] as num?)?.toInt()??0));final target=(current+delta).clamp(0,1<<60).toInt();
 if(rows.isEmpty){if(target>0){final account=await tx.query('fund_accounts',where:'fund_id=? AND active=1',whereArgs:[fundId],orderBy:'is_default DESC,id',limit:1);await tx.insert('transactions',{'fund_id':fundId,'member_id':memberId,'type':'opening_loan','amount':target,'date':DateTime.now().toIso8601String(),'period':'member-legacy-loan-balance','method':'مانده وام','note':'مانده وام‌های قبلی عضو','account_id':account.isEmpty?null:account.first['id'],'created_at':DateTime.now().toIso8601String()});}return;}
 await tx.update('transactions',{'amount':target},where:'id=?',whereArgs:[rows.first['id']]);for(final extra in rows.skip(1)){await tx.delete('transactions',where:'id=?',whereArgs:[extra['id']]);}
}
Future<int> addMemberLegacyLoan({required int fundId,required int memberId,required int principal,required int remaining,required DateTime issuedAt,required String label,required String note})async{
 if(principal<=0||remaining<0||remaining>principal)throw ArgumentError('اصل و مانده وام معتبر نیست.');
 final d=await database;
 return d.transaction((tx)async{
  final members=await tx.query('members',where:'id=? AND fund_id=?',whereArgs:[memberId,fundId],limit:1);
  if(members.isEmpty)throw StateError('عضو انتخاب‌شده در این صندوق پیدا نشد.');
  final settled=remaining==0;
  final id=await tx.insert('legacy_loan_records',{
   'fund_id':fundId,'member_id':memberId,'borrower_name':(members.first['name']??'').toString(),
   'guarantor_name':note.trim(),'loan_label':label.trim(),'principal':principal,'remaining':remaining,
   'issued_at_raw':issuedAt.toIso8601String(),'source_sheet':'ثبت دستی وام قبلی',
   'source_row':DateTime.now().microsecondsSinceEpoch,'record_kind':settled?'legacy_settled':'legacy',
   'schedule_json':'[]','auxiliary_fund_id':null,
  });
  await _syncMemberLegacyLoanBalance(tx,fundId,memberId,remaining);
  await tx.insert('audit_log',{'entity':'member_legacy_loan','entity_id':id,'action':'create_manual_previous','details':'principal:$principal • remaining:$remaining • issued:$issuedAt','created_at':DateTime.now().toIso8601String()});
  return id;
 });
}
Future<void> updateMemberLegacyLoan(int id,{required String borrowerName,required int principal,required int remaining,required String issuedAt,required String note})async{
 final d=await database;await d.transaction((tx)async{final rows=await tx.query('legacy_loan_records',where:'id=? AND member_id IS NOT NULL',whereArgs:[id],limit:1);if(rows.isEmpty)throw StateError('وام پیدا نشد.');final old=rows.first;final oldRemaining=(old['remaining'] as num?)?.toInt()??0;if(principal<=0||remaining<0||remaining>principal)throw ArgumentError('اصل وام و مانده آن معتبر نیست.');await tx.update('legacy_loan_records',{'borrower_name':borrowerName.trim(),'principal':principal,'remaining':remaining,'issued_at_raw':issuedAt.trim(),'guarantor_name':note.trim()},where:'id=?',whereArgs:[id]);await _syncMemberLegacyLoanBalance(tx,(old['fund_id'] as num).toInt(),(old['member_id'] as num).toInt(),remaining-oldRemaining);await tx.insert('audit_log',{'entity':'member_legacy_loan','entity_id':id,'action':'update','details':'principal:$principal • remaining:$remaining','created_at':DateTime.now().toIso8601String()});});
}
Future<void> payMemberLegacyInstallment(int id,int installmentIndex,int amount,DateTime date,{int? accountId})async{
 await payManagedLegacyInstallment(id,installmentIndex,amount,date,accountId:accountId);
}
Future<void> payMemberLegacyLoan(int id,int amount,DateTime date,{int? accountId})async{
 final d=await database;
 await d.transaction((tx)async{
  final rows=await tx.query('legacy_loan_records',where:'id=? AND member_id IS NOT NULL',whereArgs:[id],limit:1);
  if(rows.isEmpty)throw StateError('وام پیدا نشد.');
  final loan=rows.first;
  final remaining=(loan['remaining'] as num?)?.toInt()??0;
  if(amount<=0||amount>remaining)throw ArgumentError('مبلغ پرداخت نامعتبر است.');
  final accounts=await tx.query('fund_accounts',where:'fund_id=? AND active=1',whereArgs:[loan['fund_id']],orderBy:'is_default DESC,id',limit:1);
  final resolvedAccount=accountId??(accounts.isEmpty?null:accounts.first['id']);
  if(resolvedAccount==null)throw StateError('حساب بانکی فعال برای صندوق تعریف نشده است.');
  var scheduleJson=loan['schedule_json'] as String?;
  try{
   final decoded=jsonDecode(scheduleJson??'[]');
   if(decoded is List){
    final schedule=decoded.map((e)=>e is Map?Map<String,dynamic>.from(e):<String,dynamic>{}).toList();
    var left=amount;
    for(final item in schedule){
     int number(dynamic value){if(value is Map&&value['cached']!=null)return number(value['cached']);if(value is num)return value.toInt();var raw=value?.toString()??'';const fa='۰۱۲۳۴۵۶۷۸۹',ar='٠١٢٣٤٥٦٧٨٩',en='0123456789';for(var i=0;i<10;i++){raw=raw.replaceAll(fa[i],en[i]).replaceAll(ar[i],en[i]);}return int.tryParse(raw.replaceAll(',','').replaceAll('٬','').replaceAll(' ',''))??0;}
     final factor=item['unit']=='toman'?1:1000, installmentAmount=number(item['amount'])*factor;
     final paid=(item['paid_amount'] as num?)?.toInt()??(item['paid']==null?0:installmentAmount);
     final open=(installmentAmount-paid).clamp(0,1<<60).toInt();
     if(open<=0||left<=0)continue;
     final now=left<open?left:open;
     item['paid_amount']=paid+now;
     if(paid+now>=installmentAmount)item['paid']=date.toIso8601String();
     left-=now;
    }
    scheduleJson=jsonEncode(schedule);
   }
  }catch(_){}
  await tx.update('legacy_loan_records',{'remaining':remaining-amount,'schedule_json':scheduleJson},where:'id=?',whereArgs:[id]);
  await _syncMemberLegacyLoanBalance(tx,(loan['fund_id'] as num).toInt(),(loan['member_id'] as num).toInt(),-amount);
  await tx.rawUpdate('UPDATE fund_accounts SET current_balance=current_balance+? WHERE id=? AND fund_id=?',[amount,resolvedAccount,loan['fund_id']]);await tx.insert('transactions',{'fund_id':loan['fund_id'],'member_id':loan['member_id'],'type':'loan_payment','amount':amount,'date':date.toIso8601String(),'period':'member-legacy-loan:$id:payment:${DateTime.now().microsecondsSinceEpoch}','method':'بازپرداخت وام','note':'پرداخت قسط وام قبلی','account_id':resolvedAccount,'account_balance_effect':amount,'created_at':DateTime.now().toIso8601String()});
  await tx.insert('audit_log',{'entity':'member_legacy_loan','entity_id':id,'action':'payment','details':'$amount • remaining:${remaining-amount}','created_at':DateTime.now().toIso8601String()});
 });
}
Future<void> deleteMemberLegacyLoan(int id)async{
 final d=await database;await d.transaction((tx)async{
  final rows=await tx.query('legacy_loan_records',where:'id=? AND member_id IS NOT NULL',whereArgs:[id],limit:1);if(rows.isEmpty)return;
  final loan=rows.first;final remaining=(loan['remaining'] as num?)?.toInt()??0;final fundId=(loan['fund_id'] as num).toInt();final memberId=(loan['member_id'] as num).toInt();
  await _syncMemberLegacyLoanBalance(tx,fundId,memberId,-remaining);
  final linked=await tx.query('transactions',where:'period LIKE ? OR period LIKE ? OR period LIKE ? OR period LIKE ?',whereArgs:['member-legacy-loan:$id:%','managed-legacy-loan:$id:%','managed-legacy-loan-adjustment:$id:%','auxiliary-legacy-loan:$id:%']);
  for(final row in linked){await tx.insert('audit_log',{'entity':'transaction','entity_id':row['id'],'action':'delete_with_member_legacy_loan','details':'loan:$id • ${row['type']}:${row['amount']}','created_at':DateTime.now().toIso8601String()});}
  await tx.delete('transactions',where:'period LIKE ? OR period LIKE ? OR period LIKE ? OR period LIKE ?',whereArgs:['member-legacy-loan:$id:%','managed-legacy-loan:$id:%','managed-legacy-loan-adjustment:$id:%','auxiliary-legacy-loan:$id:%']);
  await tx.delete('auxiliary_fund_transactions',where:'legacy_loan_id=?',whereArgs:[id]);
  await tx.insert('audit_log',{'entity':'member_legacy_loan','entity_id':id,'action':'delete','details':'principal:${loan['principal']} • remaining:$remaining','created_at':DateTime.now().toIso8601String()});
  await tx.delete('legacy_loan_records',where:'id=?',whereArgs:[id]);
 });
}

Future<List<Map<String,Object?>>> memberBalancesByType(int fundId,String type)async{
 final d=await database;
 final rows=await d.rawQuery(
  "SELECT m.id,m.name,COALESCE(SUM(CASE WHEN ?='saving' AND t.type IN ('saving_in','opening_saving') THEN t.amount WHEN ?='saving' AND t.type='saving_out' THEN -t.amount WHEN ?='grant' AND t.type='grant' THEN t.amount WHEN ?='grant' AND t.type='grant_out' THEN -t.amount ELSE 0 END),0) total FROM members m JOIN transactions t ON t.member_id=m.id AND t.fund_id=m.fund_id WHERE m.fund_id=? AND ((?='grant' AND t.type IN ('grant','grant_out')) OR (?='saving' AND t.type IN ('saving_in','saving_out','opening_saving'))) GROUP BY m.id,m.name HAVING total>0 ORDER BY total DESC,m.name",
  [type,type,type,type,fundId,type,type]);
 return rows;
}
Future<List<Map<String,Object?>>> managedLegacyLoans(int fundId,String kind)async{
 final d=await database;
 if(kind=='husseinzadeh') return d.query('legacy_loan_records',where:'fund_id=? AND record_kind=?',whereArgs:[fundId,kind],orderBy:'source_row');
 return d.rawQuery("SELECT * FROM legacy_loan_records WHERE fund_id=? AND member_id IS NULL AND ((record_kind='legacy' AND source_sheet LIKE 'شماره%') OR record_kind='miscellaneous') ORDER BY source_row",[fundId]);
}
Future<int> addManagedLegacyLoan({required int fundId,required String borrowerName,required int principal,required int remaining,required String issuedAt,required String note,required String kind,String scheduleJson='[]',int? accountId})async{
 final d=await database;
 return d.transaction((tx)async{
  int? auxiliaryFundId;
  if(kind=='husseinzadeh'){
   final groups=await tx.query('auxiliary_funds',where:'fund_id=? AND name LIKE ?',whereArgs:[fundId,'%حسین%'],orderBy:'id',limit:1);
   if(groups.isNotEmpty){auxiliaryFundId=(groups.first['id'] as num).toInt();}
   else{auxiliaryFundId=await tx.insert('auxiliary_funds',{'fund_id':fundId,'name':'صندوق حسین‌زاده','opening_balance':0,'active':1,'created_at':DateTime.now().toIso8601String()});}
  }
  final loanId=await tx.insert('legacy_loan_records',{
   'fund_id':fundId,'member_id':null,'borrower_name':borrowerName.trim(),'guarantor_name':note.trim(),
   'loan_label':kind=='husseinzadeh'?'وام صندوق حسین‌زاده':'وام متفرقه صندوق',
   'principal':principal,'remaining':remaining,'issued_at_raw':issuedAt.trim(),
   'source_sheet':kind=='husseinzadeh'?'صندوق شخصی حسین‌زاده':'وام متفرقه',
   'source_row':DateTime.now().microsecondsSinceEpoch,'record_kind':kind,
   'auxiliary_fund_id':auxiliaryFundId,'schedule_json':scheduleJson,
  });
  final accounts=await tx.query('fund_accounts',where:'fund_id=? AND active=1',whereArgs:[fundId],orderBy:'is_default DESC,id',limit:1);
  if(accounts.isEmpty)throw StateError('حساب بانکی فعال برای صندوق تعریف نشده است.');
  final resolvedAccountId=accountId??(accounts.first['id'] as int);
  final issueDate=parseLegacyDate(issuedAt)??DateTime.now();
  final createdAt=DateTime.now().toIso8601String();
  await tx.insert('transactions',{'fund_id':fundId,'member_id':null,'type':'loan_given','amount':principal,'date':issueDate.toIso8601String(),'period':'managed-legacy-loan:$loanId:disbursement','method':'پرداخت وام','note':'پرداخت اصل وام: ${borrowerName.trim()}','account_id':resolvedAccountId,'created_at':createdAt});
  final alreadyRepaid=principal-remaining;
  if(alreadyRepaid>0){
   await tx.insert('transactions',{'fund_id':fundId,'member_id':null,'type':'loan_payment','amount':alreadyRepaid,'date':issueDate.toIso8601String(),'period':'managed-legacy-loan:$loanId:opening-repayment','method':'ثبت مانده قبلی','note':'بازپرداخت‌های قبلی ثبت‌شده هنگام ورود وام: ${borrowerName.trim()}','account_id':resolvedAccountId,'created_at':createdAt});
  }
  await tx.insert('audit_log',{'entity':'legacy_loan','entity_id':loanId,'action':'create','details':'borrower:${borrowerName.trim()} • principal:$principal • remaining:$remaining','created_at':DateTime.now().toIso8601String()});
  return loanId;
 });
}
Future<void> updateManagedLegacyLoan(int id,{required String borrowerName,required int principal,required int remaining,required String issuedAt,required String note,String? scheduleJson})async{
 final d=await database;
 await d.transaction((tx)async{
  final rows=await tx.query('legacy_loan_records',where:'id=? AND member_id IS NULL',whereArgs:[id],limit:1);
  if(rows.isEmpty)return;
  final old=rows.first;
  final oldRemaining=(old['remaining'] as num?)?.toInt()??0;
  if(principal<0||remaining<0||remaining>principal)throw ArgumentError('اصل وام و مانده آن معتبر نیست.');
  await tx.update('legacy_loan_records',{
   'borrower_name':borrowerName.trim(),'principal':principal,'remaining':remaining,
   'issued_at_raw':issuedAt.trim(),'guarantor_name':note.trim(),if(old['auxiliary_fund_id']!=null)'record_kind':remaining==0?'auxiliary_settled':((old['record_kind']=='auxiliary_settled')?'miscellaneous':(old['record_kind']??'miscellaneous')),if(scheduleJson!=null)'schedule_json':scheduleJson
  },where:'id=?',whereArgs:[id]);
  final linked=await tx.query('transactions',where:'period LIKE ? OR period LIKE ?',whereArgs:['managed-legacy-loan:$id:%','auxiliary-legacy-loan:$id:%']);
  final baseRows=linked.where((row)=>row['type']=='loan_given'&&((row['period'] as String?)??'').startsWith('managed-legacy-loan:$id')).toList();
  if(baseRows.isNotEmpty){
   for(final row in linked){await tx.insert('audit_log',{'entity':'transaction','entity_id':row['id'],'action':'rebuild_legacy_loan','details':'loan:$id • ${row['type']}:${row['amount']}','created_at':DateTime.now().toIso8601String()});}
   final accountId=baseRows.first['account_id']??(await tx.query('fund_accounts',where:'fund_id=? AND active=1',whereArgs:[old['fund_id']],orderBy:'is_default DESC,id',limit:1)).first['id'];
   final actualPayments=linked.where((row)=>row['type']=='loan_payment'&&!((row['period'] as String?)??'').endsWith(':opening-repayment')).fold<int>(0,(sum,row)=>sum+((row['amount'] as num?)?.toInt()??0));
   await tx.delete('transactions',where:'period=? OR period=?',whereArgs:['managed-legacy-loan:$id:disbursement','managed-legacy-loan:$id:opening-repayment']);
   final issueDate=parseLegacyDate(issuedAt)??DateTime.now();
   final createdAt=DateTime.now().toIso8601String();
   await tx.insert('transactions',{'fund_id':old['fund_id'],'member_id':null,'type':'loan_given','amount':principal,'date':issueDate.toIso8601String(),'period':'managed-legacy-loan:$id:disbursement','method':'پرداخت وام','note':'پرداخت اصل وام: ${borrowerName.trim()}','account_id':accountId,'created_at':createdAt});
   final repaid=(principal-remaining-actualPayments).clamp(0,principal).toInt();
   if(repaid>0)await tx.insert('transactions',{'fund_id':old['fund_id'],'member_id':null,'type':'loan_payment','amount':repaid,'date':issueDate.toIso8601String(),'period':'managed-legacy-loan:$id:opening-repayment','method':'ثبت مانده قبلی','note':'بازپرداخت‌های قبلی هنگام ثبت وام: ${borrowerName.trim()}','account_id':accountId,'created_at':createdAt});
  }else if(old['record_kind']=='legacy'&&(((old['source_sheet'] as String?)??'').replaceAll(' ','').startsWith('شماره4'))){
   await tx.delete('transactions',where:'period LIKE ? OR period LIKE ?',whereArgs:['managed-legacy-loan%:$id%','auxiliary-legacy-loan:$id:%']);
  }else{
   final delta=oldRemaining-remaining;
   if(delta!=0){
    final accounts=await tx.query('fund_accounts',where:'fund_id=? AND active=1',whereArgs:[old['fund_id']],orderBy:'is_default DESC,id',limit:1);
    if(accounts.isEmpty)throw StateError('حساب بانکی فعال برای صندوق تعریف نشده است.');
    await tx.insert('transactions',{'fund_id':old['fund_id'],'member_id':null,'type':delta>0?'loan_payment':'loan_given','amount':delta.abs(),'date':DateTime.now().toIso8601String(),'period':'managed-legacy-loan-adjustment:$id:${DateTime.now().microsecondsSinceEpoch}','method':'اصلاح مانده وام','note':'اصلاح مانده وام: ${borrowerName.trim()}','account_id':accounts.first['id'],'created_at':DateTime.now().toIso8601String()});
   }
  }
  await tx.insert('audit_log',{'entity':'legacy_loan','entity_id':id,'action':'update','details':'principal:$principal • remaining:$remaining • borrower:${borrowerName.trim()}','created_at':DateTime.now().toIso8601String()});
 });
}
Future<void> payLoanAmount(int loanId,int amount,DateTime date,{int? accountId})async{
 final d=await database;
 final loanRows=await d.query('loans',where:'id=?',whereArgs:[loanId],limit:1);
 if(loanRows.isEmpty)throw StateError('وام پیدا نشد.');
 final loan=loanRows.first;
 final resolvedAccount=accountId??await defaultAccountId(loan['fund_id'] as int);
 await d.transaction((tx)async{
  final rows=await tx.query('installments',where:'loan_id=?',whereArgs:[loanId],orderBy:'due_date,id');
  final total=rows.fold<int>(0,(sum,row)=>sum+((row['amount'] as num).toInt()-(row['paid_amount'] as num).toInt()));
  if(amount<=0||amount>total)throw ArgumentError('مبلغ پرداخت باید بیشتر از صفر و حداکثر برابر مانده وام باشد.');
  var left=amount;
  for(final row in rows){
   if(left<=0)break;
   final due=(row['amount'] as num).toInt()-(row['paid_amount'] as num).toInt();
   if(due<=0)continue;
   final paidNow=left<due?left:due;
   final paid=(row['paid_amount'] as num).toInt()+paidNow;
   await tx.update('installments',{'paid_amount':paid,'paid_at':paid==(row['amount'] as num).toInt()?date.toIso8601String():null},where:'id=?',whereArgs:[row['id']]);
   left-=paidNow;
  }
  await tx.rawUpdate('UPDATE fund_accounts SET current_balance=current_balance+? WHERE id=? AND fund_id=?',[amount,resolvedAccount,loan['fund_id']]);await tx.insert('transactions',{'fund_id':loan['fund_id'],'member_id':loan['member_id'],'type':'loan_payment','amount':amount,'loan_id':loanId,'date':date.toIso8601String(),'period':'','method':'پرداخت چند قسط یکجا','note':'پرداخت چند قسط وام شماره $loanId','account_id':resolvedAccount,'account_balance_effect':amount,'created_at':DateTime.now().toIso8601String()});
  final open=(await tx.rawQuery('SELECT COUNT(*) count FROM installments WHERE loan_id=? AND paid_amount<amount',[loanId])).first['count'] as int;
  if(open==0)await tx.update('loans',{'status':'closed'},where:'id=?',whereArgs:[loanId]);
  await tx.insert('audit_log',{'entity':'loan','entity_id':loanId,'action':'bulk_payment','details':'$amount','created_at':DateTime.now().toIso8601String()});
 });
}
Future<void> settleCurrentLoanWithoutPayment(int loanId)async{
 final d=await database;
 await d.transaction((tx)async{
  final loans=await tx.query('loans',where:'id=?',whereArgs:[loanId],limit:1);
  if(loans.isEmpty)throw StateError('وام پیدا نشد.');
  final installments=await tx.query('installments',where:'loan_id=?',whereArgs:[loanId]);
  final remaining=installments.fold<int>(0,(sum,row)=>sum+((row['amount'] as num).toInt()-(row['paid_amount'] as num).toInt()).clamp(0,1<<60).toInt());
  if(remaining>0)throw StateError('این وام هنوز مانده دارد؛ برای تسویه باید وجه دریافت شود.');
  await tx.update('loans',{'status':'closed'},where:'id=?',whereArgs:[loanId]);
  await tx.insert('audit_log',{'entity':'loan','entity_id':loanId,'action':'settle_zero_balance','details':'remaining:0; no payment transaction created','created_at':DateTime.now().toIso8601String()});
 });
}
Future<void> payManagedLegacyInstallment(int id,int installmentIndex,int amount,DateTime date,{int? accountId})async{
 final d=await database;
 await d.transaction((tx)async{
  final rows=await tx.query('legacy_loan_records',where:'id=?',whereArgs:[id],limit:1);
  if(rows.isEmpty)throw StateError('وام پیدا نشد.');
  final loan=rows.first;
  final decoded=jsonDecode((loan['schedule_json'] as String?)??'[]');
  if(decoded is! List||installmentIndex<0||installmentIndex>=decoded.length)throw StateError('قسط پیدا نشد.');
  final schedule=decoded.map((e)=>e is Map?Map<String,dynamic>.from(e):<String,dynamic>{}).toList();
  final item=schedule[installmentIndex];
  int number(dynamic value){
   if(value is Map&&value['cached']!=null)return number(value['cached']);
   if(value is num)return value.toInt();
   var raw=value?.toString()??'';
   const fa='۰۱۲۳۴۵۶۷۸۹',ar='٠١٢٣٤٥٦٧٨٩',en='0123456789';
   for(var i=0;i<10;i++){raw=raw.replaceAll(fa[i],en[i]).replaceAll(ar[i],en[i]);}
   return int.tryParse(raw.replaceAll(',','').replaceAll('٬','').replaceAll(' ',''))??0;
  }
  final factor=item['unit']=='toman'?1:1000;
  final installmentAmount=number(item['amount'])*factor;
  final alreadyPaid=(item['paid_amount'] as num?)?.toInt()??(item['paid']==null?0:installmentAmount);
  final due=(installmentAmount-alreadyPaid).clamp(0,1<<60);
  final remaining=(loan['remaining'] as num?)?.toInt()??0;
  if(amount<=0||amount>due||amount>remaining)throw ArgumentError('مبلغ پرداخت باید بیشتر از مانده همین قسط و مانده کل وام نباشد.');
  final paid=alreadyPaid+amount;
  item['paid_amount']=paid;
  if(paid>=installmentAmount)item['paid']=date.toIso8601String();
  await tx.update('legacy_loan_records',{'schedule_json':jsonEncode(schedule),'remaining':remaining-amount},where:'id=?',whereArgs:[id]);
  final memberId=(loan['member_id'] as num?)?.toInt();
  if(memberId!=null)await _syncMemberLegacyLoanBalance(tx,(loan['fund_id'] as num).toInt(),memberId,-amount);
  final accounts=await tx.query('fund_accounts',where:'fund_id=? AND active=1',whereArgs:[loan['fund_id']],orderBy:'is_default DESC,id',limit:1);
  final resolved=accountId??(accounts.isEmpty?null:accounts.first['id']);
  if(resolved==null)throw StateError('حساب بانکی فعال برای صندوق تعریف نشده است.');
  await tx.insert('transactions',{'fund_id':loan['fund_id'],'member_id':memberId,'type':'loan_payment','amount':amount,'date':date.toIso8601String(),'period':'managed-legacy-loan:$id:installment:$installmentIndex:payment:${DateTime.now().microsecondsSinceEpoch}','method':'پرداخت قسط وام','note':'پرداخت قسط ${installmentIndex+1} وام ${loan['borrower_name']??loan['loan_label']??''}','account_id':resolved,'created_at':DateTime.now().toIso8601String()});
  await tx.insert('audit_log',{'entity':'legacy_loan','entity_id':id,'action':'installment_payment','details':'installment:${installmentIndex+1} • amount:$amount • remaining:${remaining-amount}','created_at':DateTime.now().toIso8601String()});
 });
}
Future<void> settleLegacyLoan(int id,DateTime date,{int? accountId})async{
 final d=await database;
 await d.transaction((tx)async{
  final rows=await tx.query('legacy_loan_records',where:'id=?',whereArgs:[id],limit:1);
  if(rows.isEmpty)throw StateError('وام پیدا نشد.');
  final loan=rows.first;
  final remaining=(loan['remaining'] as num?)?.toInt()??0;
  final memberId=(loan['member_id'] as num?)?.toInt();
  final updates=<String,Object?>{'remaining':0};
  if(memberId!=null||loan['auxiliary_fund_id']==null)updates['record_kind']='legacy_settled';else updates['record_kind']='auxiliary_settled';
  // فقط در تسویه دارای مانده، اقساط پرداخت‌شده و تراکنش بازپرداخت ثبت می‌شوند.
  // اگر مانده از قبل صفر است، صرفاً وضعیت رکورد عوض می‌شود.
  if(remaining>0){
   final decoded=jsonDecode((loan['schedule_json'] as String?)??'[]');
   if(decoded is List){
    final schedule=decoded.map((e)=>e is Map?Map<String,dynamic>.from(e):<String,dynamic>{}).toList();
    for(final item in schedule){
     int number(dynamic value){
      if(value is Map&&value['cached']!=null)return number(value['cached']);
      if(value is num)return value.toInt();
      var raw=value?.toString()??'';
      const fa='۰۱۲۳۴۵۶۷۸۹',ar='٠١٢٣٤٥٦٧٨٩',en='0123456789';
      for(var i=0;i<10;i++){raw=raw.replaceAll(fa[i],en[i]).replaceAll(ar[i],en[i]);}
      return int.tryParse(raw.replaceAll(',','').replaceAll('٬','').replaceAll(' ',''))??0;
     }
     final factor=item['unit']=='toman'?1:1000;
     final installmentAmount=number(item['amount'])*factor;
     if(installmentAmount>0){item['paid_amount']=installmentAmount;item['paid']=date.toIso8601String();}
    }
    updates['schedule_json']=jsonEncode(schedule);
   }
  }
  await tx.update('legacy_loan_records',updates,where:'id=?',whereArgs:[id]);
  if(memberId!=null&&remaining>0)await _syncMemberLegacyLoanBalance(tx,(loan['fund_id'] as num).toInt(),memberId,-remaining);
  if(remaining>0){
   final accounts=await tx.query('fund_accounts',where:'fund_id=? AND active=1',whereArgs:[loan['fund_id']],orderBy:'is_default DESC,id',limit:1);
   final resolved=accountId??(accounts.isEmpty?null:accounts.first['id']);
   if(resolved==null)throw StateError('حساب بانکی فعال برای صندوق تعریف نشده است.');
   await tx.insert('transactions',{'fund_id':loan['fund_id'],'member_id':memberId,'type':'loan_payment','amount':remaining,'date':date.toIso8601String(),'period':'managed-legacy-loan:$id:settlement:${DateTime.now().microsecondsSinceEpoch}','method':'تسویه کامل وام','note':'تسویه کامل وام ${loan['borrower_name']??loan['loan_label']??''}','account_id':resolved,'created_at':DateTime.now().toIso8601String()});
  }
  await tx.insert('audit_log',{'entity':'legacy_loan','entity_id':id,'action':'settle','details':'remaining:$remaining','created_at':DateTime.now().toIso8601String()});
 });
}
Future<void> payManagedLegacyLoan(int id,int amount,DateTime date,{int? accountId})async{
 final d=await database;
 await d.transaction((tx)async{
  final rows=await tx.query('legacy_loan_records',where:'id=? AND member_id IS NULL',whereArgs:[id],limit:1);
  if(rows.isEmpty)throw StateError('وام پیدا نشد.');
  final loan=rows.first;
  final remaining=(loan['remaining'] as num?)?.toInt()??0;
  if(amount<=0||amount>remaining)throw ArgumentError('مبلغ پرداخت باید بیشتر از صفر و حداکثر برابر مانده وام باشد.');
  final accounts=await tx.query('fund_accounts',where:'fund_id=? AND active=1',whereArgs:[loan['fund_id']],orderBy:'is_default DESC,id',limit:1);
  final resolvedAccount=accountId??(accounts.isEmpty?null:accounts.first['id']);
  if(resolvedAccount==null)throw StateError('حساب بانکی فعال برای صندوق تعریف نشده است.');
  var scheduleJson=loan['schedule_json'] as String?;
  try{
   final decoded=jsonDecode(scheduleJson??'[]');
   if(decoded is List){
    final schedule=decoded.map((e)=>e is Map?Map<String,dynamic>.from(e):<String,dynamic>{}).toList();
    var left=amount;
    for(final item in schedule){
     int number(dynamic value){if(value is Map&&value['cached']!=null)return number(value['cached']);if(value is num)return value.toInt();var raw=value?.toString()??'';const fa='۰۱۲۳۴۵۶۷۸۹',ar='٠١٢٣٤٥٦٧٨٩',en='0123456789';for(var i=0;i<10;i++){raw=raw.replaceAll(fa[i],en[i]).replaceAll(ar[i],en[i]);}return int.tryParse(raw.replaceAll(',','').replaceAll('٬','').replaceAll(' ',''))??0;}
     final factor=item['unit']=='toman'?1:1000, installmentAmount=number(item['amount'])*factor;
     final paid=(item['paid_amount'] as num?)?.toInt()??(item['paid']==null?0:installmentAmount);
     final open=(installmentAmount-paid).clamp(0,1<<60).toInt();
     if(open<=0||left<=0)continue;
     final now=left<open?left:open;
     item['paid_amount']=paid+now;
     if(paid+now>=installmentAmount)item['paid']=date.toIso8601String();
     left-=now;
    }
    scheduleJson=jsonEncode(schedule);
   }
  }catch(_){}
  await tx.update('legacy_loan_records',{'remaining':remaining-amount,'schedule_json':scheduleJson},where:'id=?',whereArgs:[id]);
  await tx.rawUpdate('UPDATE fund_accounts SET current_balance=current_balance+? WHERE id=? AND fund_id=?',[amount,resolvedAccount,loan['fund_id']]);await tx.insert('transactions',{'fund_id':loan['fund_id'],'member_id':null,'type':'loan_payment','amount':amount,'date':date.toIso8601String(),'period':'managed-legacy-loan:$id:payment:${DateTime.now().microsecondsSinceEpoch}','method':'دریافت قسط وام','note':'دریافت قسط از ${loan['borrower_name']}','account_id':resolvedAccount,'account_balance_effect':amount,'created_at':DateTime.now().toIso8601String()});
  await tx.insert('audit_log',{'entity':'legacy_loan','entity_id':id,'action':'payment','details':'$amount • remaining:${remaining-amount}','created_at':DateTime.now().toIso8601String()});
 });
}
Future<void> deleteManagedLegacyLoan(int id,{int? accountId})async{
 final d=await database;
 await d.transaction((tx)async{
  final rows=await tx.query('legacy_loan_records',where:'id=? AND member_id IS NULL',whereArgs:[id],limit:1);
  if(rows.isEmpty)return;
  final loan=rows.first;
  final isHistoricalAuxiliary=((loan['source_sheet'] as String?)??'').startsWith('سابقه صندوق متفرقه:');
  if(isHistoricalAuxiliary){
   final auxiliaryLinked=await tx.query('auxiliary_fund_transactions',where:'legacy_loan_id=?',whereArgs:[id]);
   for(final row in auxiliaryLinked){await tx.insert('audit_log',{'entity':'auxiliary_transaction','entity_id':row['id'],'action':'detach_from_deleted_historical_loan','details':'loan:$id; bank receipt retained','created_at':DateTime.now().toIso8601String()});}
   // Historical loan entries did not create an original bank disbursement.
   // Keep real repayments in the main bank ledger so deleting the loan does not alter cash.
   await tx.delete('auxiliary_fund_transactions',where:'legacy_loan_id=?',whereArgs:[id]);
   await tx.insert('audit_log',{'entity':'legacy_loan','entity_id':id,'action':'delete_historical_auxiliary','details':'borrower:${loan['borrower_name']} • principal:${loan['principal']} • remaining:${loan['remaining']}','created_at':DateTime.now().toIso8601String()});
   await tx.delete('legacy_loan_records',where:'id=? AND member_id IS NULL',whereArgs:[id]);
   return;
  }
  final linked=await tx.query('transactions',where:'period LIKE ? OR period LIKE ?',whereArgs:['managed-legacy-loan%:$id%','auxiliary-legacy-loan:$id:%']);
  final auxiliaryLinked=await tx.query('auxiliary_fund_transactions',where:'legacy_loan_id=?',whereArgs:[id]);
  for(final row in auxiliaryLinked){await tx.insert('audit_log',{'entity':'auxiliary_transaction','entity_id':row['id'],'action':'delete_with_legacy_loan','details':'loan:$id','created_at':DateTime.now().toIso8601String()});}
  await tx.delete('auxiliary_fund_transactions',where:'legacy_loan_id=?',whereArgs:[id]);
  final hasBase=linked.any((row)=>row['type']=='loan_given'&&((row['period'] as String?)??'').startsWith('managed-legacy-loan:$id'));
  for(final row in linked){
   await tx.insert('audit_log',{'entity':'transaction','entity_id':row['id'],'action':'delete_with_legacy_loan','details':'loan:$id • ${row['type']}:${row['amount']}','created_at':DateTime.now().toIso8601String()});
  }
  final excludedFromCash=loan['record_kind']=='legacy'&&(((loan['source_sheet'] as String?)??'').replaceAll(' ','').startsWith('شماره4'));
  if(hasBase||excludedFromCash){
   await tx.delete('transactions',where:'period LIKE ? OR period LIKE ?',whereArgs:['managed-legacy-loan%:$id%','auxiliary-legacy-loan:$id:%']);
  }else{
   final remaining=(loan['remaining'] as num?)?.toInt()??0;
   if(remaining>0){
    final accounts=await tx.query('fund_accounts',where:'fund_id=? AND active=1',whereArgs:[loan['fund_id']],orderBy:'is_default DESC,id',limit:1);
    if(accounts.isEmpty)throw StateError('حساب بانکی فعال برای صندوق تعریف نشده است.');
    final resolvedAccount=accountId??(accounts.first['id'] as int);
    await tx.insert('transactions',{'fund_id':loan['fund_id'],'member_id':null,'type':'loan_payment','amount':remaining,'date':DateTime.now().toIso8601String(),'period':'managed-legacy-loan-delete:$id','method':'اصلاح حذف وام','note':'بازگشت مانده پس از حذف وام غیرعضو: ${loan['borrower_name']}','account_id':resolvedAccount,'created_at':DateTime.now().toIso8601String()});
   }
  }
  await tx.insert('audit_log',{'entity':'legacy_loan','entity_id':id,'action':'delete','details':'borrower:${loan['borrower_name']} • principal:${loan['principal']} • remaining:${loan['remaining']}','created_at':DateTime.now().toIso8601String()});
  await tx.delete('legacy_loan_records',where:'id=? AND member_id IS NULL',whereArgs:[id]);
 });
}


Future<List<Map<String,Object?>>> memberShareBalances(int fundId)async{
 final d=await database;
 return d.rawQuery("SELECT m.id,m.name,COALESCE(SUM(CASE WHEN t.type IN ('share','opening_share') THEN t.amount WHEN t.type='share_out' THEN -t.amount ELSE 0 END),0) share_balance FROM members m LEFT JOIN transactions t ON t.member_id=m.id AND t.fund_id=m.fund_id WHERE m.fund_id=? AND m.active=1 GROUP BY m.id,m.name ORDER BY m.name",[fundId]);
}
Future<Map<String,int>> fundPettyCashFromShares(int fundId,int amountPerMember,DateTime date,{int? accountId})async{
 if(amountPerMember<=0)throw ArgumentError('مبلغ هر عضو باید بیشتر از صفر باشد.');
 final d=await database;
 return d.transaction((tx)async{
  final rows=await tx.rawQuery("SELECT m.id,m.name,COALESCE(SUM(CASE WHEN t.type IN ('share','opening_share') THEN t.amount WHEN t.type='share_out' THEN -t.amount ELSE 0 END),0) share_balance FROM members m LEFT JOIN transactions t ON t.member_id=m.id AND t.fund_id=m.fund_id WHERE m.fund_id=? AND m.active=1 GROUP BY m.id,m.name ORDER BY m.name",[fundId]);
  final eligible=rows.where((r)=>(r['share_balance'] as num).toInt()>=amountPerMember).toList();
  final skipped=rows.length-eligible.length;
  if(eligible.isEmpty)throw StateError('هیچ عضو فعالی سهم کافی برای این کسر ندارد.');
  final accountRows=await tx.query('fund_accounts',columns:['id'],where:'fund_id=? AND active=1',whereArgs:[fundId],orderBy:'is_default DESC,id',limit:1);
  if(accountRows.isEmpty)throw StateError('حساب فعال صندوق پیدا نشد.');
  final resolvedAccountId=accountId??accountRows.first['id'] as int;
  final batch='petty-share-transfer:${DateTime.now().microsecondsSinceEpoch}';
  final total=amountPerMember*eligible.length;
  for(final member in eligible){
   final memberId=(member['id'] as num).toInt();
   final transactionId=await tx.insert('transactions',{'fund_id':fundId,'member_id':memberId,'type':'share_out','amount':amountPerMember,'date':date.toIso8601String(),'period':batch,'method':'انتقال به تنخواه','note':'تأمین تنخواه از محل سهم اعضا','account_id':resolvedAccountId,'created_at':DateTime.now().toIso8601String()});
   await tx.insert('audit_log',{'entity':'transaction','entity_id':transactionId,'action':'petty_cash_share_deduction','details':'member:$memberId • amount:$amountPerMember • batch:$batch','created_at':DateTime.now().toIso8601String()});
  }
  await tx.insert('petty_cash_transactions',{'fund_id':fundId,'type':'in','amount':total,'date':date.toIso8601String(),'source':'سهم اعضا','title':'تأمین تنخواه از محل سهم اعضا','note':'کسر از سهم ${eligible.length} عضو؛ مبلغ هر عضو: $amountPerMember؛ افراد با سهم ناکافی: $skipped','receipt_ref':'','account_id':null,'created_at':DateTime.now().toIso8601String()});
  await tx.insert('audit_log',{'entity':'petty_cash','entity_id':0,'action':'fund_from_member_shares','details':'members:${eligible.length} • skipped:$skipped • total:$total • batch:$batch','created_at':DateTime.now().toIso8601String()});
  return {'eligible':eligible.length,'skipped':skipped,'total':total};
 });
}
Future<List<Map<String,Object?>>> pettyCashTransactions(int fundId)async{
 final d=await database;
 return d.rawQuery('SELECT p.*,a.name account_name FROM petty_cash_transactions p LEFT JOIN fund_accounts a ON a.id=p.account_id WHERE p.fund_id=? ORDER BY p.date DESC,p.id DESC',[fundId]);
}
Future<Map<String,int>> pettyCashSummary(int fundId)async{
 final d=await database;
 final rows=await d.rawQuery("SELECT type,COALESCE(SUM(amount),0) total FROM petty_cash_transactions WHERE fund_id=? GROUP BY type",[fundId]);
 var incoming=0,outgoing=0;
 for(final row in rows){final value=(row['total'] as num).toInt();if(row['type']=='in')incoming=value;else if(row['type']=='out')outgoing=value;}
 return {'incoming':incoming,'outgoing':outgoing,'balance':incoming-outgoing};
}
Future<int> addPettyCashTransaction({required int fundId,required String type,required int amount,required DateTime date,String source='',String title='',String note='',String receiptRef='',int? accountId})async{
 if(!{'in','out'}.contains(type)||amount<=0)throw ArgumentError('نوع و مبلغ تراکنش معتبر نیست.');
 final d=await database;final resolved=accountId??await defaultAccountId(fundId);
 return d.transaction((tx)async{final rows=await tx.query('fund_accounts',where:'id=? AND fund_id=? AND active=1',whereArgs:[resolved,fundId],limit:1);if(rows.isEmpty)throw StateError('حساب انتخاب‌شده معتبر نیست.');final effect=type=='in'?amount:-amount;await tx.rawUpdate('UPDATE fund_accounts SET current_balance=current_balance+? WHERE id=? AND fund_id=?',[effect,resolved,fundId]);return tx.insert('petty_cash_transactions',{'fund_id':fundId,'type':type,'amount':amount,'date':date.toIso8601String(),'source':source.trim(),'title':title.trim(),'note':note.trim(),'receipt_ref':receiptRef.trim(),'account_id':resolved,'created_at':DateTime.now().toIso8601String()});});
}
Future<void> updatePettyCashTransaction(int id,{required String type,required int amount,required DateTime date,String source='',String title='',String note='',String receiptRef='',int? accountId})async{
 if(!{'in','out'}.contains(type)||amount<=0)throw ArgumentError('نوع و مبلغ تراکنش معتبر نیست.');
 final d=await database;
 await d.transaction((tx)async{final rows=await tx.query('petty_cash_transactions',where:'id=?',whereArgs:[id],limit:1);if(rows.isEmpty)return;final old=rows.first;final oldEffect=(old['type']=='in'?1:-1)*(old['amount'] as num).toInt();final oldAccount=(old['account_id'] as num).toInt();final newAccount=accountId??oldAccount;final newEffect=(type=='in'?1:-1)*amount;final fundId=(old['fund_id'] as num).toInt();final valid=await tx.query('fund_accounts',where:'id=? AND fund_id=? AND active=1',whereArgs:[newAccount,fundId],limit:1);if(valid.isEmpty)throw StateError('حساب انتخاب‌شده معتبر نیست.');await tx.rawUpdate('UPDATE fund_accounts SET current_balance=current_balance-? WHERE id=? AND fund_id=?',[oldEffect,oldAccount,fundId]);await tx.rawUpdate('UPDATE fund_accounts SET current_balance=current_balance+? WHERE id=? AND fund_id=?',[newEffect,newAccount,fundId]);await tx.update('petty_cash_transactions',{'type':type,'amount':amount,'date':date.toIso8601String(),'source':source.trim(),'title':title.trim(),'note':note.trim(),'receipt_ref':receiptRef.trim(),'account_id':newAccount},where:'id=?',whereArgs:[id]);});
}
Future<void> deletePettyCashTransaction(int id)async{
 final d=await database;
 await d.transaction((tx)async{
  final rows=await tx.query('petty_cash_transactions',where:'id=?',whereArgs:[id],limit:1);
  if(rows.isEmpty)return;
  final row=rows.first;
  await tx.insert('audit_log',{'entity':'petty_cash','entity_id':id,'action':'delete','details':'${row['type']} • ${row['amount']} • ${row['title']??''}','created_at':DateTime.now().toIso8601String()});
  final effect=(row['type']=='in'?1:-1)*(row['amount'] as num).toInt();await tx.rawUpdate('UPDATE fund_accounts SET current_balance=current_balance-? WHERE id=? AND fund_id=?',[effect,row['account_id'],row['fund_id']]);await tx.delete('petty_cash_transactions',where:'id=?',whereArgs:[id]);
 });
}



Future<void> _installGlobalHistoryTriggers(Database d) async {
 await d.execute('CREATE TABLE IF NOT EXISTS operation_history(id INTEGER PRIMARY KEY AUTOINCREMENT,fund_id INTEGER NOT NULL,operation_key TEXT NOT NULL,description TEXT NOT NULL,undo_payload TEXT NOT NULL,redo_payload TEXT NOT NULL,created_at TEXT NOT NULL,undone INTEGER NOT NULL DEFAULT 0,is_saved INTEGER NOT NULL DEFAULT 0)');
 final historyColumns=await d.rawQuery('PRAGMA table_info(operation_history)');
 if(!historyColumns.any((x)=>x['name']=='is_saved'))await d.execute('ALTER TABLE operation_history ADD COLUMN is_saved INTEGER NOT NULL DEFAULT 0');
 await d.execute('CREATE INDEX IF NOT EXISTS idx_operation_history_fund_state ON operation_history(fund_id,undone,id)');
 const tracked = <String>[
  'funds','fund_control_settings','fund_accounts','account_transfers','auxiliary_funds',
  'auxiliary_fund_transactions','fund_share_rates','miscellaneous_loans',
  'miscellaneous_loan_payments','petty_cash_transactions','historical_loan_totals',
  'historical_loan_entries','member_exit_records','unclaimed_money','members',
  'member_groups','transactions','loans','installments','legacy_loan_records'
 ];
 for(final table in tracked){
  final info=await d.rawQuery('PRAGMA table_info("$table")');
  if(info.isEmpty)continue;
  final cols=info.map((x)=>(x['name'] as String)).toList();
  final pkRows=info.where((x)=>(x['pk'] as num).toInt()>0).toList();
  if(pkRows.isEmpty)continue;
  final pk=pkRows.first['name'] as String;
  final jsonNew='json_object(${cols.map((c)=>"'$c',NEW.\"$c\"").join(',')})';
  final jsonOld='json_object(${cols.map((c)=>"'$c',OLD.\"$c\"").join(',')})';
  String fundExpr(String alias){
   if(cols.contains('fund_id'))return '$alias."fund_id"';
   if(table=='funds')return '$alias."id"';
   if(table=='installments')return '(SELECT fund_id FROM loans WHERE id=$alias."loan_id")';
   if(table=='miscellaneous_loan_payments')return '(SELECT fund_id FROM miscellaneous_loans WHERE id=$alias."loan_id")';
   return '0';
  }
  final fNew=fundExpr('NEW'),fOld=fundExpr('OLD');
  for(final action in ['INSERT','UPDATE','DELETE']){
   final isInsert=action=='INSERT',isDelete=action=='DELETE';
   final ref=isDelete?'OLD':'NEW';
   final fund=isInsert?fNew:isDelete?fOld:'COALESCE($fNew,$fOld)';
   final before=isInsert?'NULL':jsonOld;
   final after=isDelete?'NULL':jsonNew;
   final event="json_object('table','$table','pk',$ref.\"$pk\",'action','${action.toLowerCase()}','before',$before,'after',$after)";
   final trigger='global_history_${table}_${action.toLowerCase()}';
   await d.execute('DROP TRIGGER IF EXISTS "$trigger"');
   await d.execute('''CREATE TRIGGER "$trigger" AFTER $action ON "$table" BEGIN DELETE FROM operation_history WHERE fund_id=$fund AND undone=1 AND NOT EXISTS (SELECT 1 FROM app_settings WHERE key='global_history_suspended' AND value='1'); INSERT INTO operation_history(fund_id,operation_key,description,undo_payload,redo_payload,created_at,undone) SELECT $fund,strftime("%Y%m%d%H%M%S","now"),"$table:$action",$event,$event,datetime("now"),0 WHERE NOT EXISTS (SELECT 1 FROM app_settings WHERE key='global_history_suspended' AND value='1'); DELETE FROM operation_history WHERE fund_id=$fund AND operation_key NOT IN (SELECT operation_key FROM operation_history WHERE fund_id=$fund GROUP BY operation_key ORDER BY MAX(id) DESC LIMIT 50); END''');
  }
 }
}
Future<String> undoGlobalOperation(int fundId) async {
 final d=await database;
 final latest=await d.query('operation_history',where:'fund_id=? AND undone=0',whereArgs:[fundId],orderBy:'id DESC',limit:1);
 if(latest.isEmpty)return 'عملیاتی برای بازگشت وجود ندارد.';
 final key=latest.first['operation_key'];
 final rows=await d.query('operation_history',where:'fund_id=? AND operation_key=? AND undone=0',whereArgs:[fundId,key],orderBy:'id DESC');
 const allowed=<String>{'funds','fund_control_settings','fund_accounts','account_transfers','auxiliary_funds','auxiliary_fund_transactions','fund_share_rates','miscellaneous_loans','miscellaneous_loan_payments','petty_cash_transactions','historical_loan_totals','historical_loan_entries','member_exit_records','unclaimed_money','members','member_groups','transactions','loans','installments','legacy_loan_records'};
 await d.transaction((tx)async{
  await tx.insert('app_settings',{'key':'global_history_suspended','value':'1'},conflictAlgorithm:ConflictAlgorithm.replace);
  for(final history in rows){
   final event=Map<String,dynamic>.from(jsonDecode(history['undo_payload'] as String) as Map);
   final table=event['table'] as String;
   if(!allowed.contains(table))throw StateError('جدول تاریخچه معتبر نیست.');
   final pkInfo=await tx.rawQuery('PRAGMA table_info("$table")');
   final pk=(pkInfo.firstWhere((x)=>(x['pk'] as num).toInt()>0)['name'] as String);
   final action=event['action'] as String;
   if(action=='insert'||event['before']==null){await tx.delete(table,where:'"$pk"=?',whereArgs:[event['pk']]);}
   else{
    final row=Map<String,Object?>.from(event['before'] as Map);
    final columns=row.keys.toList();
    await tx.rawInsert('INSERT OR REPLACE INTO "$table" (${columns.map((x)=>'"$x"').join(',')}) VALUES (${List.filled(columns.length,'?').join(',')})',columns.map((x)=>row[x]).toList());
   }
  }
  await tx.update('operation_history',{'undone':1,'is_saved':0},where:'fund_id=? AND operation_key=? AND undone=0',whereArgs:[fundId,key]);
  await tx.delete('app_settings',where:'key=?',whereArgs:['global_history_suspended']);
 });
 return 'آخرین عملیات سراسری با همه تغییرات ثبت‌شده برگشت داده شد.';
}
Future<String> redoGlobalOperation(int fundId) async {
 final d=await database;
 final latest=await d.query('operation_history',where:'fund_id=? AND undone=1',whereArgs:[fundId],orderBy:'id DESC',limit:1);
 if(latest.isEmpty)return 'عملیاتی برای انجام مجدد وجود ندارد.';
 final key=latest.first['operation_key'];
 final rows=await d.query('operation_history',where:'fund_id=? AND operation_key=? AND undone=1',whereArgs:[fundId,key],orderBy:'id ASC');
 const allowed=<String>{'funds','fund_control_settings','fund_accounts','account_transfers','auxiliary_funds','auxiliary_fund_transactions','fund_share_rates','miscellaneous_loans','miscellaneous_loan_payments','petty_cash_transactions','historical_loan_totals','historical_loan_entries','member_exit_records','unclaimed_money','members','member_groups','transactions','loans','installments','legacy_loan_records'};
 await d.transaction((tx)async{
  await tx.insert('app_settings',{'key':'global_history_suspended','value':'1'},conflictAlgorithm:ConflictAlgorithm.replace);
  for(final history in rows){
   final event=Map<String,dynamic>.from(jsonDecode(history['redo_payload'] as String) as Map);
   final table=event['table'] as String;
   if(!allowed.contains(table))throw StateError('جدول تاریخچه معتبر نیست.');
   final pkInfo=await tx.rawQuery('PRAGMA table_info("$table")');
   final pk=(pkInfo.firstWhere((x)=>(x['pk'] as num).toInt()>0)['name'] as String);
   final action=event['action'] as String;
   if(action=='delete'||event['after']==null){await tx.delete(table,where:'"$pk"=?',whereArgs:[event['pk']]);}
   else{
    final row=Map<String,Object?>.from(event['after'] as Map);
    final columns=row.keys.toList();
    await tx.rawInsert('INSERT OR REPLACE INTO "$table" (${columns.map((x)=>'"$x"').join(',')}) VALUES (${List.filled(columns.length,'?').join(',')})',columns.map((x)=>row[x]).toList());
   }
  }
  await tx.update('operation_history',{'undone':0,'is_saved':0},where:'fund_id=? AND operation_key=? AND undone=1',whereArgs:[fundId,key]);
  await tx.delete('app_settings',where:'key=?',whereArgs:['global_history_suspended']);
 });
 return 'آخرین عملیات سراسری دوباره اعمال شد.';
}
Future<String> undoLatestEntry(int fundId) async {
 final d=await database;
 final txRows=await d.query('transactions',where:'fund_id=?',whereArgs:[fundId],orderBy:'created_at DESC,id DESC',limit:1);
 final pettyRows=await d.query('petty_cash_transactions',where:'fund_id=?',whereArgs:[fundId],orderBy:'created_at DESC,id DESC',limit:1);
 final miscRows=await d.rawQuery('SELECT p.*,l.fund_id FROM miscellaneous_loan_payments p JOIN miscellaneous_loans l ON l.id=p.loan_id WHERE l.fund_id=? ORDER BY p.created_at DESC,p.id DESC LIMIT 1',[fundId]);
 DateTime stamp(Map<String,Object?> row)=>DateTime.tryParse((row['created_at']??'').toString())??DateTime.fromMillisecondsSinceEpoch(0);
 int rowId(Map<String,Object?> row)=>(row['id'] as num?)?.toInt()??0;
 bool newerThan(Map<String,Object?> candidate,Map<String,Object?> current){final a=stamp(candidate),b=stamp(current);return a.isAfter(b)||(a.isAtSameMomentAs(b)&&rowId(candidate)>rowId(current));}
 String kind=''; Map<String,Object?>? latest;
 if(txRows.isNotEmpty){kind='transaction';latest=txRows.first;}
 if(pettyRows.isNotEmpty&&(latest==null||newerThan(pettyRows.first,latest))){kind='petty_cash';latest=pettyRows.first;}
 if(miscRows.isNotEmpty&&(latest==null||newerThan(miscRows.first,latest))){kind='misc_loan_payment';latest=miscRows.first;}
 if(latest==null)return 'ثبت قبلی برای بازگشت وجود ندارد.';
 if(kind=='petty_cash'){await deletePettyCashTransaction((latest['id'] as num).toInt());return 'آخرین ثبت تنخواه برگشت داده شد.';}
 if(kind=='misc_loan_payment'){await deleteMiscellaneousLoanPayment((latest['id'] as num).toInt());return 'آخرین بازپرداخت قرض متفرقه برگشت داده شد.';}
 final id=(latest['id'] as num).toInt(); final type=(latest['type']??'').toString(); final period=(latest['period']??'').toString();
 // رکورد وام صندوق فرعی در دفتر اصلی و جدول اختصاصی جفت است؛ هر دو باید یک‌جا برگردند.
 final auxMatch=RegExp(r'^aux-loan:(\d+)$').firstMatch(period);
 if(auxMatch!=null){
  final auxiliaryFundId=int.parse(auxMatch.group(1)!);
  final linked=await d.query('auxiliary_fund_transactions',where:'fund_id=? AND auxiliary_fund_id=? AND type=? AND amount=? AND date=?',whereArgs:[fundId,auxiliaryFundId,type,latest['amount'],latest['date']],orderBy:'id DESC',limit:1);
  if(linked.isEmpty)throw StateError('ثبت متناظر وام صندوق متفرقه پیدا نشد؛ برای جلوگیری از به‌هم‌ریختن حساب، بازگشت انجام نشد.');
  await deleteTransaction(id);
  await d.delete('auxiliary_fund_transactions',where:'id=?',whereArgs:[linked.first['id']]);
  return 'آخرین ثبت وام صندوق متفرقه و اثر حساب آن برگشت داده شد.';
 }
 if(type=='loan_given'){
  final loanId=(latest['loan_id'] as num?)?.toInt();
  if(loanId!=null){
   final repayments=await d.query('transactions',where:'loan_id=? AND type=?',whereArgs:[loanId,'loan_payment']);
   if(repayments.isNotEmpty)throw StateError('برای بازگشت اصل وام، ابتدا ثبت‌های بازپرداخت آن را یکی‌یکی برگردانید.');
   await deleteLoan(loanId);return 'آخرین ثبت پرداخت وام برگشت داده شد.';
  }
  final managed=RegExp(r'^(member-legacy-loan|managed-legacy-loan|auxiliary-legacy-loan):(\d+):').firstMatch(period);
  if(managed!=null){await deleteManagedLegacyLoan(int.parse(managed.group(2)!));return 'آخرین ثبت وام قبلی برگشت داده شد.';}
  final aux=RegExp(r'^aux-loan:(\d+)').firstMatch(period);
  if(aux!=null){
   final auxiliaryFundId=int.parse(aux.group(1)!);
   final rows=await d.query('auxiliary_fund_transactions',where:'fund_id=? AND auxiliary_fund_id=? AND type=? AND amount=? AND date=?',whereArgs:[fundId,auxiliaryFundId,type,latest['amount'],latest['date']],orderBy:'id DESC',limit:1);
   if(rows.isNotEmpty){await deleteAuxiliaryFundTransaction(fundId:fundId,auxiliaryFundId:auxiliaryFundId,transactionId:(rows.first['id'] as num).toInt());return 'آخرین ثبت وام صندوق متفرقه برگشت داده شد.';}
  }
  throw StateError('این نوع ثبت وام را باید از صفحهٔ مدیریت همان وام لغو کنید.');
 }
 await deleteTransaction(id);
 return 'آخرین تراکنش صندوق برگشت داده شد.';
}
Future<Map<String,dynamic>> fundFormulaSettings(int fundId)async{
 final d=await database;final rows=await d.query('app_settings',where:'key=?',whereArgs:['fund_formula_$fundId'],limit:1);
 if(rows.isEmpty)return <String,dynamic>{};
 try{return Map<String,dynamic>.from(jsonDecode(rows.first['value'] as String) as Map);}catch(_){return <String,dynamic>{};}
}
Future<void> saveFundFormulaSettings(int fundId,Map<String,dynamic> settings)async{
 final d=await database;final key='fund_formula_$fundId';final value=jsonEncode(settings);
 final rows=await d.query('app_settings',where:'key=?',whereArgs:[key],limit:1);
 if(rows.isEmpty){await d.insert('app_settings',{'key':key,'value':value});}
 else{await d.update('app_settings',{'value':value},where:'key=?',whereArgs:[key]);}
}
}
