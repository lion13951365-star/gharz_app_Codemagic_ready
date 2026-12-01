import 'dart:convert';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';
class AppDatabase { AppDatabase._(); static final instance=AppDatabase._(); Database? _db; Future<Database> get database async { if(_db!=null)return _db!; final root=await getDatabasesPath(); _db=await openDatabase(p.join(root,'sandogh_yar.db'),version:6,onConfigure:(d)async{await d.execute('PRAGMA foreign_keys=ON');},onUpgrade:(d,oldVersion,newVersion)async{if(oldVersion<2){await d.execute('CREATE INDEX IF NOT EXISTS idx_transactions_fund_member_date ON transactions(fund_id,member_id,date,id)');await d.execute('CREATE INDEX IF NOT EXISTS idx_transactions_fund_member_type_date ON transactions(fund_id,member_id,type,date)');}if(oldVersion<3){await d.execute('CREATE TABLE member_groups(id INTEGER PRIMARY KEY AUTOINCREMENT,fund_id INTEGER NOT NULL,name TEXT NOT NULL,color INTEGER NOT NULL DEFAULT 0xFF147D72,sort_order INTEGER NOT NULL DEFAULT 0,FOREIGN KEY(fund_id) REFERENCES funds(id) ON DELETE CASCADE)');await d.execute('ALTER TABLE members ADD COLUMN group_id INTEGER REFERENCES member_groups(id) ON DELETE SET NULL');}if(oldVersion<4){await d.execute('CREATE TABLE import_batches(id INTEGER PRIMARY KEY AUTOINCREMENT,source_key TEXT NOT NULL UNIQUE,source_name TEXT NOT NULL,imported_at TEXT NOT NULL,member_count INTEGER NOT NULL DEFAULT 0,source_row_count INTEGER NOT NULL DEFAULT 0)');await d.execute('CREATE TABLE imported_source_rows(id INTEGER PRIMARY KEY AUTOINCREMENT,batch_id INTEGER NOT NULL,sheet_name TEXT NOT NULL,row_number INTEGER NOT NULL,cells_json TEXT NOT NULL,FOREIGN KEY(batch_id) REFERENCES import_batches(id) ON DELETE CASCADE,UNIQUE(batch_id,sheet_name,row_number))');await d.execute('CREATE TABLE legacy_loan_records(id INTEGER PRIMARY KEY AUTOINCREMENT,fund_id INTEGER NOT NULL,member_id INTEGER,borrower_name TEXT NOT NULL,guarantor_name TEXT DEFAULT \'\',loan_label TEXT DEFAULT \'\',principal INTEGER,remaining INTEGER,issued_at_raw TEXT DEFAULT \'\',source_sheet TEXT NOT NULL,source_row INTEGER NOT NULL,record_kind TEXT NOT NULL DEFAULT \'legacy\',schedule_json TEXT DEFAULT \'[]\',FOREIGN KEY(fund_id) REFERENCES funds(id) ON DELETE CASCADE,FOREIGN KEY(member_id) REFERENCES members(id) ON DELETE SET NULL)');}if(oldVersion<5){await d.execute('CREATE TABLE fund_control_settings(fund_id INTEGER PRIMARY KEY,bank_balance INTEGER NOT NULL DEFAULT 0,unclaimed_adjustment INTEGER NOT NULL DEFAULT 0,personal_capital INTEGER NOT NULL DEFAULT 0,FOREIGN KEY(fund_id) REFERENCES funds(id) ON DELETE CASCADE)');}if(oldVersion<6){await d.execute('CREATE INDEX IF NOT EXISTS idx_legacy_loans_fund_kind ON legacy_loan_records(fund_id,record_kind,source_sheet)');}},onCreate:(d,v)async{
await d.execute('CREATE TABLE funds(id INTEGER PRIMARY KEY AUTOINCREMENT,name TEXT NOT NULL,description TEXT DEFAULT \'\',currency TEXT NOT NULL DEFAULT \'تومان\',share_period TEXT NOT NULL DEFAULT \'monthly\',start_date TEXT NOT NULL,archived INTEGER DEFAULT 0,share_amount INTEGER DEFAULT 0,score_lookback INTEGER DEFAULT 12,score_target INTEGER DEFAULT 10000000,weight_saving REAL DEFAULT 50,weight_share REAL DEFAULT 20,weight_repayment REAL DEFAULT 30,loan_multiplier REAL DEFAULT 3,loan_cap INTEGER DEFAULT 0,grant_counts_saving INTEGER DEFAULT 0)');
await d.execute('CREATE TABLE member_groups(id INTEGER PRIMARY KEY AUTOINCREMENT,fund_id INTEGER NOT NULL,name TEXT NOT NULL,color INTEGER NOT NULL DEFAULT 0xFF147D72,sort_order INTEGER NOT NULL DEFAULT 0,FOREIGN KEY(fund_id) REFERENCES funds(id) ON DELETE CASCADE)');
await d.execute('CREATE TABLE members(id INTEGER PRIMARY KEY AUTOINCREMENT,fund_id INTEGER NOT NULL,code TEXT NOT NULL,name TEXT NOT NULL,phone TEXT DEFAULT \'\',joined_at TEXT NOT NULL,note TEXT DEFAULT \'\',active INTEGER DEFAULT 1,group_id INTEGER,FOREIGN KEY(fund_id) REFERENCES funds(id),FOREIGN KEY(group_id) REFERENCES member_groups(id) ON DELETE SET NULL)');
await d.execute('CREATE TABLE transactions(id INTEGER PRIMARY KEY AUTOINCREMENT,fund_id INTEGER NOT NULL,member_id INTEGER,type TEXT NOT NULL,amount INTEGER NOT NULL CHECK(amount>0),date TEXT NOT NULL,period TEXT DEFAULT \'\',method TEXT DEFAULT \'نقدی\',note TEXT DEFAULT \'\',created_at TEXT NOT NULL,FOREIGN KEY(fund_id) REFERENCES funds(id),FOREIGN KEY(member_id) REFERENCES members(id))');
await d.execute('CREATE TABLE loans(id INTEGER PRIMARY KEY AUTOINCREMENT,fund_id INTEGER NOT NULL,member_id INTEGER NOT NULL,principal INTEGER NOT NULL,issued_at TEXT NOT NULL,installment_count INTEGER NOT NULL,interval_months INTEGER DEFAULT 1,note TEXT DEFAULT \'\',status TEXT DEFAULT \'active\')');
await d.execute('CREATE TABLE installments(id INTEGER PRIMARY KEY AUTOINCREMENT,loan_id INTEGER NOT NULL,due_date TEXT NOT NULL,amount INTEGER NOT NULL,paid_amount INTEGER DEFAULT 0,paid_at TEXT,FOREIGN KEY(loan_id) REFERENCES loans(id) ON DELETE CASCADE)');
await d.execute('CREATE TABLE audit_log(id INTEGER PRIMARY KEY AUTOINCREMENT,entity TEXT NOT NULL,entity_id INTEGER NOT NULL,action TEXT NOT NULL,details TEXT DEFAULT \'\',created_at TEXT NOT NULL)');
await d.execute('CREATE TABLE app_settings(key TEXT PRIMARY KEY,value TEXT NOT NULL)');await d.execute('CREATE TABLE fund_control_settings(fund_id INTEGER PRIMARY KEY,bank_balance INTEGER NOT NULL DEFAULT 0,unclaimed_adjustment INTEGER NOT NULL DEFAULT 0,personal_capital INTEGER NOT NULL DEFAULT 0,FOREIGN KEY(fund_id) REFERENCES funds(id) ON DELETE CASCADE)');await d.execute('CREATE TABLE import_batches(id INTEGER PRIMARY KEY AUTOINCREMENT,source_key TEXT NOT NULL UNIQUE,source_name TEXT NOT NULL,imported_at TEXT NOT NULL,member_count INTEGER NOT NULL DEFAULT 0,source_row_count INTEGER NOT NULL DEFAULT 0)');await d.execute('CREATE TABLE imported_source_rows(id INTEGER PRIMARY KEY AUTOINCREMENT,batch_id INTEGER NOT NULL,sheet_name TEXT NOT NULL,row_number INTEGER NOT NULL,cells_json TEXT NOT NULL,FOREIGN KEY(batch_id) REFERENCES import_batches(id) ON DELETE CASCADE,UNIQUE(batch_id,sheet_name,row_number))');await d.execute('CREATE TABLE legacy_loan_records(id INTEGER PRIMARY KEY AUTOINCREMENT,fund_id INTEGER NOT NULL,member_id INTEGER,borrower_name TEXT NOT NULL,guarantor_name TEXT DEFAULT \'\',loan_label TEXT DEFAULT \'\',principal INTEGER,remaining INTEGER,issued_at_raw TEXT DEFAULT \'\',source_sheet TEXT NOT NULL,source_row INTEGER NOT NULL,record_kind TEXT NOT NULL DEFAULT \'legacy\',schedule_json TEXT DEFAULT \'[]\',FOREIGN KEY(fund_id) REFERENCES funds(id) ON DELETE CASCADE,FOREIGN KEY(member_id) REFERENCES members(id) ON DELETE SET NULL)');
await d.execute('CREATE INDEX IF NOT EXISTS idx_transactions_fund_member_date ON transactions(fund_id,member_id,date,id)');
await d.execute('CREATE INDEX IF NOT EXISTS idx_transactions_fund_member_type_date ON transactions(fund_id,member_id,type,date)');
await d.insert('funds',{'name':'صندوق اصلی','description':'صندوق پیش‌فرض','currency':'تومان','start_date':DateTime.now().toIso8601String()}); }); return _db!; }
Future<List<Map<String,Object?>>> funds()=>database.then((d)=>d.query('funds',where:'archived=0',orderBy:'id DESC'));
Future<List<Map<String,Object?>>> members(int id,{bool includeInactive=false})=>database.then((d)=>d.rawQuery('SELECT m.*,g.name group_name,g.color group_color,CASE WHEN m.id=(SELECT MIN(m2.id) FROM members m2 WHERE m2.group_id=m.group_id AND m2.fund_id=m.fund_id) THEN 1 ELSE 0 END is_group_leader FROM members m LEFT JOIN member_groups g ON g.id=m.group_id WHERE m.fund_id=? ${includeInactive?'':'AND m.active=1'} ORDER BY g.sort_order,g.name,CASE WHEN m.group_id IS NULL THEN 1 ELSE 0 END,is_group_leader DESC,m.active DESC,m.id',[id]));
Future<List<Map<String,Object?>>> groups(int fundId)=>database.then((d)=>d.query('member_groups',where:'fund_id=?',whereArgs:[fundId],orderBy:'sort_order,name'));
Future<int> addGroup(int fundId,String name,{int color=0xFF147D72})=>database.then((d)=>d.insert('member_groups',{'fund_id':fundId,'name':name.trim(),'color':color}));
Future<void> updateMemberGroup(int memberId,int? groupId)=>database.then((d)=>d.update('members',{'group_id':groupId},where:'id=?',whereArgs:[memberId]));
Future<void> renameGroup(int groupId,String name)=>database.then((d)=>d.update('member_groups',{'name':name.trim()},where:'id=?',whereArgs:[groupId]));
Future<void> deleteGroup(int groupId)=>database.then((d)=>d.delete('member_groups',where:'id=?',whereArgs:[groupId]));
Future<List<Map<String,Object?>>> transactions(int id)=>database.then((d)=>d.rawQuery('SELECT t.*,m.name member_name FROM transactions t LEFT JOIN members m ON m.id=t.member_id WHERE t.fund_id=? ORDER BY t.date DESC,t.id DESC',[id]));
Future<Map<String,int>> totals(int id)async{final rows=await (await database).rawQuery('SELECT type,SUM(amount) total FROM transactions WHERE fund_id=? GROUP BY type',[id]);return {for(final r in rows)r['type'] as String:(r['total'] as num).toInt()};}
Future<Map<String,int>> fundControlSettings(int id)async{final d=await database;final rows=await d.query('fund_control_settings',where:'fund_id=?',whereArgs:[id],limit:1);if(rows.isNotEmpty)return {for(final e in rows.first.entries)if(e.key!='fund_id')e.key:(e.value as num).toInt()};return {'bank_balance':0,'unclaimed_adjustment':0,'personal_capital':0};}
Future<void> saveFundControl(int id,{required int bankBalance,required int unclaimedAdjustment,required int personalCapital})async{final d=await database;await d.insert('fund_control_settings',{'fund_id':id,'bank_balance':bankBalance,'unclaimed_adjustment':unclaimedAdjustment,'personal_capital':personalCapital},conflictAlgorithm:ConflictAlgorithm.replace);}
Future<Map<String,int>> fundReconciliation(int id)async{final d=await database;final t=await totals(id);final control=await fundControlSettings(id);final active=(await d.rawQuery('SELECT COALESCE(SUM(i.amount-i.paid_amount),0) total FROM installments i JOIN loans l ON l.id=i.loan_id WHERE l.fund_id=?',[id])).first['total'] as num;final ordinary=(await d.rawQuery("SELECT COALESCE(SUM(remaining),0) total FROM legacy_loan_records WHERE fund_id=? AND ((record_kind='legacy' AND source_sheet LIKE 'شماره%' AND source_sheet NOT LIKE '%حسین زاده%') OR record_kind='miscellaneous')",[id])).first['total'] as num;final personal=(await d.rawQuery("SELECT COALESCE(SUM(remaining),0) total FROM legacy_loan_records WHERE fund_id=? AND record_kind='husseinzadeh'",[id])).first['total'] as num;final shareGrant=(t['share']??0)+(t['opening_share']??0)+(t['grant']??0)-(t['grant_out']??0)+(t['donation']??0)-(t['share_out']??0);final saving=(t['saving_in']??0)+(t['opening_saving']??0)-(t['saving_out']??0);final memberDebt=(t['opening_loan']??0)+active.toInt();final ordinaryDebt=ordinary.toInt();final personalCapital=control['personal_capital']??0;final personalOutstanding=personal.toInt();final personalAvailable=personalCapital-personalOutstanding;final unclaimed=control['unclaimed_adjustment']??0;final calculated=shareGrant+saving-memberDebt-ordinaryDebt+unclaimed+personalAvailable;final bank=control['bank_balance']??0;final totalIssued=await totalLoansIssued(id);return {'bankBalance':bank,'calculatedBalance':calculated,'difference':calculated-bank,'shareGrant':shareGrant,'grantTotal':(t['grant']??0)-(t['grant_out']??0),'totalLoansIssued':totalIssued,'saving':saving,'memberDebt':memberDebt,'ordinaryLoanDebt':ordinaryDebt,'unclaimedAdjustment':unclaimed,'personalCapital':personalCapital,'personalOutstanding':personalOutstanding,'personalAvailable':personalAvailable};}
Future<int> addFund(String name,String description,String currency)=>(database).then((d)=>d.insert('funds',{'name':name,'description':description,'currency':currency,'start_date':DateTime.now().toIso8601String()}));
Future<int> updateFund(int id,Map<String,Object?> values)=>database.then((d)=>d.update('funds',values,where:'id=?',whereArgs:[id]));
Future<int> archiveFund(int id)=>database.then((d)=>d.update('funds',{'archived':1},where:'id=?',whereArgs:[id]));
Future<int> addMember(int fundId,String name,String phone,String note)=>(database).then((d)=>d.insert('members',{'fund_id':fundId,'code':'SY-${DateTime.now().microsecondsSinceEpoch}','name':name,'phone':phone,'note':note,'joined_at':DateTime.now().toIso8601String()}));
Future<int> updateMember(int id,Map<String,Object?> values)=>database.then((d)=>d.update('members',values,where:'id=?',whereArgs:[id]));
Future<int> addTransaction({required int fundId,int? memberId,required String type,required int amount,required DateTime date,String period='',String method='نقدی',String note=''})async{final db=await database;return db.transaction((tx)async{final id=await tx.insert('transactions',{'fund_id':fundId,'member_id':memberId,'type':type,'amount':amount,'date':date.toIso8601String(),'period':period,'method':method,'note':note,'created_at':DateTime.now().toIso8601String()});await tx.insert('audit_log',{'entity':'transaction','entity_id':id,'action':'create','details':'$type:$amount','created_at':DateTime.now().toIso8601String()});return id;});}
Future<void> updateTransaction(int id,Map<String,Object?> values)async{final db=await database;await db.transaction((tx)async{await tx.update('transactions',values,where:'id=?',whereArgs:[id]);await tx.insert('audit_log',{'entity':'transaction','entity_id':id,'action':'update','details':values.toString(),'created_at':DateTime.now().toIso8601String()});});}
Future<void> deleteTransaction(int id)async{final db=await database;await db.transaction((tx)async{await tx.insert('audit_log',{'entity':'transaction','entity_id':id,'action':'delete','created_at':DateTime.now().toIso8601String()});await tx.delete('transactions',where:'id=?',whereArgs:[id]);});}
Future<int> addLoan(int fundId,int memberId,int principal,DateTime date,int count,int interval,String note,{List<int>? installmentAmounts})async{if(principal<=0||count<=0||interval<=0)throw ArgumentError('مقادیر وام معتبر نیستند');if(installmentAmounts!=null&&(installmentAmounts.length!=count||installmentAmounts.any((v)=>v<=0)||installmentAmounts.fold<int>(0,(a,b)=>a+b)!=principal))throw ArgumentError('مجموع مبالغ اقساط باید با اصل وام برابر باشد.');final db=await database;return db.transaction((tx)async{final id=await tx.insert('loans',{'fund_id':fundId,'member_id':memberId,'principal':principal,'issued_at':date.toIso8601String(),'installment_count':count,'interval_months':interval,'note':note});await tx.insert('transactions',{'fund_id':fundId,'member_id':memberId,'type':'loan_given','amount':principal,'date':date.toIso8601String(),'period':'','method':'پرداخت وام','note':'وام شماره $id - $note','created_at':DateTime.now().toIso8601String()});final base=principal~/count,rem=principal%count;for(var i=0;i<count;i++){final monthDate=DateTime(date.year,date.month+(i+1)*interval,1);final lastDay=DateTime(monthDate.year,monthDate.month+1,0).day;final due=DateTime(monthDate.year,monthDate.month,date.day>lastDay?lastDay:date.day);await tx.insert('installments',{'loan_id':id,'due_date':due.toIso8601String(),'amount':installmentAmounts==null?base+(i==count-1?rem:0):installmentAmounts[i]});}return id;});}
Future<void> payInstallment(int id,int amount,DateTime date)async{final db=await database;await db.transaction((tx)async{final rows=await tx.query('installments',where:'id=?',whereArgs:[id]);if(rows.isEmpty)throw StateError('قسط پیدا نشد');final r=rows.first;final due=(r['amount'] as int)-(r['paid_amount'] as int);if(amount<=0||amount>due)throw ArgumentError('مبلغ پرداختی نامعتبر است');final paid=(r['paid_amount'] as int)+amount;await tx.update('installments',{'paid_amount':paid,'paid_at':paid==(r['amount'] as int)?date.toIso8601String():null},where:'id=?',whereArgs:[id]);final loan=(await tx.query('loans',where:'id=?',whereArgs:[r['loan_id']])).first;await tx.insert('transactions',{'fund_id':loan['fund_id'],'member_id':loan['member_id'],'type':'loan_payment','amount':amount,'date':date.toIso8601String(),'period':'','method':'پرداخت قسط','note':'پرداخت قسط وام شماره ${r['loan_id']}','created_at':DateTime.now().toIso8601String()});final open=(await tx.rawQuery('SELECT COUNT(*) count FROM installments WHERE loan_id=? AND paid_amount<amount',[r['loan_id']])).first['count'] as int;if(open==0){await tx.update('loans',{'status':'closed'},where:'id=?',whereArgs:[r['loan_id']]);}await tx.insert('audit_log',{'entity':'installment','entity_id':id,'action':'payment','details':'$amount','created_at':DateTime.now().toIso8601String()});});}


Future<int> totalLoansIssued(int fundId)async{
 final d=await database;
 // Loans issued over the fund's lifetime: current app loans, all imported
 // main-fund/personal loan ledgers, and each member's historical loan total.
 // Repayments are deliberately not subtracted from this lifetime figure.
 final appRows=await d.rawQuery('SELECT COALESCE(SUM(principal),0) total FROM loans WHERE fund_id=?',[fundId]);
 var total=(appRows.first['total'] as num).toInt();
 final ordinaryRows=await d.rawQuery("SELECT COALESCE(SUM(principal),0) total FROM legacy_loan_records WHERE fund_id=? AND ((record_kind='legacy' AND source_sheet LIKE 'شماره%') OR record_kind='miscellaneous')",[fundId]);
 total+=(ordinaryRows.first['total'] as num).toInt();
 // The ten Hussein Zadeh personal-fund ledgers were imported under their
 // own record_kind and were missing from the previous total.
 final personalRows=await d.rawQuery("SELECT COALESCE(SUM(principal),0) total FROM legacy_loan_records WHERE fund_id=? AND record_kind='husseinzadeh'",[fundId]);
 total+=(personalRows.first['total'] as num).toInt();
 final batches=await d.query('import_batches',where:'source_key=?',whereArgs:['fund-imam-hasan-1405-v1'],limit:1);
 if(batches.isNotEmpty){
  final rows=await d.query('imported_source_rows',where:'batch_id=? AND row_number=0',whereArgs:[batches.first['id']]);
  final memberRows=await d.query('members',columns:['name'],where:'fund_id=?',whereArgs:[fundId]);
  final names=memberRows.map((x)=>(x['name'] as String).replaceAll(' ','').replaceAll('‌','')).toSet();
  for(final row in rows){try{final payload=jsonDecode(row['cells_json'] as String) as Map<String,dynamic>;final name=(payload['name']?.toString()??'').replaceAll(' ','').replaceAll('‌','');if(!names.contains(name))continue;final summary=payload['summary'] as Map<String,dynamic>?;dynamic raw=summary?['loanTotal'];while(raw is Map){raw=raw['cached'];}final value=raw is num?raw.toInt():int.tryParse((raw?.toString()??'').replaceAll(',','').replaceAll('٬',''));if(value!=null)total+=value*1000;}catch(_){}}
 }
 return total;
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
  final hasCompleteDetails=details.isNotEmpty&&details.every((row)=>row['remaining']!=null);
  final detailBalance=details.fold<int>(0,(sum,row)=>sum+((row['remaining'] as num?)?.toInt()??0));
  if(summaryBalance<=0){
   if(detailBalance>0)result.add({
    'fund_id':fundId,'member_id':id,'member_name':member['name'],'borrower_name':member['name'],
    'loan_label':'مغایرت در مانده وام','principal':null,'remaining':0,
    'issued_at_raw':'','source_sheet':'خلاصه اطلاعات عضو','source_row':0,
    'record_kind':'legacy_summary','schedule_json':'[]','is_summary':true,
    'detail_balance':detailBalance,'detail_mismatch':true,'is_conflict_only':true,
   });
   continue;
  }
  if(hasCompleteDetails&&detailBalance==summaryBalance){
   result.addAll(details.where((row)=>((row['remaining'] as num?)?.toInt()??0)>0).map((row)=>{...row,'member_name':member['name'],'is_summary':false}));
  }else{
   result.add({
    'fund_id':fundId,'member_id':id,'member_name':member['name'],'borrower_name':member['name'],
    'loan_label':'مانده بدهی فعلی طبق خلاصه اکسل','principal':null,'remaining':summaryBalance,
    'issued_at_raw':'','source_sheet':'خلاصه اطلاعات عضو','source_row':0,
    'record_kind':'legacy_summary','schedule_json':'[]','is_summary':true,
    'detail_balance':detailBalance,'detail_mismatch':details.isNotEmpty&&detailBalance!=summaryBalance,
   });
  }
 }
 return result;
}

