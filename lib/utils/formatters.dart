import 'package:intl/intl.dart';
import 'package:flutter/services.dart';
import 'package:shamsi_date/shamsi_date.dart';

export 'loan_totals.dart';

String faDigits(String s){const en='0123456789',fa='۰۱۲۳۴۵۶۷۸۹';for(var i=0;i<10;i++){s=s.replaceAll(en[i],fa[i]);}return s;}
String groupedNumber(num n)=>faDigits(NumberFormat('#,##0','en_US').format(n));
int? parseGroupedNumber(String value){var raw=value.replaceAll(',','').replaceAll('٬','').replaceAll(' ','').trim();const fa='۰۱۲۳۴۵۶۷۸۹',ar='٠١٢٣٤٥٦٧٨٩',en='0123456789';for(var i=0;i<10;i++){raw=raw.replaceAll(fa[i],en[i]).replaceAll(ar[i],en[i]);}return int.tryParse(raw);}
String money(num n,String currency)=>'${groupedNumber(n)} $currency';

class ThousandsSeparatorInputFormatter extends TextInputFormatter {
 @override
 TextEditingValue formatEditUpdate(TextEditingValue oldValue,TextEditingValue newValue){
  var raw=newValue.text.replaceAll(',','').replaceAll('٬','').replaceAll(' ','');
  const fa='۰۱۲۳۴۵۶۷۸۹',ar='٠١٢٣٤٥٦٧٨٩',en='0123456789';
  for(var i=0;i<10;i++){raw=raw.replaceAll(fa[i],en[i]).replaceAll(ar[i],en[i]);}
  if(raw.isEmpty)return newValue.copyWith(text:'',selection:const TextSelection.collapsed(offset:0));
  final value=int.tryParse(raw);
  if(value==null)return oldValue;
  final formatted=groupedNumber(value);
  return TextEditingValue(text:formatted,selection:TextSelection.collapsed(offset:formatted.length),composing:TextRange.empty);
 }
}
String jalali(DateTime d){final j=Gregorian.fromDateTime(d).toJalali();const months=['فروردین','اردیبهشت','خرداد','تیر','مرداد','شهریور','مهر','آبان','آذر','دی','بهمن','اسفند'];return '${faDigits(j.day.toString())} ${months[j.month-1]} ${faDigits((j.year%100).toString().padLeft(2,'0'))}';}

DateTime? parseLegacyDate(String? value){
 if(value==null||value.trim().isEmpty)return null;
 var raw=value.trim();
 const fa='۰۱۲۳۴۵۶۷۸۹',ar='٠١٢٣٤٥٦٧٨٩',en='0123456789';
 for(var i=0;i<10;i++){raw=raw.replaceAll(fa[i],en[i]).replaceAll(ar[i],en[i]);}
 final jalaliIso=RegExp('^(1[234][0-9]{2})[-/]([0-9]{1,2})[-/]([0-9]{1,2})').firstMatch(raw);
 if(jalaliIso!=null){
  try{return Jalali(int.parse(jalaliIso.group(1)!),int.parse(jalaliIso.group(2)!),int.parse(jalaliIso.group(3)!)).toDateTime();}
  catch(_){return null;}
 }
 final iso=DateTime.tryParse(raw);
 if(iso!=null)return iso;
 final normalized=raw.replaceAll('‌','').replaceAll(' ','').replaceAll('ك','ک').replaceAll('ي','ی');
 const months={'فروردین':1,'اردیبهشت':2,'خرداد':3,'تیر':4,'مرداد':5,'شهریور':6,'مهر':7,'آبان':8,'آذر':9,'دی':10,'بهمن':11,'اسفند':12};
 final monthPattern=months.keys.map(RegExp.escape).join('|');
 final m=RegExp('(اول|[0-9]{1,2})($monthPattern)([0-9]{2,4})?').firstMatch(normalized);
 if(m==null)return null;
 final day=m.group(1)=='اول'?1:int.tryParse(m.group(1)!);
 final month=months[m.group(2)];
 if(day==null||month==null)return null;
 final y=m.group(3);
 final today=Gregorian.fromDateTime(DateTime.now()).toJalali();
 var year=today.year;
 if(y!=null){
  year=int.parse(y);
  if(y.length==2)year+=year>=90?1300:1400;
  if(y.length==3)year+=1000;
 }else if(month>today.month){year--;}
 try{
  var j=Jalali(year,month,day);
  if(j.year>today.year||(j.year==today.year&&(j.month>today.month||(j.month==today.month&&j.day>today.day))))j=Jalali(j.year-1,j.month,j.day);
  return j.toDateTime();
 }catch(_){return null;}
}

const labels={'share':'سهم ماهانه','share_out':'اصلاح کاهشی سهم','opening_share':'مانده قبلی سهم','opening_loan':'مانده اولیه وام','donation':'نذر و کمک متفرقه','misc_donation':'دریافت بلاعوض متفرقه','misc_donation_out':'هزینه از بلاعوض متفرقه','opening_saving':'موجودی ابتدای دوره','opening_balance':'موجودی ابتدای دوره صندوق','saving_in':'واریز پس‌انداز','saving_out':'برداشت پس‌انداز','grant':'بلاعوض','grant_out':'اصلاح کاهشی بلاعوض','loan_payment':'پرداخت قسط وام','loan_given':'پرداخت وام','adjustment_in':'اصلاحیه افزایشی','adjustment_out':'اصلاحیه کاهشی','membership_entry_fee':'هزینه ورودی عضویت'};

/// محاسبه معوقات وام‌های قدیمی بر مبنای ۲۵ قسط ماهانه از ماه بعد از پرداخت وام.
List<DateTime> legacyOverdueDueDates({required DateTime issueDate,required int principal,required int remaining,required DateTime asOf}) {
  if(principal<=0||remaining<0||remaining>principal)return const [];
  final installment=(principal/25).round();
  if(installment<=0)return const [];
  final paidCount=((principal-remaining)~/installment).clamp(0,25);
  final cutoff=DateTime(asOf.year,asOf.month,asOf.day);
  final overdue=<DateTime>[];
  for(var i=1;i<=25;i++){
    final month=DateTime(issueDate.year,issueDate.month+i,1);
    final last=DateTime(month.year,month.month+1,0).day;
    final due=DateTime(month.year,month.month,issueDate.day>last?last:issueDate.day);
    if(!due.isAfter(cutoff)&&i>paidCount)overdue.add(due);
  }
  return overdue;
}
/// برنامه محاسباتی ۲۵ قسط ماهانه برای وام‌های اصلی قدیمی که جدول معتبر ندارند.
List<Map<String,dynamic>> buildLegacy25InstallmentSchedule({
  required DateTime issueDate,
  required int principal,
  required int remaining,
}) {
  if(principal<=0||remaining<0||remaining>principal)return <Map<String,dynamic>>[];
  final base=principal~/25;
  final extra=principal%25;
  var paidTotal=(principal-remaining).clamp(0,principal);
  final rows=<Map<String,dynamic>>[];
  for(var i=0;i<25;i++){
    final month=DateTime(issueDate.year,issueDate.month+i+1,1);
    final last=DateTime(month.year,month.month+1,0).day;
    final due=DateTime(month.year,month.month,issueDate.day>last?last:issueDate.day);
    final amount=base+(i==24?extra:0);
    final paid=paidTotal>=amount?amount:paidTotal;
    paidTotal-=paid;
    rows.add({
      'label':'قسط ${i+1}',
      'amount':amount,
      'due':due.toIso8601String(),
      'paid':'',
      'paid_amount':paid,
      'unit':'toman',
      'synthetic_25':true,
    });
  }
  return rows;
}