Future<List<Map<String,Object?>>> memberBalancesByType(int fundId,String type)async{
 final d=await database;
 final rows=await d.rawQuery(
  "SELECT m.id,m.name,COALESCE(SUM(CASE WHEN t.type IN ('saving_in','opening_saving') THEN t.amount WHEN t.type='saving_out' THEN -t.amount WHEN t.type='grant' THEN t.amount WHEN t.type='grant_out' THEN -t.amount ELSE 0 END),0) total FROM members m JOIN transactions t ON t.member_id=m.id AND t.fund_id=m.fund_id WHERE m.fund_id=? AND ((?='grant' AND t.type='grant') OR (?='saving' AND t.type IN ('saving_in','saving_out','opening_saving'))) GROUP BY m.id,m.name HAVING total>0 ORDER BY total DESC,m.name",
  [fundId,type,type]);
 return rows;
}
Future<List<Map<String,Object?>>> managedLegacyLoans(int fundId,String kind)async{
 final d=await database;
 if(kind=='husseinzadeh') return d.query('legacy_loan_records',where:'fund_id=? AND record_kind=?',whereArgs:[fundId,kind],orderBy:'source_row');
 return d.rawQuery("SELECT * FROM legacy_loan_records WHERE fund_id=? AND member_id IS NULL AND ((record_kind='legacy' AND source_sheet LIKE 'شماره%') OR record_kind='miscellaneous') ORDER BY source_row",[fundId]);
}
Future<int> addManagedLegacyLoan({required int fundId,required String borrowerName,required int principal,required int remaining,required String issuedAt,required String note,required String kind})async{
 final d=await database;
 return d.insert('legacy_loan_records',{
  'fund_id':fundId,'member_id':null,'borrower_name':borrowerName.trim(),'guarantor_name':note.trim(),
  'loan_label':kind=='husseinzadeh'?'وام صندوق شخصی':'وام متفرقه صندوق',
  'principal':principal,'remaining':remaining,'issued_at_raw':issuedAt.trim(),
  'source_sheet':kind=='husseinzadeh'?'صندوق شخصی حسین‌زاده':'وام متفرقه',
  'source_row':DateTime.now().microsecondsSinceEpoch,'record_kind':kind,'schedule_json':'[]'
 });
}
Future<void> updateManagedLegacyLoan(int id,{required String borrowerName,required int principal,required int remaining,required String issuedAt,required String note})async{
 final d=await database;
 await d.update('legacy_loan_records',{
  'borrower_name':borrowerName.trim(),'principal':principal,'remaining':remaining,
  'issued_at_raw':issuedAt.trim(),'guarantor_name':note.trim()
 },where:'id=? AND member_id IS NULL',whereArgs:[id]);
}
Future<void> deleteManagedLegacyLoan(int id)async{
 final d=await database;
 await d.delete('legacy_loan_records',where:'id=? AND member_id IS NULL',whereArgs:[id]);
}

}
